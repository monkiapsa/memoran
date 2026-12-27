#!/bin/zsh
# Kääntää Memoranin iPhonelle/iPadille ja asentaa sen kytkettyyn laitteeseen.
#   ./build-ios.sh            → ensimmäinen kaapelilla/Wi-Fillä kytketty laite
#   ./build-ios.sh <UDID>     → tietty laite (xcrun devicectl list devices)
#   NO_LAUNCH=1 ./build-ios.sh <UDID>  → asenna käynnistämättä (automaattinen uusinta)
set -e
cd "$(dirname "$0")"
if [[ ! -f Local.xcconfig ]]; then
  echo "Local.xcconfig puuttuu. Kopioi Local.xcconfig.example → Local.xcconfig ja lisää oma Team ID." >&2
  exit 1
fi
xcodegen generate --quiet
DEVICE=${1:-$(xcrun devicectl list devices 2>/dev/null | grep -E ' connected .*(iPhone|iPad)' | grep -oE '[0-9A-F]{8}-[0-9A-F]{16}|[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' | head -1)}
if [[ -z "$DEVICE" ]]; then
  echo "Ei kytkettyä iPhonea/iPadia. Kytke laite ja avaa sen lukitus." >&2
  exit 1
fi
echo "Laite: $DEVICE"
xcodebuild -project MemoraniOS.xcodeproj -scheme Memoran -configuration Release \
  -destination "id=$DEVICE" -derivedDataPath build/ios -allowProvisioningUpdates -quiet build
APP=build/ios/Build/Products/Release-iphoneos/Memoran.app
xcrun devicectl device install app --device "$DEVICE" "$APP" >/dev/null
if [[ -n "$NO_LAUNCH" ]]; then
  echo "Asennettu."
  exit 0
fi
echo "Asennettu. Käynnistetään…"
if ! OUT=$(xcrun devicectl device process launch --device "$DEVICE" fi.retromuistio.app 2>&1); then
  if [[ "$OUT" == *Locked* ]]; then
    echo "Laite on lukittu – avaa lukitus ja käynnistä Memoran kuvakkeesta."
  else
    echo "Käynnistys estettiin – hyväksy kehittäjä: Asetukset → Yleiset → VPN ja laitehallinta."
  fi
fi
