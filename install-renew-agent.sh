#!/bin/zsh
# Asentaa (tai poistaa) macOS:n ajastuksen, joka ajaa renew-ios.sh:n 4 tunnin välein.
#   ./install-renew-agent.sh            → asenna / päivitä
#   ./install-renew-agent.sh --remove   → poista
set -e
cd "$(dirname "$0")"
LABEL=fi.retromuistio.renew
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/Memoran-renew.log"

launchctl bootout "gui/$UID/$LABEL" 2>/dev/null || true
if [[ "$1" == "--remove" ]]; then
  rm -f "$PLIST"
  echo "Ajastus poistettu."
  exit 0
fi

mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/zsh</string>
        <string>$PWD/renew-ios.sh</string>
    </array>
    <key>StartInterval</key><integer>14400</integer>
    <key>RunAtLoad</key><true/>
    <key>StandardOutPath</key><string>$LOG</string>
    <key>StandardErrorPath</key><string>$LOG</string>
    <key>ProcessType</key><string>Background</string>
</dict>
</plist>
PLIST
plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "gui/$UID" "$PLIST"
echo "Ajastus asennettu: tarkistus 4 tunnin välein, loki $LOG"
