#!/usr/bin/env python3
"""Store text audit/fix (Play + Apple). Modes: inspect, apply-play, apply-apple,
apply-play-images. Repo fastlane metadata is the source of truth for text.
Prints full live texts in inspect mode so errors are evidence-based.
Never prints secrets. Apple 429 stops that scope.
"""
import json, os, re, sys, time, glob
import jwt, requests
from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = os.environ["PACKAGE_NAME"]; BUNDLE = os.environ.get("BUNDLE_ID", PKG)
TERMS = "https://roidnet.com/links/app-terms.html"
PRIVACY = "https://roidnet.com/links/app-privacy.html"
CONTACT = {"contactEmail": "info@roidnet.com", "contactPhone": "+905510185488",
           "contactWebsite": "https://roidnet.com/"}
PLAY_MAP = {"es-US": "es-ES"}

def flags(text):
    t = text or ""; f = []
    if re.search(r"[٠-٩۰-۹]", t): f.append("ARABIC_INDIC_DIGITS")
    if re.search(r"</?(en-US|en|ar|es|tr|de|fr)[^>]*>", t): f.append("LANG_TAG")
    if re.search(r"\bTODO\b|lorem|placeholder|\bTBD\b", t): f.append("PLACEHOLDER")
    if re.search(r"the best|#1|number one|guaranteed|ad-free|no ads|الأفضل|مضمون|بدون إعلانات", t, re.I): f.append("BANNED_CLAIM")
    if re.search(r"\+\d{9,}", t): f.append("PHONE_AS_TEXT")
    return f

def show(label, text):
    t = text or ""
    print(f"{label} len={len(t)} flags={flags(t)}")
    print(t)
    print(f"---END {label}---")

def read(path):
    return open(path, encoding="utf-8").read().strip() if os.path.exists(path) else None

def android_locales():
    out = []
    for d in sorted(glob.glob("fastlane/metadata/android/*")):
        if os.path.isdir(d):
            folder = os.path.basename(d)
            out.append((PLAY_MAP.get(folder, folder), folder))
    return out

def ios_locales():
    return [os.path.basename(d) for d in sorted(glob.glob("fastlane/metadata/ios/*")) if os.path.isdir(d)]

# ---------------- Play ----------------
def play_session():
    raw = os.environ.get("PLAY_SA_JSON") or os.environ.get("PLAY_SERVICE_ACCOUNT_JSON") or os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON")
    creds = service_account.Credentials.from_service_account_info(
        json.loads(raw), scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)

PB = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}"
PU = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}"

def play_inspect(s, eid):
    r = s.get(f"{PB}/edits/{eid}/details"); print("PLAY details", r.status_code, r.text[:1000])
    r = s.get(f"{PB}/edits/{eid}/listings"); print("PLAY listings", r.status_code)
    for l in (r.json().get("listings", []) if r.ok else []):
        lang = l.get("language")
        show(f"PLAY[{lang}] title", l.get("title"))
        show(f"PLAY[{lang}] short", l.get("shortDescription"))
        show(f"PLAY[{lang}] full", l.get("fullDescription"))
        for kind in ("icon", "featureGraphic", "phoneScreenshots", "sevenInchScreenshots", "tenInchScreenshots"):
            ri = s.get(f"{PB}/edits/{eid}/listings/{lang}/{kind}")
            print(f"PLAY images {lang} {kind} {ri.status_code} count={len(ri.json().get('images',[])) if ri.ok else ri.text[:200]}")
    r = s.get(f"{PB}/edits/{eid}/tracks"); print("PLAY tracks", r.status_code)
    for t in (r.json().get("tracks", []) if r.ok else []):
        for rel in t.get("releases", []):
            print(f"PLAY track={t.get('track')} release name={rel.get('name')!r} status={rel.get('status')} codes={rel.get('versionCodes')} fraction={rel.get('userFraction')}")
            for n in rel.get("releaseNotes", []):
                show(f"PLAY releaseNotes[{t.get('track')}/{n.get('language')}]", n.get("text"))

def play_commit(s, eid):
    r = s.post(f"{PB}/edits/{eid}:commit", params={"changesNotSentForReview": "false"})
    print("PLAY COMMIT_SEND", r.status_code, r.text[:800])
    if not r.ok and "changesNotSentForReview must not be set" in r.text:
        r = s.post(f"{PB}/edits/{eid}:commit")
        print("PLAY COMMIT_AUTO", r.status_code, r.text[:800])
    return r.ok

def play_apply(s, eid, images=False):
    ok = True
    r = s.get(f"{PB}/edits/{eid}/details"); details = r.json() if r.ok else {}
    print("PLAY details before", details)
    details.update(CONTACT); details.setdefault("defaultLanguage", "en-US")
    r = s.put(f"{PB}/edits/{eid}/details", json=details)
    print("PLAY details PUT", r.status_code, r.text[:400]); ok &= r.ok
    for code, folder in android_locales():
        m = f"fastlane/metadata/android/{folder}"
        body = {"language": code, "title": read(f"{m}/title.txt"),
                "shortDescription": read(f"{m}/short_description.txt"),
                "fullDescription": read(f"{m}/full_description.txt")}
        print("PLAY listing src", code, "title_len", len(body["title"] or ""),
              "short_len", len(body["shortDescription"] or ""), "full_len", len(body["fullDescription"] or ""),
              "flags", flags((body["title"] or "") + (body["shortDescription"] or "") + (body["fullDescription"] or "")))
        r = s.put(f"{PB}/edits/{eid}/listings/{code}", json=body)
        print("PLAY listing PUT", code, r.status_code, r.text[:400]); ok &= r.ok
        if images:
            base = f"{m}/images"
            designed = sorted(glob.glob(f"{base}/phoneScreenshots/designed/*.png"))[:8]
            for kind, files in [("icon", [f"{base}/icon.png"]),
                                ("featureGraphic", [f"{base}/featureGraphic.png"]),
                                ("phoneScreenshots", designed)]:
                rd = s.delete(f"{PB}/edits/{eid}/listings/{code}/{kind}")
                print("PLAY images clear", code, kind, rd.status_code)
                for f in files:
                    if not os.path.exists(f):
                        print("PLAY image MISSING", f); ok = False; continue
                    ru = s.post(f"{PU}/edits/{eid}/listings/{code}/{kind}",
                                params={"uploadType": "media"},
                                data=open(f, "rb").read(),
                                headers={"Content-Type": "image/png"})
                    print("PLAY image upload", code, kind, os.path.basename(f), ru.status_code, ru.text[:200] if not ru.ok else "ok")
                    ok &= ru.ok
    # production release notes: plain per-locale text from changelogs/default.txt
    notes = []
    for code, folder in android_locales():
        txt = read(f"fastlane/metadata/android/{folder}/changelogs/default.txt")
        if txt:
            print("PLAY notes src", code, "len", len(txt), "flags", flags(txt))
            notes.append({"language": code, "text": txt[:500]})
    r = s.get(f"{PB}/edits/{eid}/tracks/production")
    print("PLAY production GET", r.status_code, r.text[:500] if not r.ok else "")
    if r.ok and notes:
        track = r.json(); changed = False
        for rel in track.get("releases", []):
            if rel.get("releaseNotes") != notes:
                rel["releaseNotes"] = notes; changed = True
        print("PLAY production notes changed", changed, "releases", len(track.get("releases", [])))
        if changed and track.get("releases"):
            r2 = s.put(f"{PB}/edits/{eid}/tracks/production", json=track)
            print("PLAY production PUT", r2.status_code, r2.text[:800]); ok &= r2.ok
    if not ok:
        print("PLAY RESULT incomplete_not_committed"); s.delete(f"{PB}/edits/{eid}"); return False
    return play_commit(s, eid)

def play(mode):
    s = play_session()
    e = s.post(PB + "/edits", json={}); print("PLAY edit", e.status_code, e.text[:300] if not e.ok else "")
    e.raise_for_status(); eid = e.json()["id"]
    if mode == "inspect":
        play_inspect(s, eid); s.delete(f"{PB}/edits/{eid}"); print("PLAY inspect done (edit discarded)")
    else:
        ok = play_apply(s, eid, images=(mode == "apply-play-images"))
        print("PLAY RESULT", "ok" if ok else "failed")

# ---------------- Apple ----------------
ASC = "https://api.appstoreconnect.apple.com"
def asc_token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
                       "aud": "appstoreconnect-v1"}, os.environ["ASC_KEY_P8"],
                      algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def asc(method, path, body=None, **params):
    r = requests.request(method, ASC + path, params=params or None, json=body,
                         headers={"Authorization": "Bearer " + asc_token()}, timeout=60)
    if r.status_code == 429:
        print("ASC 429 RATE_LIMIT_STOP", path); raise SystemExit(3)
    try: d = r.json() if r.text else {}
    except Exception: d = {"raw": r.text[:500]}
    return r.status_code, d
def asc_all(path, **params):
    out, url, p = [], path, dict(params, limit=200)
    while url:
        s, d = asc("GET", url, **p)
        if s >= 300:
            print("ASC GET FAIL", url, s, json.dumps(d)[:500]); break
        out += d.get("data", [])
        nxt = (d.get("links") or {}).get("next")
        url = nxt.replace(ASC, "") if nxt else None; p = {}
    return out

EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "WAITING_FOR_REVIEW", "IN_REVIEW")

def apple_app():
    apps = asc_all("/v1/apps", **{"filter[bundleId]": BUNDLE})
    if not apps: print("APPLE app not found"); raise SystemExit(2)
    return apps[0]

def apple_inspect():
    app = apple_app(); aid = app["id"]
    print("APPLE app", aid, app["attributes"].get("name"), app["attributes"].get("bundleId"), app["attributes"].get("primaryLocale"))
    for info in asc_all(f"/v1/apps/{aid}/appInfos"):
        print("APPLE appInfo", info["id"], info["attributes"].get("appStoreState"), info["attributes"].get("state"))
        for loc in asc_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations"):
            a = loc["attributes"]; lc = a.get("locale")
            show(f"APPLE appInfo[{lc}] name", a.get("name"))
            show(f"APPLE appInfo[{lc}] subtitle", a.get("subtitle"))
            print(f"APPLE appInfo[{lc}] privacyPolicyUrl={a.get('privacyPolicyUrl')} privacyChoicesUrl={a.get('privacyChoicesUrl')}")
    s, d = asc("GET", f"/v1/apps/{aid}/appAvailabilityV2")
    print("APPLE availability", s, json.dumps(d)[:300])
    terr = asc_all(f"/v2/appAvailabilities/{aid}/territoryAvailabilities")
    avail = [i for i in terr if i.get("attributes", {}).get("available")]
    print("APPLE territories total", len(terr), "available", len(avail))
    for ver in asc_all(f"/v1/apps/{aid}/appStoreVersions"):
        a = ver["attributes"]
        print(f"APPLE version id={ver['id']} v={a.get('versionString')} state={a.get('appStoreState')} releaseType={a.get('releaseType')} copyright={a.get('copyright')!r}")
        s, rd = asc("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail")
        if s < 300 and rd.get("data"):
            ra = rd["data"]["attributes"]
            print(f"APPLE reviewDetail contact={ra.get('contactFirstName')} {ra.get('contactLastName')} {ra.get('contactEmail')} demo={ra.get('demoAccountName')!r} demoRequired={ra.get('demoAccountRequired')}")
            show("APPLE reviewNotes", ra.get("notes"))
        else:
            print("APPLE reviewDetail", s, json.dumps(rd)[:400])
        for loc in asc_all(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations"):
            a = loc["attributes"]; lc = a.get("locale")
            show(f"APPLE verLoc[{lc}] promotional", a.get("promotionalText"))
            show(f"APPLE verLoc[{lc}] description", a.get("description"))
            show(f"APPLE verLoc[{lc}] keywords", a.get("keywords"))
            kw = a.get("keywords") or ""
            parts = [p for p in kw.split(",") if p]
            print(f"APPLE verLoc[{lc}] kw_parts={len(parts)} kw_dupes={[p for p in set(parts) if parts.count(p)>1]} support={a.get('supportUrl')} marketing={a.get('marketingUrl')}")
            show(f"APPLE verLoc[{lc}] whatsNew", a.get("whatsNew"))
            for st_ in asc_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets", include="appScreenshots"):
                shots = st_.get("relationships", {}).get("appScreenshots", {}).get("data", [])
                print(f"APPLE shots {lc} {st_['attributes'].get('screenshotDisplayType')} count={len(shots)}")
            pls = asc_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/placements")
            print(f"APPLE placements {lc} {[p['attributes'].get('placementType') for p in pls]}")

def apple_apply():
    app = apple_app(); aid = app["id"]
    versions = asc_all(f"/v1/apps/{aid}/appStoreVersions")
    editable = [v for v in versions if v["attributes"].get("appStoreState") in EDITABLE[:4]]
    ver = (editable or versions or [None])[0]
    if not ver: print("APPLE no version"); return
    vid = ver["id"]; state = ver["attributes"].get("appStoreState")
    print("APPLE apply version", vid, ver["attributes"].get("versionString"), state)
    # version attrs: copyright + MANUAL (only if not already)
    attrs = {}
    if not ver["attributes"].get("copyright"): attrs["copyright"] = "2026 RoidNet"
    if ver["attributes"].get("releaseType") != "MANUAL": attrs["releaseType"] = "MANUAL"
    if attrs:
        s, d = asc("PATCH", f"/v1/appStoreVersions/{vid}",
                   {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}})
        print("APPLE version PATCH", attrs, s, json.dumps(d)[:500] if s >= 300 else "ok")
    # version localizations from repo
    have = {l["attributes"]["locale"]: l for l in asc_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")}
    for locale in ios_locales():
        m = f"fastlane/metadata/ios/{locale}"
        desc = read(f"{m}/description.txt") or ""
        # ensure labeled Terms (EULA) + Privacy footer in every locale
        if TERMS not in desc:
            desc = desc.rstrip() + f"\n\nTerms of Use (EULA): {TERMS}"
        if PRIVACY not in desc:
            desc = desc.rstrip() + f"\nPrivacy Policy: {PRIVACY}"
        a = {"description": desc, "keywords": read(f"{m}/keywords.txt"),
             "supportUrl": read(f"{m}/support_url.txt") or "https://roidnet.com/",
             "marketingUrl": read(f"{m}/marketing_url.txt") or "https://roidnet.com/"}
        promo = read(f"{m}/promotional_text.txt")
        if promo: a["promotionalText"] = promo[:170]
        wn = read(f"{m}/release_notes.txt")
        if wn: a["whatsNew"] = wn
        print("APPLE loc src", locale, "desc_len", len(desc), "kw_len", len(a["keywords"] or ""),
              "promo_len", len(a.get("promotionalText") or ""), "flags", flags(desc + (a["keywords"] or "")))
        if locale in have:
            lid = have[locale]["id"]
            s, d = asc("PATCH", f"/v1/appStoreVersionLocalizations/{lid}",
                       {"data": {"type": "appStoreVersionLocalizations", "id": lid, "attributes": a}})
            print("APPLE verLoc PATCH", locale, s, json.dumps(d)[:600] if s >= 300 else "ok")
            if s == 409 and "whatsNew" in json.dumps(d) and "whatsNew" in a:
                # First version: Apple does not allow whatsNew at all.
                a2 = {k: v for k, v in a.items() if k != "whatsNew"}
                s, d = asc("PATCH", f"/v1/appStoreVersionLocalizations/{lid}",
                           {"data": {"type": "appStoreVersionLocalizations", "id": lid, "attributes": a2}})
                print("APPLE verLoc PATCH retry-no-whatsNew", locale, s, json.dumps(d)[:600] if s >= 300 else "ok (whatsNew blocked: first version)")
        else:
            s, d = asc("POST", "/v1/appStoreVersionLocalizations",
                       {"data": {"type": "appStoreVersionLocalizations",
                                 "attributes": {"locale": locale, **a},
                                 "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
            print("APPLE verLoc CREATE", locale, s, json.dumps(d)[:600] if s >= 300 else "ok")
    # app info localizations
    for info in asc_all(f"/v1/apps/{aid}/appInfos"):
        print("APPLE appInfo", info["id"], info["attributes"].get("appStoreState"))
        have_i = {l["attributes"]["locale"]: l for l in asc_all(f"/v1/appInfos/{info['id']}/appInfoLocalizations")}
        for locale in ios_locales():
            m = f"fastlane/metadata/ios/{locale}"
            a = {"name": read(f"{m}/name.txt"), "subtitle": read(f"{m}/subtitle.txt"),
                 "privacyPolicyUrl": read(f"{m}/privacy_url.txt") or PRIVACY}
            a = {k: v for k, v in a.items() if v}
            if locale in have_i:
                lid = have_i[locale]["id"]
                s, d = asc("PATCH", f"/v1/appInfoLocalizations/{lid}",
                           {"data": {"type": "appInfoLocalizations", "id": lid, "attributes": a}})
                print("APPLE appInfoLoc PATCH", locale, s, json.dumps(d)[:600] if s >= 300 else "ok")
            else:
                s, d = asc("POST", "/v1/appInfoLocalizations",
                           {"data": {"type": "appInfoLocalizations",
                                     "attributes": {"locale": locale, **a},
                                     "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}})
                print("APPLE appInfoLoc CREATE", locale, s, json.dumps(d)[:600] if s >= 300 else "ok")
    # review notes from repo if present
    notes = read("store/ios/review_notes.txt") or read("docs/store/app-review-notes.txt") or read("store/review_notes.txt")
    if notes:
        s, rd = asc("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
        if s < 300 and rd.get("data"):
            rid = rd["data"]["id"]
            if (rd["data"]["attributes"].get("notes") or "").strip() != notes.strip():
                s2, d2 = asc("PATCH", f"/v1/appStoreReviewDetails/{rid}",
                             {"data": {"type": "appStoreReviewDetails", "id": rid, "attributes": {"notes": notes}}})
                print("APPLE reviewNotes PATCH", s2, json.dumps(d2)[:500] if s2 >= 300 else "ok")
            else:
                print("APPLE reviewNotes already matches repo")
        else:
            print("APPLE reviewDetail missing", s, json.dumps(rd)[:400])
    print("APPLE RESULT done")

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "inspect"
    if mode == "inspect":
        play("inspect"); apple_inspect()
    elif mode in ("apply-play", "apply-play-images"):
        play(mode)
    elif mode == "apply-apple":
        apple_apply()
    elif mode == "inspect-apple":
        apple_inspect()
    elif mode == "inspect-play":
        play("inspect")
    print("DONE", mode)
