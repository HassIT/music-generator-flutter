#!/usr/bin/env bash
# =============================================================================
# Music Generator – Flutter-Web-App für LG webOS bauen und ausliefern
# =============================================================================
# Baut die App als Flutter-Web-App, verpackt sie mit der webOS CLI als .ipk,
# installiert sie auf dem TV und startet sie.
#
# Beispiele:
#   ./scripts/webos-deploy.sh                       # bauen + auf tvneu installieren/starten
#   ./scripts/webos-deploy.sh --build-only          # nur bauen + .ipk erzeugen
#   ./scripts/webos-deploy.sh --device tvneu        # anderes ares-Gerät verwenden
#   ./scripts/webos-deploy.sh --host 10.10.10.50    # TV per IP ansprechen
#   ./scripts/webos-deploy.sh --api-url http://10.10.10.20:8766 --token geheim
#   ./scripts/webos-deploy.sh --fake                # Demo-Modus ohne Backend
#
# Umgebungsvariablen:
#   API_BASE_URL, API_TOKEN, USE_FAKE_REPOSITORY
#   WEBOS_DEVICE (Standard: tvneu), WEBOS_HOST, WEBOS_PORT (9922),
#   WEBOS_USER (prisoner), WEBOS_KEY (tvkey)
# =============================================================================

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info() { printf '%b[WEBOS]%b %s\n' "$YELLOW" "$NC" "$*"; }
ok()   { printf '%b[OK]%b %s\n' "$GREEN" "$NC" "$*"; }
die()  { printf '%b[FEHLER]%b %s\n' "$RED" "$NC" "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Musik Generator – webOS Build & Deployment

Verwendung: ./scripts/webos-deploy.sh [Optionen]

Optionen:
  --device <name>     ares-Gerät (Standard: WEBOS_DEVICE oder "tvneu")
  --host <ip>         TV per IP ansprechen; legt bei Bedarf ein ares-Gerät an
  --api-url <url>     Backend-URL für --dart-define=API_BASE_URL
                      (Standard: http://10.10.10.20:8766; "" = nur Laufzeit-Eingabe)
  --token <token>     optionaler API-Token für --dart-define=API_TOKEN
  --fake              Demo-Modus (USE_FAKE_REPOSITORY=true)
  --build-only        nur bauen und .ipk in dist/ erzeugen, nicht installieren
  --no-launch         installieren, aber nicht starten
  --no-pub            kein "flutter pub get" vor dem Build
  -h, --help          diese Hilfe

Standardziel ist das eingerichtete ares-Gerät "tvneu" (LG TV im Wohnzimmer).
Ein anderes Gerät/IP: --device <name> oder --host <ip>.
EOF
}

DEVICE="${WEBOS_DEVICE:-tvneu}"
HOST="${WEBOS_HOST:-}"
TV_PORT="${WEBOS_PORT:-9922}"
TV_USER="${WEBOS_USER:-prisoner}"
TV_KEY="${WEBOS_KEY:-tvkey}"
API_BASE_URL="${API_BASE_URL-http://10.10.10.20:8766}"
API_TOKEN="${API_TOKEN:-}"
FAKE="${USE_FAKE_REPOSITORY:-false}"
DO_DEPLOY=1
DO_LAUNCH=1
DO_PUB=1
HOST_SET=0
DEVICE_SET=0

while [ $# -gt 0 ]; do
  case "$1" in
    --device)
      [ $# -ge 2 ] || die "--device benötigt einen Namen."
      DEVICE="$2"; DEVICE_SET=1; shift 2 ;;
    --host)
      [ $# -ge 2 ] || die "--host benötigt eine IP-Adresse."
      HOST="$2"; HOST_SET=1; shift 2 ;;
    --api-url)
      [ $# -ge 2 ] || die "--api-url benötigt eine URL (oder \"\")."
      API_BASE_URL="$2"; shift 2 ;;
    --token)
      [ $# -ge 2 ] || die "--token benötigt einen Wert."
      API_TOKEN="$2"; shift 2 ;;
    --fake)
      FAKE=true; shift ;;
    --build-only)
      DO_DEPLOY=0; shift ;;
    --no-launch)
      DO_LAUNCH=0; shift ;;
    --no-pub)
      DO_PUB=0; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      die "Unbekannte Option: $1 (siehe --help)" ;;
  esac
done

if [ "$HOST_SET" = 1 ] && [ "$DEVICE_SET" = 1 ]; then
  die "--device und --host nicht kombinieren."
fi

# --- Toolchain finden ---------------------------------------------------------
if ! command -v flutter >/dev/null 2>&1; then
  for candidate in "$HOME/flutter/bin" /opt/flutter/bin /usr/local/flutter/bin; do
    if [ -x "$candidate/flutter" ]; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi
command -v flutter >/dev/null 2>&1 || die "flutter nicht gefunden (erwartet in \$HOME/flutter/bin oder im PATH)."

if ! command -v ares-package >/dev/null 2>&1; then
  for candidate in "$HOME"/.nvm/versions/node/*/bin; do
    if [ -x "$candidate/ares-package" ]; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi
command -v ares-package >/dev/null 2>&1 || die "webOS CLI fehlt: npm install -g @webos-tools/cli"

if [ "$DO_DEPLOY" = 1 ]; then
  command -v ares-install >/dev/null 2>&1 || die "ares-install fehlt (webOS CLI)."
  command -v ares-launch >/dev/null 2>&1 || die "ares-launch fehlt (webOS CLI)."
  command -v ares-setup-device >/dev/null 2>&1 || die "ares-setup-device fehlt (webOS CLI)."
fi

command -v python3 >/dev/null 2>&1 || die "python3 wird für die Paket-Prüfung benötigt."

APP_ID="$(python3 -c 'import json; print(json.load(open("webos/appinfo.json", encoding="utf-8"))["id"])')"
APP_VERSION="$(python3 -c 'import json; print(json.load(open("webos/appinfo.json", encoding="utf-8"))["version"])')"
[ -n "$APP_ID" ] || die "App-ID in webos/appinfo.json fehlt."

# --- Zielgerät auflösen (vor dem langen Build, damit Fehler früh auffallen) ----
ares_device_exists() {
  ares-setup-device -F 2>/dev/null | python3 -c '
import json, sys
try:
    devices = json.load(sys.stdin)
except Exception:
    sys.exit(1)
sys.exit(0 if any(d.get("name") == sys.argv[1] for d in devices) else 1)
' "$1"
}

if [ "$DO_DEPLOY" = 1 ]; then
  if [ -n "$HOST" ]; then
    DEVICE="${WEBOS_HOST_DEVICE:-webos-${HOST//./-}}"
    if ! ares_device_exists "$DEVICE"; then
      info "Richte ares-Gerät '$DEVICE' für $HOST:$TV_PORT ein ..."
      ares-setup-device -a "$DEVICE" \
        -i "host=$HOST" \
        -i "port=$TV_PORT" \
        -i "username=$TV_USER" \
        -i "privatekey=$TV_KEY" \
        -i "description=Music Generator TV ($HOST)" >/dev/null 2>&1 \
        || die "ares-Gerät '$DEVICE' konnte nicht angelegt werden."
    fi
  else
    ares_device_exists "$DEVICE" \
      || die "ares-Gerät '$DEVICE' ist nicht eingerichtet (ares-setup-device -l). Alternativ --host <ip> verwenden."
  fi

  info "Prüfe Verbindung zu $DEVICE ..."
  PROBE_OUTPUT="$(timeout 25 ares-install -d "$DEVICE" -l </dev/null 2>&1)" || {
    printf '%s\n' "$PROBE_OUTPUT" >&2
    die "TV '$DEVICE' ist nicht erreichbar. Läuft der Entwicklermodus und stimmen IP/Port/Schlüssel? Konfigurierte Geräte: ares-setup-device -l"
  }
  ok "TV '$DEVICE' ist erreichbar."
fi

# --- Bauen --------------------------------------------------------------------
if [ "$API_BASE_URL" = "" ]; then
  info "API_BASE_URL ist leer – Serveradresse wird nur zur Laufzeit in der App eingegeben."
else
  info "API_BASE_URL: $API_BASE_URL"
fi
info "Ziel-Paket: $APP_ID ($APP_VERSION)"

if [ "$DO_PUB" = 1 ]; then
  info "Hole Abhängigkeiten ..."
  flutter pub get
fi

BUILD_ARGS=(build web --release --no-web-resources-cdn)
if [ -n "$API_BASE_URL" ]; then
  BUILD_ARGS+=(--dart-define="API_BASE_URL=$API_BASE_URL")
fi
if [ -n "$API_TOKEN" ]; then
  BUILD_ARGS+=(--dart-define="API_TOKEN=$API_TOKEN")
fi
if [ "$FAKE" = "true" ]; then
  BUILD_ARGS+=(--dart-define="USE_FAKE_REPOSITORY=true")
fi
for var in POLL_INITIAL_DELAY_MS POLL_MAX_DELAY_MS POLL_TIMEOUT_MINUTES POLL_MAX_ATTEMPTS; do
  if [ -n "${!var:-}" ]; then
    BUILD_ARGS+=(--dart-define="$var=${!var}")
  fi
done

info "Baue Flutter-Web-App (CanvasKit lokal, ohne CDN) ..."
flutter "${BUILD_ARGS[@]}"

# --- webOS-Paketverzeichnis vorbereiten --------------------------------------
STAGE_DIR="build/webos/app"
DIST_DIR="dist"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"
cp -a build/web/. "$STAGE_DIR/"

# webOS lädt die App von file:// -> relative Basis-URL statt "/".
sed -i 's|<base href="/">|<base href="./">|' "$STAGE_DIR/index.html"
grep -q '<base href="./">' "$STAGE_DIR/index.html" \
  || die "Relative <base href> konnte nicht gesetzt werden."

# Kein Service Worker unter file://: die Registrierung bringt den WAM-Renderer
# auf webOS zum Absturz. Der Loader wird mit leerer Konfiguration aufgerufen.
python3 - "$STAGE_DIR/flutter_bootstrap.js" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
marker = "_flutter.loader.load("
index = source.rfind(marker)
if index == -1:
    sys.exit("flutter_bootstrap.js: _flutter.loader.load(...) nicht gefunden")
path.write_text(source[:index] + "_flutter.loader.load({});\n", encoding="utf-8")
PY
if grep -Eq '_flutter\.loader\.load\(\{[^}]*serviceWorkerSettings' "$STAGE_DIR/flutter_bootstrap.js"; then
  die "Service-Worker-Konfiguration konnte nicht entfernt werden."
fi
rm -f "$STAGE_DIR/flutter_service_worker.js"

for file in appinfo.json icon.png largeIcon.png; do
  [ -f "webos/$file" ] || die "webos/$file fehlt."
  cp "webos/$file" "$STAGE_DIR/$file"
done

# --- IPK erzeugen -------------------------------------------------------------
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"
info "Erzeuge .ipk ..."
ares-package "$STAGE_DIR" -o "$DIST_DIR"

IPK="$(find "$DIST_DIR" -maxdepth 1 -name "${APP_ID}_${APP_VERSION}_all.ipk" -print -quit)"
[ -n "$IPK" ] || IPK="$(find "$DIST_DIR" -maxdepth 1 -name '*.ipk' -print -quit)"
[ -n "$IPK" ] || die "Kein .ipk in $DIST_DIR erzeugt."
ok "Paket erzeugt: $IPK ($(du -h "$IPK" | cut -f1))"

if [ "$DO_DEPLOY" = 0 ]; then
  echo
  echo "Nur Build angefordert. Installation manuell:"
  echo "  ares-install -d $DEVICE $IPK"
  echo "  ares-launch  -d $DEVICE $APP_ID"
  exit 0
fi

# --- Installieren und starten ------------------------------------------------
info "Installiere $IPK auf $DEVICE ..."
timeout 300 ares-install -d "$DEVICE" "$IPK" </dev/null
ok "Installation abgeschlossen."

if [ "$DO_LAUNCH" = 1 ]; then
  info "Starte $APP_ID auf $DEVICE ..."
  timeout 60 ares-launch -d "$DEVICE" "$APP_ID" </dev/null
  ok "App gestartet."
fi

echo
ok "Fertig: $APP_ID $APP_VERSION auf $DEVICE"
echo "  Paket:  $IPK"
echo "  Backend: ${API_BASE_URL:-<Laufzeit-Eingabe in der App>}"
