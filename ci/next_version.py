#!/usr/bin/env python3
"""Print the version name to build: the pubspec one, or the next patch when the
App Store already has that version (or a newer one) in a state that closes its
TestFlight train. Usage: next_version.py APP_APPLE_ID PUBSPEC_VERSION_NAME"""
import json, re, subprocess, sys

app_id, wanted = sys.argv[1], sys.argv[2]
# Builds can no longer be added to a version once it is in review or approved.
CLOSED = {"WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_APPLE_RELEASE", "PENDING_DEVELOPER_RELEASE",
          "PROCESSING_FOR_APP_STORE", "READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION",
          "REMOVED_FROM_SALE", "DEVELOPER_REMOVED_FROM_SALE", "PREORDER_READY_FOR_SALE"}

def key(v):
    return tuple(int(x) for x in v.split("."))

def walk(o, out):
    if isinstance(o, dict):
        ver = next((o[k] for k in o if k.lower().replace("_", "") == "versionstring"), None)
        st = next((o[k] for k in o if k.lower().replace("_", "") in ("appstorestate", "appstoreversionstate", "state")), None)
        if isinstance(ver, str) and isinstance(st, str):
            out.append((ver, st.split(".")[-1].upper()))
        for v in o.values():
            walk(v, out)
    elif isinstance(o, list):
        for v in o:
            walk(v, out)

chosen = wanted
try:
    raw = subprocess.run(["app-store-connect", "apps", "app-store-versions", app_id, "--platform", "IOS", "--json"],
                         capture_output=True, text=True, check=True).stdout
    found = []
    walk(json.loads(raw[raw.index(next(c for c in raw if c in "[{")):]), found)
    print("App Store versions: %s" % sorted(set(found)), file=sys.stderr)
    closed = [v for v, s in found if s in CLOSED and re.fullmatch(r"\d+\.\d+\.\d+", v)]
    if closed:
        top = max(closed, key=key)
        if key(top) >= key(wanted):
            ma, mi, pa = key(top)
            chosen = "%d.%d.%d" % (ma, mi, pa + 1)
except Exception as e:
    print("Could not read App Store versions, using pubspec version: %s" % e, file=sys.stderr)
print(chosen)
