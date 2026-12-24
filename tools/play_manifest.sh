#!/usr/bin/env bash
# Google Play build: app ke andar APK update (REQUEST_INSTALL_PACKAGES) aur contacts (READ_CONTACTS) ki ijazat hatao.
# tools:node="remove" taake kisi plugin ka manifest bhi wapas na laaye.
set -euo pipefail
M=android/app/src/main/AndroidManifest.xml
sed -i '/android.permission.REQUEST_INSTALL_PACKAGES/d; /android.permission.READ_CONTACTS/d' "$M"
if ! grep -q 'xmlns:tools=' "$M"; then
  sed -i '0,/<manifest /s//<manifest xmlns:tools="http:\/\/schemas.android.com\/tools" /' "$M"
fi
sed -i '0,/<manifest[^>]*>/s//&\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" tools:node="remove" \/>\n    <uses-permission android:name="android.permission.READ_CONTACTS" tools:node="remove" \/>/' "$M"
grep -q 'xmlns:tools=' "$M" || { echo "::error::xmlns:tools missing"; exit 1; }
grep -n "uses-permission" "$M"
