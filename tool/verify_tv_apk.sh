#!/usr/bin/env bash
# Check the final, resource-shrunk TV package. audio_service looks these up
# by name, so a successful compile alone cannot prove playback will start.
set -euo pipefail
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
tools="${ANDROID_BUILD_TOOLS:-$sdk/build-tools/36.0.0}"
for abi in armeabi-v7a arm64-v8a; do
  apk="${1:-build/app/outputs/flutter-apk}/app-$abi-release.apk"
  "$tools/apksigner" verify "$apk"
  "$tools/zipalign" -c 4 "$apk"
  info=$("$tools/aapt" dump badging "$apk")
  grep -q "package: name='com.predidit.kazumi.tv'" <<< "$info"
  grep -q "^leanback-launchable-activity:" <<< "$info"
  grep -q "^native-code: '$abi'$" <<< "$info"
  manifest=$("$tools/aapt" dump xmltree "$apk" AndroidManifest.xml)
  grep -q 'com.ryanheise.audioservice.AudioService' <<< "$manifest"
  if grep -Eq 'flutter_foreground_task|FOREGROUND_SERVICE_DATA_SYNC|MANAGE_EXTERNAL_STORAGE|REQUEST_INSTALL_PACKAGES' <<< "$manifest"; then
    echo "Unexpected service or permission in $apk" >&2
    exit 1
  fi
  icons=$("$tools/aapt" dump resources "$apk" | grep ':drawable/')
  for icon in tv_icon tv_banner tv_playback audio_service_pause audio_service_play_arrow audio_service_stop; do
    if ! grep -Fq ":drawable/$icon:" <<< "$icons"; then
      echo "Missing runtime drawable $icon in $apk" >&2
      exit 1
    fi
  done
  echo "Verified $apk"
done
