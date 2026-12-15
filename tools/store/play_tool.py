#!/usr/bin/env python3
"""Google Play state/products/listings/images via the Play Developer API.

Modes: state | products | listings | images | verify
Auth: service-account JSON in env PLAY_SERVICE_ACCOUNT_JSON (or the first
of the fleet's known names that is set). Secrets are never printed.
Prices are one US base price per product; Play converts per region.
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

PKG = "com.roidnet.travel.packinglist"
BASE = "https://androidpublisher.googleapis.com/androidpublisher/v3"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# product id -> (kind, period, USD)
PRODUCTS = {
    "pro_weekly": ("sub", "P1W", "2.99"),
    "pro_monthly": ("sub", "P1M", "3.99"),
    "pro_yearly": ("sub", "P1Y", "19.99"),
    "pro_yrdisc": ("sub", "P1Y", "14.99"),
    "pro_lifetime": ("otp", None, "39.99"),
    "pro_lifetime_discount": ("otp", None, "29.99"),
}
NAMES = {
    "en-US": {
        "pro_weekly": "Plus Weekly", "pro_monthly": "Plus Monthly",
        "pro_yearly": "Plus Yearly", "pro_yrdisc": "Plus Yearly Offer",
        "pro_lifetime": "Plus Lifetime",
        "pro_lifetime_discount": "Plus Lifetime Offer",
    },
    "ar": {
        "pro_weekly": "بلس أسبوعي", "pro_monthly": "بلس شهري",
        "pro_yearly": "بلس سنوي", "pro_yrdisc": "بلس سنوي مخفّض",
        "pro_lifetime": "بلس مدى الحياة",
        "pro_lifetime_discount": "بلس مدى الحياة مخفّض",
    },
}
BENEFIT = {
    "en-US": "All eight trip templates, every ad removed.",
    "ar": "قوالب الرحلات الثمانية كلها، مع إزالة كل الإعلانات.",
}


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token():
    raw = ""
    for name in ("PLAY_SERVICE_ACCOUNT_JSON", "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON",
                 "PLAY_SA_JSON", "SERVICE_ACCOUNT_JSON"):
        if os.environ.get(name, "").strip():
            raw = os.environ[name].strip()
            break
    if not raw:
        print("RESULT missing_secret PLAY_SERVICE_ACCOUNT_JSON")
        sys.exit(1)
    sa = json.loads(raw)
    now = int(time.time())
    header = b64url(json.dumps({"alg": "RS256", "typ": "JWT"}).encode())
    claim = b64url(json.dumps({
        "iss": sa["client_email"],
        "scope": "https://www.googleapis.com/auth/androidpublisher",
        "aud": "https://oauth2.googleapis.com/token",
        "iat": now, "exp": now + 3600,
    }).encode())
    signing = f"{header}.{claim}".encode()
    # RS256 via openssl-free path: use cryptography if present, else PyJWT.
    try:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding
        key = serialization.load_pem_private_key(
            sa["private_key"].encode(), password=None)
        sig = key.sign(signing, padding.PKCS1v15(), hashes.SHA256())
    except ImportError:
        import jwt as pyjwt
        token = pyjwt.encode(json.loads(base64.urlsafe_b64decode(
            claim + "==")), sa["private_key"], algorithm="RS256",
            headers={"typ": "JWT"})
        return exchange(token)
    return exchange(f"{header}.{claim}.{b64url(sig)}")


def exchange(assertion):
    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": assertion,
    }).encode()
    req = urllib.request.Request(
        "https://oauth2.googleapis.com/token", data=body, method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read())["access_token"]


TOKEN = None


def http(method, url, body=None, raw=None, ctype="application/json"):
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


def money(usd):
    units, _, frac = usd.partition(".")
    return {"currencyCode": "USD", "units": units,
            "nanos": int((frac + "000000000")[:9])}


def regions():
    st, data = http("POST", f"{BASE}/applications/{PKG}/pricing:convertRegionPrices",
                    {"price": money("1")})
    return st, data


def convert(usd):
    st, data = http("POST",
                    f"{BASE}/applications/{PKG}/pricing:convertRegionPrices",
                    {"price": money(usd)})
    if st != 200:
        print("CONVERT_FAILED", st, json.dumps(data)[:300])
        sys.exit(1)
    return data


def new_edit():
    st, data = http("POST", f"{BASE}/applications/{PKG}/edits", {})
    if st >= 400:
        print("EDIT_FAILED", st, json.dumps(data)[:300])
        sys.exit(1)
    return data["id"]


def commit(edit):
    st, data = http("POST",
                    f"{BASE}/applications/{PKG}/edits/{edit}:commit"
                    "?changesNotSentForReview=true", {})
    print("COMMIT", st, json.dumps(data)[:200] if st >= 400 else "ok")
    return st < 400


def state():
    edit = new_edit()
    st, tracks = http("GET", f"{BASE}/applications/{PKG}/edits/{edit}/tracks")
    for t in tracks.get("tracks", []):
        print("TRACK", t.get("track"),
              [(r.get("status"), r.get("versionCodes"), r.get("name"))
               for r in t.get("releases", [])])
    st, subs = http("GET", f"{BASE}/applications/{PKG}/subscriptions")
    print("SUBS", st, [s.get("productId") for s in subs.get("subscriptions", [])])
    st, otps = http("GET", f"{BASE}/applications/{PKG}/oneTimeProducts")
    print("OTPS", st, [o.get("productId") for o in otps.get("oneTimeProducts", [])])
    st, listings = http("GET", f"{BASE}/applications/{PKG}/edits/{edit}/listings")
    for l in listings.get("listings", []):
        print("LISTING", l.get("language"), repr(l.get("title")),
              "desc_chars", len(l.get("fullDescription", "")))
    for lang in ("en-US", "ar"):
        for kind in ("icon", "featureGraphic", "phoneScreenshots"):
            st, imgs = http(
                "GET",
                f"{BASE}/applications/{PKG}/edits/{edit}/listings/{lang}/{kind}")
            print("IMAGES", lang, kind, st, len(imgs.get("images", [])))
    http("DELETE", f"{BASE}/applications/{PKG}/edits/{edit}")
    print("RESULT ok")


def products():
    st, subs = http("GET", f"{BASE}/applications/{PKG}/subscriptions")
    have_subs = {s["productId"]: s for s in subs.get("subscriptions", [])}
    st, otps = http("GET", f"{BASE}/applications/{PKG}/oneTimeProducts")
    have_otps = {o["productId"]: o for o in otps.get("oneTimeProducts", [])}
    for pid, (kind, period, usd) in PRODUCTS.items():
        conv = convert(usd)
        regional = conv.get("convertedRegionPrices", {})
        print("CONV_KEYS", sorted(conv.keys()),
              conv.get("regionPricesVersion"))
        rver = (conv.get("regionPricesVersion") or {}).get("version") or "2022/02"
        if kind == "sub":
            base_plan = {
                "basePlanId": "monthly" if period == "P1M" else
                "weekly" if period == "P1W" else "yearly",
                "state": "ACTIVE",
                "autoRenewingBasePlanType": {"billingPeriodDuration": period},
                "regionalConfigs": [
                    {"regionCode": rc, "price": v["price"],
                     "newSubscriberAvailability": True}
                    for rc, v in regional.items()],
                "otherRegionsConfig": {
                    "usdPrice": money(usd), "eurPrice": conv.get("convertedOtherRegionsPrice", {}).get("eurPrice", money(usd)),
                    "newSubscriberAvailability": True},
            }
            body = {
                "packageName": PKG, "productId": pid,
                "listings": [
                    {"languageCode": lang, "title": NAMES[lang][pid],
                     "benefits": [BENEFIT[lang]]}
                    for lang in ("en-US", "ar")],
                "basePlans": [base_plan],
            }
            if pid in have_subs:
                st, data = http(
                    "PATCH",
                    f"{BASE}/applications/{PKG}/subscriptions/{pid}"
                    "?updateMask=listings,basePlans&regionsVersion.version={rver}",
                    body)
                print("SUB_PATCH", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
            else:
                st, data = http(
                    "POST",
                    f"{BASE}/applications/{PKG}/subscriptions"
                    f"?productId={pid}&regionsVersion.version={rver}", body)
                print("SUB_CREATE", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
                if st < 400:
                    st2, data2 = http(
                        "POST",
                        f"{BASE}/applications/{PKG}/subscriptions/{pid}"
                        f"/basePlans/{base_plan['basePlanId']}:activate", {})
                    print("SUB_ACTIVATE", pid, st2,
                          json.dumps(data2)[:200] if st2 >= 400 else "ok")
        else:
            body = {
                "packageName": PKG, "productId": pid,
                "listings": [
                    {"languageCode": lang, "title": NAMES[lang][pid],
                     "description": BENEFIT[lang]}
                    for lang in ("en-US", "ar")],
                "purchaseOptions": [{
                    "purchaseOptionId": "buy", "state": "ACTIVE",
                    "buyOption": {"legacyCompatible": True},
                    "regionalPricingAndAvailabilityConfigs": [
                        {"regionCode": rc, "price": v["price"],
                         "availability": "AVAILABLE"}
                        for rc, v in regional.items()],
                    "newRegionsConfig": {
                        "usdPrice": money(usd),
                        "eurPrice": conv.get("convertedOtherRegionsPrice", {}).get("eurPrice", money(usd)),
                        "availability": "AVAILABLE"},
                }],
            }
            if pid in have_otps:
                st, data = http(
                    "PATCH",
                    f"{BASE}/applications/{PKG}/oneTimeProducts/{pid}"
                    "?updateMask=listings,purchaseOptions&regionsVersion.version={rver}",
                    body)
                print("OTP_PATCH", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
            else:
                st, data = http(
                    "PATCH",
                    f"{BASE}/applications/{PKG}/oneTimeProducts/{pid}"
                    f"?updateMask=listings,purchaseOptions&allowMissing=true"
                    f"&regionsVersion.version={rver}", body)
                print("OTP_CREATE", pid, st,
                      json.dumps(data)[:300] if st >= 400 else usd)
    print("RESULT done")


def read_meta(lang, name):
    path = os.path.join(ROOT, "fastlane/metadata/android", lang, name)
    with open(path, encoding="utf-8") as f:
        return f.read().strip()


def listings():
    edit = new_edit()
    for lang in ("en-US", "ar"):
        body = {
            "language": lang,
            "title": read_meta(lang, "title.txt"),
            "shortDescription": read_meta(lang, "short_description.txt"),
            "fullDescription": read_meta(lang, "full_description.txt"),
        }
        st, data = http(
            "PUT", f"{BASE}/applications/{PKG}/edits/{edit}/listings/{lang}",
            body)
        print("LISTING_PUT", lang, st,
              json.dumps(data)[:300] if st >= 400 else body["title"])
    ok = commit(edit)
    print("RESULT", "ok" if ok else "commit_failed")


def upload_image(edit, lang, kind, path):
    with open(path, "rb") as f:
        raw = f.read()
    st, data = http(
        "POST",
        f"{UPLOAD}/applications/{PKG}/edits/{edit}/listings/{lang}/{kind}"
        "?uploadType=media", raw=raw, ctype="image/png")
    print("IMAGE", lang, kind, os.path.basename(path), st,
          json.dumps(data)[:200] if st >= 400 else "ok")
    return st < 400


def images():
    edit = new_edit()
    ok = True
    for lang in ("en-US", "ar"):
        base = os.path.join(ROOT, "fastlane/metadata/android", lang, "images")
        for kind, files in [
            ("icon", ["icon.png"]),
            ("featureGraphic", ["featureGraphic.png"]),
            ("phoneScreenshots",
             [f"phoneScreenshots/designed/{i:02d}.png" for i in range(1, 9)]),
        ]:
            st, _ = http(
                "DELETE",
                f"{BASE}/applications/{PKG}/edits/{edit}/listings/{lang}/{kind}")
            print("IMAGES_CLEAR", lang, kind, st)
            for rel in files:
                path = os.path.join(base, rel)
                if not os.path.exists(path):
                    print("IMAGE_MISSING_FILE", path)
                    ok = False
                    continue
                ok = upload_image(edit, lang, kind, path) and ok
    ok = commit(edit) and ok
    print("RESULT", "ok" if ok else "incomplete")


def main():
    global TOKEN
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    TOKEN = access_token()
    print("TOKEN ok mode", mode)
    {"state": state, "verify": state, "products": products,
     "listings": listings, "images": images}[mode]()


if __name__ == "__main__":
    main()
