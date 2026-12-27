#!/bin/zsh
# Uusii Memoranin iPhone/iPad-asennukset ennen kuin ilmaisen kehittäjätilin 7 päivän profiili vanhenee.
# Ajetaan launchd:llä muutaman tunnin välein (ks. install-renew-agent.sh); tekee jotain vain kun
# jonkin laitteen asennus vanhenee alle RENEW_HOURS tunnissa. Laitteet: Local.devices (yksi UDID/rivi).
#   ./renew-ios.sh           → tarkista ja uusi tarvittaessa
#   ./renew-ios.sh --force   → uusi heti kaikki laitteet
#   ./renew-ios.sh --status  → näytä tilanne
#   ./renew-ios.sh --reinstall → asenna kaikkiin uudelleen nykyisellä profiililla (testaukseen)
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

RENEW_HOURS=48
STATE=.renew-state                       # "<UDID> <asennetun profiilin vanhenemis-epoch>"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
APP=build/ios/Build/Products/Release-iphoneos/Memoran.app
MODE=${1:-check}

log() { print -r -- "$(date '+%Y-%m-%d %H:%M:%S')  $*"; }
notify() { osascript -e "display notification \"$1\" with title \"Memoran\"" >/dev/null 2>&1 }

[[ -f Local.devices ]] || { log "Local.devices puuttuu – kopioi Local.devices.example ja lisää laitteiden UDID:t."; exit 1; }
[[ -f Local.xcconfig ]] || { log "Local.xcconfig puuttuu."; exit 1; }
TEAM=$(awk -F'= *' '/^DEVELOPMENT_TEAM/ {print $2}' Local.xcconfig | tr -d ' ;')
DEVICES=(${(f)"$(grep -vE '^\s*(#|$)' Local.devices | awk '{print $1}')"})
NOW=$(date +%s)
LIMIT=$((NOW + RENEW_HOURS * 3600))

# Profiilin vanhenemisaika epochina (tyhjä jos ei luettavissa)
profile_expiry() {
  local d
  d=$(security cms -D -i "$1" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null) || return
  date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$d" +%s 2>/dev/null
}
profile_appid() { security cms -D -i "$1" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null }
installed_expiry() { awk -v u="$1" '$1 == u {print $2}' "$STATE" 2>/dev/null }
fmt() { [[ -n "$1" ]] && date -r "$1" '+%-d.%-m. klo %H.%M' || echo "–" }

if [[ "$MODE" == "--status" ]]; then
  for u in $DEVICES; do log "$u: asennus voimassa $(fmt "$(installed_expiry $u)") asti"; done
  exit 0
fi

# Mitkä laitteet tarvitsevat uusinnan?
TODO=()
for u in $DEVICES; do
  e=$(installed_expiry $u)
  if [[ "$MODE" == "--force" || "$MODE" == "--reinstall" || -z "$e" || "$e" -lt "$LIMIT" ]]; then TODO+=$u; fi
done
[[ ${#TODO} -eq 0 ]] && exit 0     # kaikki kunnossa – ei lokia joka ajosta

log "Uusitaan: ${TODO[*]}"

# Xcode käyttää vanhaa profiilia niin kauan kuin se on voimassa. Poistetaan Memoranin profiilit,
# jotka vanhenevat pian, jotta xcodebuild luo uudet 7 päivän profiilit.
for f in "$PROFILES"/*.mobileprovision(N); do
  [[ "$MODE" == "--reinstall" ]] && break
  id=$(profile_appid "$f")
  [[ "$id" == "$TEAM.fi.retromuistio.app" || "$id" == "$TEAM.fi.retromuistio.app.widget" ]] || continue
  e=$(profile_expiry "$f")
  if [[ "$MODE" == "--force" || -z "$e" || "$e" -lt "$LIMIT" ]]; then
    log "Poistetaan vanheneva profiili $(basename "$f") ($id, voimassa $(fmt "$e"))"
    rm -f "$f"
  fi
done

OK=() FAIL=()
for u in $TODO; do
  log "Asennetaan laitteeseen $u…"
  if NO_LAUNCH=1 ./build-ios.sh "$u" 2>&1 | sed 's/^/    /'; [[ ${pipestatus[1]} -eq 0 ]]; then
    e=$(profile_expiry "$APP/embedded.mobileprovision")
    touch "$STATE"
    { grep -v "^$u " "$STATE"; print "$u $e"; } > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
    log "OK: $u, voimassa $(fmt "$e") asti"
    OK+=$u
  else
    log "EPÄONNISTUI: $u (laite ei tavoitettavissa? yritetään uudelleen seuraavalla ajolla)"
    FAIL+=$u
  fi
done

if [[ ${#FAIL} -eq 0 ]]; then
  notify "Asennus uusittu (${#OK} laitetta), voimassa $(fmt "$(installed_expiry ${OK[1]})") asti."
else
  notify "Uusinta epäonnistui ${#FAIL} laitteella – yritetään uudelleen. Loki: ~/Library/Logs/Memoran-renew.log"
fi
[[ ${#FAIL} -eq 0 ]]
