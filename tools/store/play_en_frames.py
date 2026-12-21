#!/usr/bin/env python3
"""Upload approved English Play phone frames (commit 6cb5051) for
travel.packinglist only: replace en-US phoneScreenshots with the 8 frames,
validate, commit (sends for review), read back count + sha256.
Secrets are never printed."""
import base64
import hashlib
import json
import os
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

PKG = "com.roidnet.travel.packinglist"
LANG = "en-US"
KIND = "phoneScreenshots"
ART_COMMIT = "6cb5051748a872635cc2159bce900ce40980d696"
ART_BASE = ("https://raw.githubusercontent.com/RoidNet-Ai/"
            f"travel.packinglist/{ART_COMMIT}/docs/preview")
BASE = "https://androidpublisher.googleapis.com/androidpublisher/v3"
UPLOAD = "https://androidpublisher.googleapis.com/upload/androidpublisher/v3"
TOKEN = ""


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def access_token():
    raw = ""
    for name in ("PLAY_SERVICE_ACCOUNT_JSON",
                 "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"):
        if os.environ.get(name, "").strip():
            raw = os.environ[name].strip()
            break
    if not raw:
        print("RESULT missing_secret")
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
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import padding
    key = serialization.load_pem_private_key(
        sa["private_key"].encode(), password=None)
    sig = key.sign(signing, padding.PKCS1v15(), hashes.SHA256())
    assertion = f"{header}.{claim}.{b64url(sig)}"
    body = urllib.parse.urlencode({
        "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
        "assertion": assertion,
    }).encode()
    req = urllib.request.Request(
        "https://oauth2.googleapis.com/token", data=body, method="POST")
    with urllib.request.urlopen(req, timeout=60) as resp:
        return json.loads(resp.read())["access_token"]


def http(method, url, body=None, raw=None, ctype="application/json"):
    data = raw if raw is not None else (
        json.dumps(body).encode() if body is not None else None)
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": f"Bearer {TOKEN}", "Content-Type": ctype})
    try:
        with urllib.request.urlopen(req, timeout=180) as resp:
            payload = resp.read().decode()
            return resp.status, json.loads(payload or "{}")
    except urllib.error.HTTPError as e:
        payload = e.read().decode(errors="replace")
        try:
            return e.code, json.loads(payload or "{}")
        except json.JSONDecodeError:
            return e.code, {"raw": payload[:400]}


def fetch_frames():
    frames = []
    for i in range(1, 9):
        name = f"en-{i:02d}.png"
        with urllib.request.urlopen(f"{ART_BASE}/{name}",
                                    timeout=120) as resp:
            raw = resp.read()
        if raw[:8] != b"\x89PNG\r\n\x1a\n":
            print("NOT_PNG", name)
            sys.exit(1)
        w, h = struct.unpack(">II", raw[16:24])
        sha = hashlib.sha256(raw).hexdigest()
        print("FRAME", name, w, h, len(raw), sha)
        frames.append((name, raw, sha))
    if len({f[2] for f in frames}) != 8:
        print("RESULT duplicate_frames")
        sys.exit(1)
    return frames


def new_edit():
    st, data = http("POST", f"{BASE}/applications/{PKG}/edits", {})
    if st >= 400:
        print("EDIT_FAILED", st, json.dumps(data)[:300])
        sys.exit(1)
    return data["id"]


def list_images(edit):
    st, data = http(
        "GET",
        f"{BASE}/applications/{PKG}/edits/{edit}/listings/{LANG}/{KIND}")
    imgs = data.get("images", [])
    print("IMAGES", LANG, KIND, st, len(imgs),
          [im.get("sha256", "")[:12] for im in imgs])
    return st, imgs


def main():
    global TOKEN
    assert PKG == "com.roidnet.travel.packinglist"
    frames = fetch_frames()
    TOKEN = access_token()
    print("TOKEN ok")
    edit = new_edit()
    list_images(edit)
    st, _ = http(
        "DELETE",
        f"{BASE}/applications/{PKG}/edits/{edit}/listings/{LANG}/{KIND}")
    print("IMAGES_CLEAR", LANG, KIND, st)
    ok = st < 400
    for name, raw, _sha in frames:
        st, data = http(
            "POST",
            f"{UPLOAD}/applications/{PKG}/edits/{edit}/listings/"
            f"{LANG}/{KIND}?uploadType=media",
            raw=raw, ctype="image/png")
        print("IMAGE", LANG, KIND, name, st,
              json.dumps(data)[:200] if st >= 400 else "ok")
        ok = ok and st < 400
    if not ok:
        http("DELETE", f"{BASE}/applications/{PKG}/edits/{edit}")
        print("RESULT upload_failed_edit_deleted")
        sys.exit(1)
    st, data = http(
        "POST", f"{BASE}/applications/{PKG}/edits/{edit}:validate", {})
    print("VALIDATE", st, json.dumps(data)[:300] if st >= 400 else "ok")
    if st >= 400:
        http("DELETE", f"{BASE}/applications/{PKG}/edits/{edit}")
        print("RESULT validate_failed_edit_deleted")
        sys.exit(1)
    st, data = http(
        "POST", f"{BASE}/applications/{PKG}/edits/{edit}:commit", {})
    print("COMMIT_SEND", st,
          json.dumps(data)[:300] if st >= 400 else "ok")
    if st >= 400:
        print("RESULT commit_failed")
        sys.exit(1)
    # Independent read-back in a fresh edit.
    edit2 = new_edit()
    st, imgs = list_images(edit2)
    http("DELETE", f"{BASE}/applications/{PKG}/edits/{edit2}")
    want = [f[2] for f in frames]
    got = [im.get("sha256", "") for im in imgs]
    print("READBACK count", len(imgs), "sha_match", got == want)
    if len(imgs) != 8 or got != want:
        print("RESULT readback_mismatch")
        sys.exit(1)
    print("RESULT ok")


if __name__ == "__main__":
    main()
