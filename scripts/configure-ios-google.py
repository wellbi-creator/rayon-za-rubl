#!/usr/bin/env python3
"""Add the Google reversed client ID without removing existing URL schemes."""
import plistlib
from pathlib import Path

plist = Path("ios/App/App/Info.plist")
if not plist.exists():
    raise SystemExit(f"Info.plist not found: {plist}")
with plist.open("rb") as f:
    data = plistlib.load(f)

scheme = "com.googleusercontent.apps.340708814347-j29gquqjsgu1jah4ksmekdgbpm8ahj55"
url_types = data.setdefault("CFBundleURLTypes", [])
for entry in url_types:
    schemes = entry.get("CFBundleURLSchemes", [])
    if scheme in schemes:
        print("Google URL scheme already configured")
        break
else:
    if url_types:
        url_types[0].setdefault("CFBundleURLSchemes", []).append(scheme)
    else:
        url_types.append({
            "CFBundleTypeRole": "Editor",
            "CFBundleURLSchemes": [scheme],
        })
    with plist.open("wb") as f:
        plistlib.dump(data, f, fmt=plistlib.FMT_XML, sort_keys=False)
    print("Google URL scheme added; existing URL schemes preserved")
