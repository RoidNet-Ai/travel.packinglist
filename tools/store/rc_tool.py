#!/usr/bin/env python3
"""RevenueCat align via REST API v2: project, apps, products, entitlement,
offerings, and store-credential push from CI secrets. Never prints secrets.

Modes: state | align | credentials | sdk-keys
"""
import json
import os
import sys
import urllib.error
import urllib.request

BASE = "https://api.revenuecat.com/v2"
NAME = "travel.packinglist"
PKG = "com.roidnet.travel.packinglist"
PRODUCTS = ["pro_weekly", "pro_monthly", "pro_yearly", "pro_yrdisc",
            "pro_lifetime", "pro_lifetime_discount"]
KEY = os.environ.get("REVENUECAT_DEV_KEY", "").strip()


def http(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, method=method,
                                 headers={
                                     "Authorization": f"Bearer {KEY}",
                                     "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        payload = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(payload or "{}")
        except json.JSONDecodeError:
            return e.code, {"raw": payload[:400]}


PROJECT_ID = "projc35d44ab"


def project(create=False):
    print("PROJECT", PROJECT_ID, NAME)
    return {"id": PROJECT_ID, "name": NAME}
    if create:
        st, data = http("POST", "/projects", {"name": NAME})
        print("PROJECT_CREATE", st,
              json.dumps(data)[:300] if st >= 400 else data.get("id"))
        if st < 400:
            return data
    print("PROJECT_NOT_FOUND")
    return None


def apps(pid, create=False):
    st, data = http("GET", f"/projects/{pid}/apps?limit=100")
    items = data.get("items", [])
    for a in items:
        print("APP", a["id"], a.get("type"), a.get("name"),
              json.dumps(a.get("play_store") or a.get("app_store") or {})[:200])
    if create:
        have = {a.get("type") for a in items}
        if "play_store" not in have:
            st, data = http("POST", f"/projects/{pid}/apps", {
                "name": NAME, "type": "play_store",
                "play_store": {"package_name": PKG}})
            print("APP_CREATE_PLAY", st,
                  json.dumps(data)[:300] if st >= 400 else data.get("id"))
            if st < 400:
                items.append(data)
        if "app_store" not in have:
            st, data = http("POST", f"/projects/{pid}/apps", {
                "name": NAME, "type": "app_store",
                "app_store": {"bundle_id": PKG}})
            print("APP_CREATE_IOS", st,
                  json.dumps(data)[:300] if st >= 400 else data.get("id"))
            if st < 400:
                items.append(data)
    return items


def state():
    p = project()
    if not p:
        return
    pid = p["id"]
    apps(pid)
    st, data = http("GET", f"/projects/{pid}/products?limit=100")
    for prod in data.get("items", []):
        print("PRODUCT", prod.get("store_identifier"), prod.get("type"),
              prod.get("app_id"))
    st, data = http("GET", f"/projects/{pid}/entitlements?limit=100")
    for e in data.get("items", []):
        print("ENTITLEMENT", e.get("lookup_key"), e["id"])
    st, data = http("GET", f"/projects/{pid}/offerings?limit=100")
    for o in data.get("items", []):
        print("OFFERING", o.get("lookup_key"), o["id"],
              "current" if o.get("is_current") else "")
    print("RESULT ok")


def align():
    p = project(create=True)
    if not p:
        return
    pid = p["id"]
    app_items = apps(pid, create=True)
    store_apps = [a for a in app_items
                  if a.get("type") in ("play_store", "app_store")]
    st, data = http("GET", f"/projects/{pid}/products?limit=100")
    have = {(prod.get("app_id"), prod.get("store_identifier")): prod
            for prod in data.get("items", [])}
    product_ids = []
    base_plans = {"pro_weekly": "weekly", "pro_monthly": "monthly",
                  "pro_yearly": "yearly", "pro_yrdisc": "yearly"}
    for app in store_apps:
        for sid in PRODUCTS:
            store_sid = sid
            if app.get("type") == "play_store" and sid in base_plans:
                store_sid = f"{sid}:{base_plans[sid]}"
            if app.get("type") == "app_store" and sid == "pro_lifetime":
                store_sid = "pro_lifetime_pack"
            prod = have.get((app["id"], store_sid))
            if prod is None:
                st, data = http("POST", f"/projects/{pid}/products", {
                    "store_identifier": store_sid, "app_id": app["id"],
                    "type": "subscription" if sid in PRODUCTS[:4]
                    else "non_consumable",
                    "display_name": sid})
                print("PRODUCT_CREATE", app.get("type"), sid, st,
                      json.dumps(data)[:300] if st >= 400 else data.get("id"))
                if st >= 400:
                    continue
                prod = data
                have[(app["id"], store_sid)] = prod
            else:
                print("PRODUCT_EXISTS", app.get("type"), sid)
            product_ids.append(prod["id"])
    st, data = http("GET", f"/projects/{pid}/entitlements?limit=100")
    ent = next((e for e in data.get("items", [])
                if e.get("lookup_key") == "pro"), None)
    if ent is None:
        st, data = http("POST", f"/projects/{pid}/entitlements", {
            "lookup_key": "pro", "display_name": "Plus"})
        print("ENTITLEMENT_CREATE", st,
              json.dumps(data)[:300] if st >= 400 else data.get("id"))
        ent = data if st < 400 else None
    if ent:
        st, data = http(
            "POST",
            f"/projects/{pid}/entitlements/{ent['id']}/actions/attach_products",
            {"product_ids": product_ids})
        print("ENTITLEMENT_ATTACH", st, len(product_ids),
              json.dumps(data)[:300] if st >= 400 else "ok")
    st, data = http("GET", f"/projects/{pid}/offerings?limit=100")
    offerings = {o.get("lookup_key"): o for o in data.get("items", [])}
    pkg_keys = {"pro_weekly": "$rc_weekly", "pro_monthly": "$rc_monthly",
                "pro_yearly": "$rc_annual", "pro_yrdisc": "yearly_discount",
                "pro_lifetime": "$rc_lifetime",
                "pro_lifetime_discount": "lifetime_discount"}
    for lookup, is_current in [("default", True), ("welcome", False)]:
        off = offerings.get(lookup)
        if off is None:
            st, data = http("POST", f"/projects/{pid}/offerings", {
                "lookup_key": lookup, "display_name": lookup.title()})
            print("OFFERING_CREATE", lookup, st,
                  json.dumps(data)[:300] if st >= 400 else data.get("id"))
            if st >= 400:
                continue
            off = data
        if is_current and not off.get("is_current"):
            st, data = http("PATCH", f"/projects/{pid}/offerings/{off['id']}",
                            {"is_current": True})
            print("OFFERING_CURRENT", lookup, st,
                  json.dumps(data)[:200] if st >= 400 else "ok")
        st, pkgs = http(
            "GET", f"/projects/{pid}/offerings/{off['id']}/packages?limit=100")
        have_pkg = {pk.get("lookup_key"): pk for pk in pkgs.get("items", [])}
        for sid in PRODUCTS:
            key = pkg_keys[sid]
            pk = have_pkg.get(key)
            if pk is None:
                st, data = http(
                    "POST",
                    f"/projects/{pid}/offerings/{off['id']}/packages",
                    {"lookup_key": key, "display_name": sid, "position": 1})
                print("PACKAGE_CREATE", lookup, key, st,
                      json.dumps(data)[:300] if st >= 400 else data.get("id"))
                if st >= 400:
                    continue
                pk = data
            ids = []
            for a in store_apps:
                ssid = sid
                if a.get("type") == "play_store" and sid in base_plans:
                    ssid = f"{sid}:{base_plans[sid]}"
                if a.get("type") == "app_store" and sid == "pro_lifetime":
                    ssid = "pro_lifetime_pack"
                if (a["id"], ssid) in have:
                    ids.append(have[(a["id"], ssid)]["id"])
            if ids:
                st, data = http(
                    "POST",
                    f"/projects/{pid}/packages/{pk['id']}/actions/attach_products",
                    {"products": [{"product_id": i,
                                   "eligibility_criteria": "all"}
                                  for i in ids]})
                print("PACKAGE_ATTACH", lookup, key, st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
    print("RESULT done")


def credentials():
    p = project()
    if not p:
        return
    pid = p["id"]
    for app in apps(pid):
        if app.get("type") == "app_store":
            body = {"app_store": {
                "app_store_connect_api_key":
                    os.environ.get("ASC_KEY_P8", ""),
                "app_store_connect_api_key_id":
                    os.environ.get("ASC_KEY_ID", ""),
                "app_store_connect_api_key_issuer":
                    os.environ.get("ASC_ISSUER_ID", ""),
                "subscription_private_key":
                    os.environ.get("ASC_SUBSCRIPTION_KEY_P8", ""),
                "subscription_key_id":
                    os.environ.get("ASC_SUBSCRIPTION_KEY_ID", ""),
                "subscription_key_issuer":
                    os.environ.get("ASC_SUBSCRIPTION_ISSUER_ID", ""),
                "app_store_connect_vendor_number": "91129713",
            }}
            body["app_store"] = {k: v for k, v in body["app_store"].items()
                                 if v}
            st, data = http("POST", f"/projects/{pid}/apps/{app['id']}", body)
            print("RC_CREDENTIALS_IOS", st,
                  json.dumps(data)[:300] if st >= 400 else "ok")
        if app.get("type") == "play_store":
            sa = (os.environ.get("PLAY_SERVICE_ACCOUNT_JSON", "") or
                  os.environ.get("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON", ""))
            if sa:
                st, data = http(
                    "POST", f"/projects/{pid}/apps/{app['id']}",
                    {"play_store": {
                        "play_service_account_credentials_json": sa}})
                print("RC_CREDENTIALS_PLAY", st,
                      json.dumps(data)[:300] if st >= 400 else "ok")
    apps(pid)
    print("RESULT done")


def sdk_keys():
    """Fetch projc35d44ab public SDK keys masked into $GITHUB_ENV/$CM_ENV
    and prove the Android key sees default+welcome with 6 packages each.
    Key values are never printed (prefix + length only). Fail-hard: a
    build without the right project keys must not ship silently."""
    st, data = http("GET", f"/projects/{PROJECT_ID}/apps?limit=100")
    if st >= 400:
        print("APPS_FAIL", st)
        sys.exit(1)
    by_type = {}
    for a in data.get("items", []):
        det = a.get("play_store") or a.get("app_store") or {}
        ident = det.get("package_name") or det.get("bundle_id")
        if a.get("type") in ("play_store", "app_store") and ident == PKG:
            by_type.setdefault(a["type"], []).append(a["id"])
    plan = [("RC_ANDROID_KEY", "play_store", "goog_"),
            ("RC_IOS_KEY", "app_store", "appl_")]
    env_paths = [p for p in (os.environ.get("GITHUB_ENV", ""),
                             os.environ.get("CM_ENV", "")) if p]
    android_key = None
    for env_name, app_type, prefix in plan:
        ids = by_type.get(app_type, [])
        if len(ids) != 1:
            print("APP_AMBIGUOUS", app_type, len(ids))
            sys.exit(1)
        st, data = http("GET", f"/projects/{PROJECT_ID}/apps/{ids[0]}"
                               "/public_api_keys")
        found = []

        def walk(o):
            if isinstance(o, str):
                if o.startswith(prefix):
                    found.append(o)
            elif isinstance(o, dict):
                for v in o.values():
                    walk(v)
            elif isinstance(o, list):
                for v in o:
                    walk(v)

        walk(data)
        found = sorted(set(found))
        if st >= 400 or len(found) != 1:
            print("SDK_KEY_FAIL", env_name, st, "count", len(found))
            sys.exit(1)
        value = found[0]
        print(f"::add-mask::{value}")
        for env_path in env_paths:
            with open(env_path, "a", encoding="utf-8") as f:
                f.write(f"{env_name}={value}\n")
        print("SDK_KEY_SET", env_name, "app", ids[0],
              "prefix", prefix, "len", len(value))
        if env_name == "RC_ANDROID_KEY":
            android_key = value
    # Prove this exact key sees the right offerings (names only).
    request = urllib.request.Request(
        "https://api.revenuecat.com/v1/subscribers/ci-verify/offerings",
        headers={"Authorization": f"Bearer {android_key}",
                 "X-Platform": "android"})
    try:
        with urllib.request.urlopen(request, timeout=60) as resp:
            off = json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        print("OFFERINGS_FAIL", e.code)
        sys.exit(1)
    print("CURRENT_OFFERING", off.get("current_offering_id"))
    ok = off.get("current_offering_id") == "default"
    seen = {}
    for o in off.get("offerings", []):
        pkgs = [(p.get("identifier"),
                 p.get("platform_product_identifier"))
                for p in o.get("packages", [])]
        seen[o.get("identifier")] = pkgs
        print("OFFERING", o.get("identifier"), "packages", len(pkgs), pkgs)
    for name in ("default", "welcome"):
        if len(seen.get(name, [])) != 6:
            ok = False
    print("RESULT", "done" if ok else "offerings_mismatch")
    sys.exit(0 if ok else 1)


def main():
    if not KEY:
        print("RESULT missing_secret REVENUECAT_DEV_KEY")
        sys.exit(1)
    mode = sys.argv[1] if len(sys.argv) > 1 else "state"
    print("MODE", mode)
    if mode == "sdk-keys":
        sdk_keys()
    {"state": state, "verify": state, "align": align,
     "credentials": credentials}[mode]()


if __name__ == "__main__":
    main()
