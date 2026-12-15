#!/usr/bin/env python3
"""App Store Connect state/products/listings/images via the ASC API.

Modes: state | products | listings | images | availability | review-notes
Auth: ASC_KEY_P8 + ASC_KEY_ID + ASC_ISSUER_ID from env. Never printed.
One US base price per product; Apple equalises the other territories.
"""
import base64
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE = "com.roidnet.travel.packinglist"
BASE = "https://api.appstoreconnect.apple.com"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

SUBS = {  # product id -> (period, USD, en name, ar name)
    "pro_weekly": ("ONE_WEEK", "2.99", "Plus Weekly", "بلس أسبوعي"),
    "pro_monthly": ("ONE_MONTH", "3.99", "Plus Monthly", "بلس شهري"),
    "pro_yearly": ("ONE_YEAR", "19.99", "Plus Yearly", "بلس سنوي"),
    "pro_yrdisc": ("ONE_YEAR", "14.99", "Plus Yearly Offer", "بلس سنوي مخفّض"),
}
IAPS = {
    "pro_lifetime": ("39.99", "Plus Lifetime", "بلس مدى الحياة"),
    "pro_lifetime_discount": ("29.99", "Plus Lifetime Offer",
                              "بلس مدى الحياة مخفّض"),
}
BENEFIT = {"en-US": "All eight trip templates, every ad removed.",
           "ar-SA": "قوالب الرحلات الثمانية كلها، مع إزالة كل الإعلانات."}
REVIEW_NOTES = (
    "Packing List for Every Trip is an offline packing checklist for "
    "families, in English and Arabic. Pick one of eight trip templates "
    "(city, beach, winter, family visit in Syria, family visit in Turkey, "
    "Umrah, camping, work), enter adults/children and conditions, and the "
    "app builds a list split by bag and traveller with separate outgoing "
    "and return checkmarks. No account and no sign-in: all content is "
    "reachable immediately. Three templates are free; the other five are "
    "locked and open with any Plus purchase or one rewarded ad per "
    "template. Plus products (pro_weekly, pro_monthly, pro_yearly, "
    "pro_yrdisc subscriptions; pro_lifetime and pro_lifetime_discount "
    "one-time) all unlock the same entitlement: all eight templates and "
    "removal of every ad. External services: Google AdMob (banner and "
    "rewarded ads, non-personalised on iOS, no tracking prompt) and "
    "RevenueCat for purchase validation. Lists stay on the device; the "
    "app makes no weather, visa, airline, medical or religious claims. "
    "The Umrah template only organises belongings. No regional content "
    "differences. Contact: info@roidnet.com, +905510185488."
)


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def token():
    key = os.environ.get("ASC_KEY_P8", "").strip()
    kid = os.environ.get("ASC_KEY_ID", "").strip()
    iss = os.environ.get("ASC_ISSUER_ID", "").strip()
    if not (key and kid and iss):
        print("RESULT missing_secrets",
              [n for n, v in [("ASC_KEY_P8", key), ("ASC_KEY_ID", kid),
                              ("ASC_ISSUER_ID", iss)] if not v])
        sys.exit(1)
    if "BEGIN" not in key:
        key = ("-----BEGIN PRIVATE KEY-----\n" + key +
               "\n-----END PRIVATE KEY-----\n")
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": kid,
                                "typ": "JWT"}).encode())
    claim = b64url(json.dumps({
        "iss": iss, "iat": now, "exp": now + 1200,
        "aud": "appstoreconnect-v1"}).encode())
    signing = f"{header}.{claim}".encode()
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, utils
    priv = serialization.load_pem_private_key(key.encode(), password=None)
    der = priv.sign(signing, ec.ECDSA(hashes.SHA256()))
    r, s = utils.decode_dss_signature(der)
    sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
    return f"{header}.{claim}.{b64url(sig)}"


TOKEN = None


def http(method, path, body=None, raw=None, ctype="application/json"):
    url = path if path.startswith("http") else BASE + path
    data = raw if raw is not None else (
        json.dumps(body).encode() if body is not None else None)
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {TOKEN}", "Content-Type": ctype})
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            payload = resp.read().decode()
            return resp.status, json.loads(payload or "{}")
    except urllib.error.HTTPError as e:
        payload = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(payload or "{}")
        except json.JSONDecodeError:
            return e.code, {"raw": payload[:400]}


def app_id():
    st, data = http("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
    apps = data.get("data", [])
    print("APP_LOOKUP", st, [(a["id"], a["attributes"].get("name"))
                             for a in apps])
    if not apps:
        print("RESULT app_not_found")
        sys.exit(1)
    return apps[0]["id"]


def version_of(aid):
    st, data = http("GET", f"/v1/apps/{aid}/appStoreVersions?limit=10")
    for v in data.get("data", []):
        a = v["attributes"]
        print("VERSION", v["id"], a.get("versionString"),
              a.get("appStoreState"), a.get("releaseType"))
    versions = data.get("data", [])
    editable = [v for v in versions if v["attributes"].get("appStoreState")
                in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED",
                    "REJECTED", "METADATA_REJECTED")]
    return (editable or versions or [None])[0]


def state():
    aid = app_id()
    v = version_of(aid)
    st, data = http("GET", f"/v1/apps/{aid}/appAvailabilityV2")
    print("AVAILABILITY", st, json.dumps(data)[:300])
    if v:
        st, locs = http(
            "GET", f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
        for loc in locs.get("data", []):
            a = loc["attributes"]
            print("LOC", a.get("locale"), repr(a.get("description", "")[-160:]))
            st, sets = http(
                "GET",
                f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets"
                "?include=appScreenshots")
            for s in sets.get("data", []):
                print("SHOTS", a.get("locale"),
                      s["attributes"].get("screenshotDisplayType"),
                      len(s["relationships"]["appScreenshots"]["data"]))
    st, groups = http("GET", f"/v1/apps/{aid}/subscriptionGroups")
    for g in groups.get("data", []):
        print("GROUP", g["id"], g["attributes"].get("referenceName"))
        st, subs = http("GET", f"/v1/subscriptionGroups/{g['id']}/subscriptions")
        for s in subs.get("data", []):
            print("SUB", s["attributes"].get("productId"),
                  s["attributes"].get("state"))
    st, iaps = http("GET", f"/v2/apps/{aid}/inAppPurchases?limit=200")
    for i in iaps.get("data", []):
        print("IAP", i["attributes"].get("productId"),
              i["attributes"].get("state"))
    print("RESULT ok")


def price_point(path, usd):
    url = f"{path}?filter[territory]=USA&limit=200"
    seen = []
    for _ in range(10):
        st, data = http("GET", url)
        for p in data.get("data", []):
            seen.append(p["attributes"].get("customerPrice"))
            if p["attributes"].get("customerPrice") == usd:
                return p["id"]
        nxt = (data.get("links") or {}).get("next")
        if not nxt:
            break
        url = nxt.replace("https://api.appstoreconnect.apple.com", "")
    print("PRICE_POINT_NOT_FOUND", path, usd, seen[:5], seen[-5:])
    return None


def sub_availability(sid, pid):
    st, terr = http("GET", "/v1/territories?limit=200")
    tids = [t["id"] for t in terr.get("data", [])]
    st, data = http("POST", "/v1/subscriptionAvailabilities", {"data": {
        "type": "subscriptionAvailabilities",
        "attributes": {"availableInNewTerritories": True},
        "relationships": {
            "subscription": {"data": {"type": "subscriptions", "id": sid}},
            "availableTerritories": {"data": [
                {"type": "territories", "id": t} for t in tids]},
        }}})
    print("SUB_AVAILABILITY", pid, st, len(tids),
          json.dumps(data)[:200] if st >= 400 else "ok")


def products():
    aid = app_id()
    st, groups = http("GET", f"/v1/apps/{aid}/subscriptionGroups")
    group = None
    for g in groups.get("data", []):
        if g["attributes"].get("referenceName") == "Plus":
            group = g
    if group is None:
        st, data = http("POST", "/v1/subscriptionGroups", {"data": {
            "type": "subscriptionGroups",
            "attributes": {"referenceName": "Plus"},
            "relationships": {"app": {"data": {"type": "apps", "id": aid}}},
        }})
        print("GROUP_CREATE", st, json.dumps(data)[:300] if st >= 400 else "ok")
        if st >= 400:
            return
        group = data["data"]
    gid = group["id"]
    # Group localizations
    st, glocs = http("GET", f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")
    have = {l["attributes"]["locale"] for l in glocs.get("data", [])}
    for locale, name in [("en-US", "Packing List Plus"),
                         ("ar-SA", "قائمة السفر بلس")]:
        if locale not in have:
            st, data = http("POST", "/v1/subscriptionGroupLocalizations",
                            {"data": {"type": "subscriptionGroupLocalizations",
                                      "attributes": {"locale": locale,
                                                     "name": name},
                                      "relationships": {"subscriptionGroup": {
                                          "data": {"type": "subscriptionGroups",
                                                   "id": gid}}}}})
            print("GROUP_LOC", locale, st,
                  json.dumps(data)[:200] if st >= 400 else "ok")
    st, subs = http("GET", f"/v1/subscriptionGroups/{gid}/subscriptions")
    have_subs = {s["attributes"]["productId"]: s for s in subs.get("data", [])}
    for pid, (period, usd, en, ar) in SUBS.items():
        sub = have_subs.get(pid)
        if sub is None:
            st, data = http("POST", "/v1/subscriptions", {"data": {
                "type": "subscriptions",
                "attributes": {"name": en, "productId": pid,
                               "subscriptionPeriod": period,
                               "familySharable": False},
                "relationships": {"group": {"data": {
                    "type": "subscriptionGroups", "id": gid}}},
            }})
            print("SUB_CREATE", pid, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
            if st >= 400:
                continue
            sub = data["data"]
        sid = sub["id"]
        st, locs = http("GET", f"/v1/subscriptions/{sid}/subscriptionLocalizations")
        have_loc = {l["attributes"]["locale"] for l in locs.get("data", [])}
        for locale, name in [("en-US", en), ("ar-SA", ar)]:
            if locale not in have_loc:
                st, data = http("POST", "/v1/subscriptionLocalizations",
                                {"data": {"type": "subscriptionLocalizations",
                                          "attributes": {
                                              "locale": locale, "name": name,
                                              "description": BENEFIT[locale]},
                                          "relationships": {"subscription": {
                                              "data": {"type": "subscriptions",
                                                       "id": sid}}}}})
                print("SUB_LOC", pid, locale, st,
                      json.dumps(data)[:200] if st >= 400 else "ok")
        sub_availability(sid, pid)
        pp = price_point(f"/v1/subscriptions/{sid}/pricePoints", usd)
        if pp:
            st, data = http("POST", "/v1/subscriptionPrices", {"data": {
                "type": "subscriptionPrices",
                "attributes": {"startDate": None, "preserveCurrentPrice": False},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions",
                                              "id": sid}},
                    "subscriptionPricePoint": {"data": {
                        "type": "subscriptionPricePoints", "id": pp}},
                    "territory": {"data": {"type": "territories",
                                           "id": "USA"}},
                }}})
            print("SUB_PRICE_USA", pid, usd, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
            st, data = http(
                "GET",
                f"/v1/subscriptionPricePoints/{pp}/equalizations?include=territory&limit=200")
            eq = data.get("data", [])
            print("SUB_EQUALIZATIONS", pid, st, len(eq))
            for e in eq:
                terr = e["relationships"]["territory"]["data"]["id"]
                st2, d2 = http("POST", "/v1/subscriptionPrices", {"data": {
                    "type": "subscriptionPrices",
                    "attributes": {"startDate": None,
                                   "preserveCurrentPrice": False},
                    "relationships": {
                        "subscription": {"data": {"type": "subscriptions",
                                                  "id": sid}},
                        "subscriptionPricePoint": {"data": {
                            "type": "subscriptionPricePoints", "id": e["id"]}},
                        "territory": {"data": {"type": "territories",
                                               "id": terr}},
                    }}})
                if st2 >= 400:
                    print("SUB_PRICE_EQ_FAIL", pid, terr, st2,
                          json.dumps(d2)[:200])
                    break
            else:
                print("SUB_PRICES_ALL", pid, len(eq) + 1)
    st, iaps = http("GET", f"/v2/apps/{aid}/inAppPurchases?limit=200")
    have_iaps = {i["attributes"]["productId"]: i for i in iaps.get("data", [])}
    for pid, (usd, en, ar) in IAPS.items():
        iap = have_iaps.get(pid)
        if iap is None:
            st, data = http("POST", "/v2/inAppPurchases", {"data": {
                "type": "inAppPurchases",
                "attributes": {"name": en, "productId": pid,
                               "inAppPurchaseType": "NON_CONSUMABLE",
                               "familySharable": False},
                "relationships": {"app": {"data": {"type": "apps",
                                                   "id": aid}}},
            }})
            print("IAP_CREATE", pid, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
            if st >= 400:
                continue
            iap = data["data"]
        iid = iap["id"]
        st, locs = http("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations")
        have_loc = {l["attributes"]["locale"] for l in locs.get("data", [])}
        for locale, name in [("en-US", en), ("ar-SA", ar)]:
            if locale not in have_loc:
                st, data = http("POST", "/v1/inAppPurchaseLocalizations",
                                {"data": {"type": "inAppPurchaseLocalizations",
                                          "attributes": {
                                              "locale": locale, "name": name,
                                              "description": BENEFIT[locale]},
                                          "relationships": {"inAppPurchaseV2": {
                                              "data": {"type": "inAppPurchases",
                                                       "id": iid}}}}})
                print("IAP_LOC", pid, locale, st,
                      json.dumps(data)[:200] if st >= 400 else "ok")
        pp = price_point(f"/v2/inAppPurchases/{iid}/pricePoints", usd)
        if pp:
            st, data = http("POST", "/v1/inAppPurchasePriceSchedules",
                            {"data": {
                                "type": "inAppPurchasePriceSchedules",
                                "relationships": {
                                    "inAppPurchase": {"data": {
                                        "type": "inAppPurchases", "id": iid}},
                                    "baseTerritory": {"data": {
                                        "type": "territories", "id": "USA"}},
                                    "manualPrices": {"data": [{
                                        "type": "inAppPurchasePrices",
                                        "id": "${price1}"}]},
                                }},
                             "included": [{
                                 "type": "inAppPurchasePrices",
                                 "id": "${price1}",
                                 "attributes": {"startDate": None},
                                 "relationships": {
                                     "inAppPurchasePricePoint": {"data": {
                                         "type": "inAppPurchasePricePoints",
                                         "id": pp}}}}]})
            print("IAP_PRICE_SCHEDULE", pid, usd, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
    print("RESULT done")


def read_meta(locale, name):
    path = os.path.join(ROOT, "fastlane/metadata/ios", locale, name)
    with open(path, encoding="utf-8") as f:
        return f.read().strip()


def listings():
    aid = app_id()
    v = version_of(aid)
    if not v:
        print("RESULT no_version")
        return
    vid = v["id"]
    if v["attributes"].get("releaseType") != "MANUAL":
        st, data = http("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {
            "type": "appStoreVersions", "id": vid,
            "attributes": {"releaseType": "MANUAL"}}})
        print("RELEASE_TYPE_MANUAL", st,
              json.dumps(data)[:200] if st >= 400 else "ok")
    st, locs = http(
        "GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")
    have = {l["attributes"]["locale"]: l for l in locs.get("data", [])}
    for locale in ("en-US", "ar-SA"):
        attrs = {
            "description": read_meta(locale, "description.txt"),
            "keywords": read_meta(locale, "keywords.txt"),
            "supportUrl": "https://roidnet.com/",
            "marketingUrl": "https://roidnet.com/",
        }
        if locale in have:
            lid = have[locale]["id"]
            st, data = http(
                "PATCH", f"/v1/appStoreVersionLocalizations/{lid}",
                {"data": {"type": "appStoreVersionLocalizations", "id": lid,
                          "attributes": attrs}})
            print("LOC_PATCH", locale, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
        else:
            st, data = http("POST", "/v1/appStoreVersionLocalizations",
                            {"data": {"type": "appStoreVersionLocalizations",
                                      "attributes": {"locale": locale, **attrs},
                                      "relationships": {"appStoreVersion": {
                                          "data": {"type": "appStoreVersions",
                                                   "id": vid}}}}})
            print("LOC_CREATE", locale, st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
    # App info localizations: name/subtitle/privacy
    st, infos = http("GET", f"/v1/apps/{aid}/appInfos")
    for info in infos.get("data", []):
        st, ilocs = http(
            "GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations")
        have_i = {l["attributes"]["locale"]: l for l in ilocs.get("data", [])}
        for locale in ("en-US", "ar-SA"):
            attrs = {"name": read_meta(locale, "name.txt"),
                     "subtitle": read_meta(locale, "subtitle.txt"),
                     "privacyPolicyUrl":
                         "https://roidnet.com/links/app-privacy.html"}
            if locale in have_i:
                lid = have_i[locale]["id"]
                st, data = http(
                    "PATCH", f"/v1/appInfoLocalizations/{lid}",
                    {"data": {"type": "appInfoLocalizations", "id": lid,
                              "attributes": attrs}})
                print("APPINFO_PATCH", locale, st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
    print("RESULT done")


def upload_screenshot(set_id, path):
    with open(path, "rb") as f:
        raw = f.read()
    st, data = http("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": os.path.basename(path),
                       "fileSize": len(raw)},
        "relationships": {"appScreenshotSet": {"data": {
            "type": "appScreenshotSets", "id": set_id}}}}})
    if st >= 400:
        print("SHOT_RESERVE_FAIL", path, st, json.dumps(data)[:300])
        return False
    shot = data["data"]
    for op in shot["attributes"].get("uploadOperations", []):
        headers = {h["name"]: h["value"]
                   for h in op.get("requestHeaders", [])}
        chunk = raw[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk,
                                     method=op["method"], headers=headers)
        with urllib.request.urlopen(req, timeout=180) as resp:
            resp.read()
    checksum = hashlib.md5(raw).hexdigest()
    st, data = http("PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
    print("SHOT", os.path.basename(path), st,
          data.get("data", {}).get("attributes", {}).get(
              "assetDeliveryState", {}).get("state", ""))
    return st < 400


def images():
    aid = app_id()
    v = version_of(aid)
    vid = v["id"]
    st, locs = http(
        "GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations")
    for loc in locs.get("data", []):
        locale = loc["attributes"]["locale"]
        if locale not in ("en-US", "ar-SA"):
            continue
        st, sets = http(
            "GET",
            f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")
        have = {s["attributes"]["screenshotDisplayType"]: s
                for s in sets.get("data", [])}
        for display, folder in [("APP_IPHONE_67", "designed"),
                                ("APP_IPAD_PRO_3GEN_129", "ipad13")]:
            s = have.get(display)
            if s is None:
                st, data = http("POST", "/v1/appScreenshotSets", {"data": {
                    "type": "appScreenshotSets",
                    "attributes": {"screenshotDisplayType": display},
                    "relationships": {"appStoreVersionLocalization": {
                        "data": {"type": "appStoreVersionLocalizations",
                                 "id": loc["id"]}}}}})
                print("SET_CREATE", locale, display, st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
                if st >= 400:
                    continue
                s = data["data"]
            st, shots = http(
                "GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots")
            existing = shots.get("data", [])
            print("SET", locale, display, "existing", len(existing))
            for shot in existing:
                http("DELETE", f"/v1/appScreenshots/{shot['id']}")
            for i in range(1, 11):
                path = os.path.join(ROOT, "fastlane/screenshots", locale,
                                    folder, f"{i:02d}.png")
                upload_screenshot(s["id"], path)
    print("RESULT done")


def availability():
    aid = app_id()
    st, data = http("GET", f"/v1/apps/{aid}/appAvailabilityV2"
                    "?include=territoryAvailabilities")
    print("AVAILABILITY_BEFORE", st, json.dumps(data)[:300])
    st, terr = http("GET", "/v1/territories?limit=200")
    territories = [t["id"] for t in terr.get("data", [])]
    print("TERRITORIES", len(territories))
    included = []
    rels = []
    for i, t in enumerate(territories):
        tmp = f"${{ta{i}}}"
        rels.append({"type": "territoryAvailabilities", "id": tmp})
        included.append({
            "type": "territoryAvailabilities", "id": tmp,
            "attributes": {"available": True},
            "relationships": {"territory": {"data": {
                "type": "territories", "id": t}}}})
    st, data = http("POST", "/v2/appAvailabilities", {"data": {
        "type": "appAvailabilities",
        "attributes": {"availableInNewTerritories": True},
        "relationships": {
            "app": {"data": {"type": "apps", "id": aid}},
            "territoryAvailabilities": {"data": rels},
        }}, "included": included})
    print("AVAILABILITY_CREATE", st,
          json.dumps(data)[:400] if st >= 400 else "ok")
    print("RESULT done")


def review_notes():
    aid = app_id()
    v = version_of(aid)
    vid = v["id"]
    st, data = http("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
    detail = data.get("data")
    attrs = {
        "contactFirstName": "Muhammad", "contactLastName": "Ramadan",
        "contactEmail": "info@roidnet.com",
        "contactPhone": "+905510185488",
        "demoAccountRequired": False, "notes": REVIEW_NOTES,
    }
    if detail:
        st, data = http("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
                        {"data": {"type": "appStoreReviewDetails",
                                  "id": detail["id"], "attributes": attrs}})
        print("REVIEW_NOTES_PATCH", st,
              json.dumps(data)[:300] if st >= 400 else "ok")
    else:
        st, data = http("POST", "/v1/appStoreReviewDetails", {"data": {
            "type": "appStoreReviewDetails", "attributes": attrs,
            "relationships": {"appStoreVersion": {"data": {
                "type": "appStoreVersions", "id": vid}}}}})
        print("REVIEW_NOTES_CREATE", st,
              json.dumps(data)[:300] if st >= 400 else "ok")
    print("RESULT done")


def main():
    global TOKEN
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    TOKEN = token()
    print("TOKEN ok mode", mode)
    {"state": state, "verify": state, "products": products,
     "listings": listings, "images": images,
     "availability": availability,
     "review-notes": review_notes}[mode]()


if __name__ == "__main__":
    main()
