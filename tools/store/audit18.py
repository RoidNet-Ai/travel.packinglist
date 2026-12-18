#!/usr/bin/env python3
import base64, hashlib, json, os, sys, time, urllib.error, urllib.request

def http(method, url, body=None, headers=None):
    data = json.dumps(body).encode() if body is not None else None
    h = {"Content-Type": "application/json"}
    h.update(headers or {})
    req = urllib.request.Request(url, data=data, method=method, headers=h)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, json.loads(r.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        p = e.read().decode(errors="replace")
        try: return e.code, json.loads(p or "{}")
        except Exception: return e.code, {"raw": p[:500]}

# ---------- RevenueCat ----------
def rc():
    key = os.environ["REVENUECAT_DEV_KEY"].strip()
    H = {"Authorization": f"Bearer {key}"}
    B = "https://api.revenuecat.com/v2"
    for pid in ["projc35d44ab", "proj7ab04684"]:
        print("RC_PROJECT", pid)
        st, d = http("GET", f"{B}/projects/{pid}", headers=H)
        print(" project_get", st, d.get("name"))
        st, d = http("GET", f"{B}/projects/{pid}/apps?limit=100", headers=H)
        for a in d.get("items", []):
            det = a.get("play_store") or a.get("app_store") or {}
            flags = {k: v for k, v in det.items() if isinstance(v, bool) or k in ("package_name", "bundle_id")}
            print(" app", a.get("type"), a.get("name"), flags)
        st, d = http("GET", f"{B}/projects/{pid}/products?limit=100", headers=H)
        prods = d.get("items", [])
        print(" products", st, len(prods), sorted(str(p.get("store_identifier")) for p in prods))
        st, d = http("GET", f"{B}/projects/{pid}/entitlements?limit=100", headers=H)
        print(" entitlements", st, [e.get("lookup_key") for e in d.get("items", [])])
        st, d = http("GET", f"{B}/projects/{pid}/offerings?limit=100", headers=H)
        for o in d.get("items", []):
            st2, pk = http("GET", f"{B}/projects/{pid}/offerings/{o['id']}/packages?limit=100", headers=H)
            print(" offering", o.get("lookup_key"), "current" if o.get("is_current") else "",
                  "packages", len(pk.get("items", [])),
                  sorted(str(x.get("lookup_key")) for x in pk.get("items", [])))
        # customers: count only, no identifiers printed
        st, d = http("GET", f"{B}/projects/{pid}/metrics/overview", headers=H)
        print(" metrics", st, {m.get("id"): m.get("value") for m in d.get("metrics", [])})
        for path in [f"/projects/{pid}/customers?limit=100"]:
            st, d = http("GET", B + path, headers=H)
            if "items" in d:
                items = d["items"]
                print(" ", path.split("?")[0], st, "count_page", len(items),
                      "next", bool(d.get("next_page")),
                      "item_keys", sorted(items[0].keys()) if items else [])
                if "customers" in path and items:
                    from collections import Counter
                    for f in ("last_seen_platform", "last_seen_app_version", "last_seen_country"):
                        print("   agg", f, dict(Counter(str(i.get(f)) for i in items)))
                    print("   first_seen_range", min(str(i.get("first_seen_at")) for i in items),
                          max(str(i.get("first_seen_at")) for i in items))
                    print("   last_seen_range", min(str(i.get("last_seen_at")) for i in items),
                          max(str(i.get("last_seen_at")) for i in items))
            else:
                print(" ", path, st, json.dumps(d)[:300])

# ---------- App Store Connect ----------
def b64u(b): return base64.urlsafe_b64encode(b).rstrip(b"=").decode()
def asc_token():
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec, utils
    hdr = {"alg": "ES256", "kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}
    now = int(time.time())
    pay = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200,
           "aud": "appstoreconnect-v1"}
    msg = b64u(json.dumps(hdr).encode()) + "." + b64u(json.dumps(pay).encode())
    key = serialization.load_pem_private_key(os.environ["ASC_KEY_P8"].encode(), None)
    der = key.sign(msg.encode(), ec.ECDSA(hashes.SHA256()))
    r, s = utils.decode_dss_signature(der)
    sig = r.to_bytes(32, "big") + s.to_bytes(32, "big")
    return msg + "." + b64u(sig)

NOTES_FIX = None  # filled in fix mode from live notes

def asc(fix=False):
    tok = asc_token()
    H = {"Authorization": f"Bearer {tok}"}
    B = "https://api.appstoreconnect.apple.com"
    st, d = http("GET", f"{B}/v1/apps?filter[bundleId]=com.roidnet.travel.packinglist", headers=H)
    aid = d["data"][0]["id"]; print("ASC_APP", aid, d["data"][0]["attributes"].get("name"))
    st, d = http("GET", f"{B}/v1/apps/{aid}/appStoreVersions?limit=10&include=build", headers=H)
    builds = {x["id"]: x["attributes"].get("version") for x in d.get("included", [])}
    vid = None
    for v in d["data"]:
        a = v["attributes"]
        bid = ((v.get("relationships") or {}).get("build") or {}).get("data") or {}
        print("ASC_VERSION", v["id"], a.get("versionString"), a.get("appStoreState"),
              a.get("releaseType"), "build", builds.get(bid.get("id")))
        if a.get("appStoreState") == "WAITING_FOR_REVIEW": vid = v["id"]
    if not vid: vid = d["data"][0]["id"]
    st, d = http("GET", f"{B}/v1/appStoreVersions/{vid}/appStoreReviewDetail", headers=H)
    det = d.get("data"); print("REVIEW_DETAIL_GET", st, det["id"] if det else None)
    notes = (det or {}).get("attributes", {}).get("notes", "")
    print("NOTES_BEGIN"); print(notes); print("NOTES_END")
    if fix and det:
        new = notes.replace("pro_lifetime and pro_lifetime_discount",
                            "pro_lifetime_pack and pro_lifetime_discount")
        new = new.replace("(pro_lifetime)", "(pro_lifetime_pack)")
        if new == notes:
            print("NOTES_FIX no_change_needed")
        else:
            attrs = dict(det["attributes"]); attrs["notes"] = new
            attrs = {k: v for k, v in attrs.items() if v is not None}
            st, d = http("PATCH", f"{B}/v1/appStoreReviewDetails/{det['id']}",
                         {"data": {"type": "appStoreReviewDetails", "id": det["id"],
                                   "attributes": attrs}}, H)
            print("NOTES_PATCH", st, json.dumps(d)[:400] if st >= 400 else "ok")
            st, d = http("GET", f"{B}/v1/appStoreVersions/{vid}/appStoreReviewDetail", headers=H)
            print("NOTES_READBACK", st)
            print((d.get("data") or {}).get("attributes", {}).get("notes", ""))
    st, d = http("GET", f"{B}/v1/apps/{aid}/inAppPurchasesV2?limit=200", headers=H)
    for i in d.get("data", []):
        print("ASC_IAP", i["attributes"].get("productId"), i["attributes"].get("state"))
    st, d = http("GET", f"{B}/v1/apps/{aid}/subscriptionGroups", headers=H)
    for g in d.get("data", []):
        st, subs = http("GET", f"{B}/v1/subscriptionGroups/{g['id']}/subscriptions", headers=H)
        for s in subs.get("data", []):
            print("ASC_SUB", s["attributes"].get("productId"), s["attributes"].get("state"))
    # review submissions + items
    st, d = http("GET", f"{B}/v1/apps/{aid}/reviewSubmissions?limit=10", headers=H)
    print("SUBMISSIONS", st)
    for sub in d.get("data", []):
        print(" submission", sub["id"], sub["attributes"].get("state"),
              sub["attributes"].get("submittedDate"))
        st2, items = http("GET", f"{B}/v1/reviewSubmissions/{sub['id']}/items?limit=100", headers=H)
        for it in items.get("data", []):
            rel = it.get("relationships") or {}
            kinds = {k: (v.get("data") or {}).get("id") for k, v in rel.items() if (v.get("data") or {}).get("id")}
            print("  item", it["attributes"].get("state"), kinds)

# ---------- Google Play ----------
def play():
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding
    sa = json.loads(os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON") or os.environ["PLAY_SERVICE_ACCOUNT_JSON"])
    now = int(time.time())
    hdr = {"alg": "RS256", "typ": "JWT"}
    pay = {"iss": sa["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
           "aud": "https://oauth2.googleapis.com/token", "iat": now, "exp": now + 3600}
    msg = b64u(json.dumps(hdr).encode()) + "." + b64u(json.dumps(pay).encode())
    key = serialization.load_pem_private_key(sa["private_key"].encode(), None)
    sig = key.sign(msg.encode(), padding.PKCS1v15(), hashes.SHA256())
    jwt = msg + "." + b64u(sig)
    import urllib.parse
    req = urllib.request.Request("https://oauth2.googleapis.com/token",
        data=urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                     "assertion": jwt}).encode())
    with urllib.request.urlopen(req, timeout=60) as r:
        tok = json.loads(r.read())["access_token"]
    H = {"Authorization": f"Bearer {tok}"}
    B = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.roidnet.travel.packinglist"
    st, conv = http("POST", f"{B}/pricing:convertRegionPrices",
                    {"price": {"currencyCode": "USD", "units": "1", "nanos": 0}}, H)
    rver = (conv.get("regionVersion") or {}).get("version") or "2025/03"
    print("REGION_VERSION", st, rver)
    st, d = http("GET", f"{B}/oneTimeProducts", headers=H)
    print("PLAY_OTPS", st)
    for p in d.get("oneTimeProducts", []):
        opts = [(o.get("purchaseOptionId"), o.get("state"),
                 len(o.get("regionalPricingAndAvailabilityConfigs", [])))
                for o in p.get("purchaseOptions", [])]
        print(" otp", p.get("productId"), opts,
              "listings", [l.get("languageCode") for l in p.get("listings", [])])
    st, d = http("GET", f"{B}/subscriptions", headers=H)
    print("PLAY_SUBS", st)
    for p in d.get("subscriptions", []):
        print(" sub", p.get("productId"),
              [(bp.get("basePlanId"), bp.get("state")) for bp in p.get("basePlans", [])])

def play_activate():
    # Activate only the two correct one-time products; never packing_pack_lifetime.
    import urllib.parse
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding
    sa = json.loads(os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON") or os.environ["PLAY_SERVICE_ACCOUNT_JSON"])
    now = int(time.time())
    msg = b64u(json.dumps({"alg": "RS256", "typ": "JWT"}).encode()) + "." + b64u(json.dumps(
        {"iss": sa["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
         "aud": "https://oauth2.googleapis.com/token", "iat": now, "exp": now + 3600}).encode())
    key = serialization.load_pem_private_key(sa["private_key"].encode(), None)
    jwt = msg + "." + b64u(key.sign(msg.encode(), padding.PKCS1v15(), hashes.SHA256()))
    req = urllib.request.Request("https://oauth2.googleapis.com/token",
        data=urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                     "assertion": jwt}).encode())
    with urllib.request.urlopen(req, timeout=60) as r:
        tok = json.loads(r.read())["access_token"]
    H = {"Authorization": f"Bearer {tok}"}
    B = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.roidnet.travel.packinglist"
    st, conv = http("POST", f"{B}/pricing:convertRegionPrices",
                    {"price": {"currencyCode": "USD", "units": "1", "nanos": 0}}, H)
    rver = (conv.get("regionVersion") or {}).get("version") or "2025/03"
    print("REGION_VERSION", st, rver)
    st, d = http("GET", f"{B}/oneTimeProducts", headers=H)
    have = {x["productId"]: x for x in d.get("oneTimeProducts", [])}
    for pid in ("pro_lifetime", "pro_lifetime_discount"):
        prod = have.get(pid)
        if not prod:
            print("OTP_MISSING", pid); continue
        for o in prod.get("purchaseOptions", []):
            o["state"] = "ACTIVE"
        st, d = http("POST",
            f"{B}/oneTimeProducts/{pid}/purchaseOptions:batchUpdateStates",
            {"requests": [{"activatePurchaseOptionRequest": {
                "packageName": "com.roidnet.travel.packinglist",
                "productId": pid, "purchaseOptionId": "buy"}}]}, H)
        print("OTP_ACTIVATE_BATCH", pid, st,
              json.dumps(d)[:400] if st >= 400 else "ok")
        for casing in ("onetimeproducts",):
            st, d = http("PATCH",
                f"{B}/{casing}/{pid}?updateMask=purchaseOptions&regionsVersion.version={rver}",
                prod, H)
            print("OTP_ACTIVATE_PATCH", pid, casing, st,
                  json.dumps(d)[:400] if st >= 400 else "ok")
            if st < 400: break
    play()

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("all", "rc"): rc()
    if mode in ("all", "asc"): asc(fix=False)
    if mode == "fix-notes": asc(fix=True)
    if mode in ("all", "play"): play()
    if mode == "play-activate": play_activate()
    print("RESULT done")
