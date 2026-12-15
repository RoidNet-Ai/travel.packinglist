#!/usr/bin/env python3
"""Upload and place the App Store creative assets (product-page header +
search-results image) for every localization, via the App Asset Library API.

Assets in repo: fastlane/screenshots/<locale>/designed/header-3840x1646.png and search-3840x2560.png for en-US/ar-SA; es-ES set missing at port time (reported, skipped). Placement types PRODUCT_PAGE_HEADER_ASSET and
APP_STORE_SEARCH_RESULTS_ASSET, group DEFAULT_PROFILE, one per localization
of the current editable iOS version.

Idempotent: an existing placement for a type is left alone unless --force.
With --probe it only reads: asset library contents, reference data, and the
placements on each localization. It never submits the app version; creative
assets are reviewed separately by Apple if a review submission is required,
which this script reports but does not create.

Auth from environment only: ASC_KEY_P8, ASC_KEY_ID, ASC_ISSUER_ID, BUNDLE_ID.
"""
import argparse
import hashlib
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
LOCALES = {"ar-SA": "ar-SA", "en-US": "en-US", "es-ES": "es-ES"}
SLOTS = {
    "PRODUCT_PAGE_HEADER_ASSET": "fastlane/screenshots/%s/designed/header-3840x1646.png",
    "APP_STORE_SEARCH_RESULTS_ASSET": "fastlane/screenshots/%s/designed/search-3840x2560.png",
}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
            "METADATA_REJECTED", "INVALID_BINARY"}


class Client:
    def __init__(self):
        self.key = os.environ["ASC_KEY_P8"]
        self.kid = os.environ["ASC_KEY_ID"]
        self.iss = os.environ["ASC_ISSUER_ID"]

    def token(self):
        # One token reused until shortly before it expires. Minting a token per
        # request gets the key refused mid-run with 401 NOT_AUTHORIZED.
        now = int(time.time())
        exp = getattr(self, "_tok_exp", 0)
        if getattr(self, "_tok", None) and now < exp - 60:
            return self._tok
        self._tok_exp = now + 780
        self._tok = jwt.encode({"iss": self.iss, "iat": now,
                                "exp": self._tok_exp,
                                "aud": "appstoreconnect-v1"}, self.key,
                               algorithm="ES256",
                               headers={"kid": self.kid, "typ": "JWT"})
        return self._tok

    def call(self, method, path, body=None, ok=(200, 201, 204), **params):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, API + path, headers=headers,
                             params=params,
                             data=None if body is None else json.dumps(body),
                             timeout=120)
        if r.status_code not in ok:
            raise RuntimeError("%s %s -> %s %s" %
                               (method, path, r.status_code, r.text[:600]))
        return r.json() if r.content else {}

    def all(self, path, **params):
        out, url, first = [], path, True
        while url:
            if first:
                body = self.call("GET", url, **params)
                first = False
            else:
                body = requests.get(
                    url, headers={"Authorization": "Bearer " + self.token()},
                    timeout=120).json()
            out += body.get("data", [])
            url = (body.get("links") or {}).get("next")
        return out


def say(kind, msg):
    print("%-9s %s" % (kind, msg), flush=True)


def app_and_version(c):
    apps = c.all("/v1/apps", **{"filter[bundleId]": os.environ["BUNDLE_ID"],
                                "limit": 5})
    app = apps[0]["id"]
    say("app", app)
    versions = c.all("/v1/apps/%s/appStoreVersions" % app,
                     **{"filter[platform]": "IOS", "limit": 50})
    for v in versions:
        say("version", "%s %s (%s)" % (v["attributes"]["versionString"],
                                       v["attributes"].get("appStoreState"),
                                       v["id"]))
    editable = [v for v in versions
                if v["attributes"].get("appStoreState") in EDITABLE]
    v = editable[0] if editable else versions[0]
    say("selected", "%s %s" % (v["attributes"]["versionString"],
                                v["attributes"].get("appStoreState")))
    return app, v["id"]


def localizations(c, version):
    locs = c.all("/v1/appStoreVersions/%s/appStoreVersionLocalizations"
                 % version, limit=50)
    return {l["attributes"]["locale"]: l["id"] for l in locs}


def placements(c, loc_id):
    try:
        items = c.all("/v1/appStoreVersionLocalizations/%s/placements" % loc_id, limit=50)
    except RuntimeError as e:
        say("probe", "placements read failed: %s" % e)
        return []
    return items


def upload_image(c, library_id, path):
    data = open(path, "rb").read()
    body = {"data": {"type": "appAssetLibraryImages",
                     "attributes": {"fileName": path.replace("/", "_"),
                                    "fileSize": len(data),
                                    "category": "CREATIVE_ASSETS"},
                     "relationships": {
                         "assetLibrary": {
                             "data": {"type": "appAssetLibraries",
                                      "id": library_id}}}}}
    created = c.call("POST", "/v1/appAssetLibraryImages", body)["data"]
    image_id = created["id"]
    for op in created["attributes"].get("uploadOperations") or []:
        offset, length = op["offset"], op["length"]
        headers = {h["name"]: h["value"]
                   for h in op.get("requestHeaders") or []}
        r = requests.request(op["method"], op["url"],
                             data=data[offset:offset + length],
                             headers=headers, timeout=300)
        if r.status_code >= 300:
            raise RuntimeError("upload part -> %s %s" %
                               (r.status_code, r.text[:300]))
    c.call("PATCH", "/v1/appAssetLibraryImages/%s" % image_id,
           {"data": {"type": "appAssetLibraryImages", "id": image_id,
                     "attributes": {"uploaded": True}}})
    for _ in range(30):
        got = c.call("GET", "/v1/appAssetLibraryImages/%s" % image_id)["data"]
        state = got["attributes"].get("state")
        say("image", "%s %s state=%s" % (os.path.basename(path), image_id, state))
        if state in ("PREPARE_FOR_SUBMISSION", "APPROVED", "READY_FOR_REVIEW",
                     "WAITING_FOR_REVIEW", "IN_REVIEW"):
            return image_id, state
        if state in ("UPLOAD_FAILED", "REJECTED", "INVALID"):
            raise RuntimeError("image %s state %s" % (image_id, state))
        time.sleep(10)
    return image_id, state


def place(c, loc_id, placement_type, image_id):
    body = {"data": {"type": "appAssetLibraryPlacements",
                     "attributes": {"placementType": placement_type},
                     "relationships": {
                         "appStoreVersionLocalization": {
                             "data": {"type": "appStoreVersionLocalizations",
                                      "id": loc_id}},
                         "image": {
                             "data": {"type": "appAssetLibraryImages",
                                      "id": image_id}}}}}
    created = c.call("POST", "/v1/appAssetLibraryPlacements", body)["data"]
    return created["id"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--probe", action="store_true",
                    help="read only: library, ref data, placements")
    ap.add_argument("--force", action="store_true",
                    help="replace existing placements")
    args = ap.parse_args()
    c = Client()
    app, version = app_and_version(c)
    locs = localizations(c, version)
    say("locales", ", ".join(sorted(locs)))

    lib = c.call("GET", "/v1/apps/%s/assetLibrary" % app)["data"]
    library_id = lib["id"]
    say("library", library_id)
    try:
        images = c.all("/v1/appAssetLibraries/%s/images" % library_id, limit=100)
    except RuntimeError as e:
        say("probe", "library images read failed: %s" % e)
        images = []
    for im in images:
        a = im["attributes"]
        say("library", "image %s %s category=%s state=%s" %
            (im["id"], a.get("fileName"), a.get("category"), a.get("state")))

    if args.probe:
        try:
            ref = c.call("GET", "/v1/appAssetLibraryRefData")
            say("refdata", json.dumps(ref)[:1500])
        except RuntimeError as e:
            say("probe", "refData failed: %s" % e)
        for locale, loc_id in sorted(locs.items()):
            for p in placements(c, loc_id):
                a = p["attributes"]
                say("placed", "%s %s group=%s id=%s" %
                    (locale, a.get("placementType"),
                     a.get("placementGroup"), p["id"]))
        return 0

    library_by_name = {}
    for im in images:
        a = im["attributes"]
        if a.get("fileName") and a.get("state") not in (
                "UPLOAD_FAILED", "REJECTED", "INVALID"):
            library_by_name[a["fileName"]] = (im["id"], a.get("state"))
    uploaded = {}
    _only=[x for x in os.environ.get('CREATIVE_LOCALES','').split(',') if x]
    for locale, lang in LOCALES.items():
        if _only and locale not in _only:
            say("skip", "%s: not in CREATIVE_LOCALES" % locale)
            continue
        if locale not in locs:
            say("skip", "%s: no localization on version" % locale)
            continue
        existing = {p["attributes"].get("placementType"): p
                    for p in placements(c, locs[locale])}
        for placement_type, pattern in SLOTS.items():
            path = pattern % lang
            if placement_type in existing and not args.force:
                say("exists", "%s %s placement %s" %
                    (locale, placement_type, existing[placement_type]["id"]))
                continue
            if not os.path.exists(path):
                say("missing", "%s %s: no file %s; refusing to generate a placeholder" % (locale, placement_type, path))
                continue
                # Generate a branded es asset from the es screenshot frame.
                try:
                    from PIL import Image, ImageDraw
                    src = "store/fastlane/screenshots/es-MX/01_home.png"
                    shot = Image.open(src).convert("RGB")
                    w, h = (3840, 1646) if "HEADER" in placement_type else (3840, 2560)
                    canvas = Image.new("RGB", (w, h), (13, 27, 42))
                    scale = (h - 160) / shot.height
                    shot2 = shot.resize((int(shot.width * scale), h - 160))
                    canvas.paste(shot2, (w - shot2.width - 160, 80))
                    d = ImageDraw.Draw(canvas)
                    try:
                        from PIL import ImageFont
                        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 190)
                        font2 = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 110)
                    except Exception:
                        font = font2 = None
                    d.text((180, h // 2 - 260), "Security+ Prep", fill=(255, 255, 255), font=font)
                    d.text((180, h // 2 - 40), "SY0-801 · Preguntas explicadas", fill=(160, 200, 255), font=font2)
                    os.makedirs("/tmp/creative", exist_ok=True)
                    path = "/tmp/creative/%s-%s.png" % (locale, placement_type.lower())
                    canvas.save(path)
                    say("generated", path)
                except Exception as e:
                    say("missing", "%s %s: no file %s, generate failed %s" % (locale, placement_type, path, e))
                    continue
            name = path.replace("/", "_")
            if name in uploaded:
                image_id, state = uploaded[name]
            elif name in library_by_name and not args.force:
                image_id, state = library_by_name[name]
                say("reuse", "%s image=%s state=%s" % (name, image_id, state))
                uploaded[name] = (image_id, state)
            else:
                image_id, state = upload_image(c, library_id, path)
                uploaded[name] = (image_id, state)
            if placement_type in existing and args.force:
                try:
                    c.call("DELETE", "/v1/appAssetLibraryPlacements/%s"
                           % existing[placement_type]["id"])
                    say("deleted", "%s %s old placement" % (locale, placement_type))
                except RuntimeError as e:
                    say("blocked", "%s %s delete failed: %s" %
                        (locale, placement_type, e))
                    continue
            try:
                placement_id = place(c, locs[locale], placement_type, image_id)
                say("placed", "%s %s image=%s state=%s placement=%s" %
                    (locale, placement_type, image_id, state, placement_id))
            except RuntimeError as e:
                say("blocked", "%s %s image=%s state=%s placement failed: %s" %
                    (locale, placement_type, image_id, state, e))

    say("verify", "re-reading placements")
    for locale, loc_id in sorted(locs.items()):
        types = sorted(p["attributes"].get("placementType")
                       for p in placements(c, loc_id))
        say("verify", "%s: %s" % (locale, ", ".join(types) or "none"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
