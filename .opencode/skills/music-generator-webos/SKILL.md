---
name: music-generator-webos
description: Build, package, deploy, install, launch or update the Music Generator Flutter app on the LG webOS TV. Use when asked to build or deliver the Music Generator app to the TV, create a webOS .ipk, or test the app on webOS.
---

# Music Generator auf LG webOS ausliefern

Baut die Flutter-Web-App, verpackt sie als webOS-`.ipk` und installiert/startet
sie auf dem Fernseher – alles über ein Skript.

## Ziel & Pfade

- **Projekt:** `/home/stefan/Dokumente/workspace/cody-memory-heap/workspace/musik-producer/music-generator-flutter`
- **Skript:** `scripts/webos-deploy.sh` (im Projektroot aufrufen)
- **App-ID:** `com.alphatester.music-generator`
- **Paket:** `dist/com.alphatester.music-generator_1.0.0_all.ipk`
- **WebOS-Metadaten:** `webos/appinfo.json`, `webos/icon.png`, `webos/largeIcon.png`
- **Standard-TV:** ares-Gerät `tvneu` (`10.10.10.166:9922`, webOS TV, Schlüssel
  `~/.webos/tv/tvkey`). Weitere Geräte: `ares-setup-device -l`.
- **Backend-Default im Build:** `http://10.10.10.20:8766` (LAN-IP dieses
  Rechners); in der App unter **Verbindung** zur Laufzeit änderbar.

> **IP-Hinweis:** `10.10.10.50` ist aktuell der GitLab-Server, **kein** webOS-TV.
> Der eingerichtete LG-TV ist `tvneu` unter `10.10.10.166`. Deshalb ist `tvneu`
> das Standardziel. Wenn der Nutzer ausdrücklich einen anderen TV verlangt,
> `--host <ip>` verwenden. Bei nicht erreichbarem Host nicht stillschweigend
> auf ein anderes Gerät ausweichen, sondern den Fehler melden.

## Ablauf

1. Ins Projektverzeichnis wechseln und das Skript aufrufen:

   ```sh
   ./scripts/webos-deploy.sh
   ```

   Das Skript findet Flutter (`~/flutter/bin`) und die webOS CLI (`nvm`) selbst,
   prüft die TV-Verbindung vorab, baut, verpackt, installiert und startet die App.

2. Ausgabe prüfen: `.ipk` wurde in `dist/` erzeugt, `ares-install` meldet
   `Success`, `ares-launch` meldet `Launched application ...`.

3. Optional den Start verifizieren:

   ```sh
   ares-launch -d tvneu -r          # listet laufende Apps, muss die App-ID enthalten
   ```

## Optionen

| Aufruf | Wirkung |
| --- | --- |
| `./scripts/webos-deploy.sh` | Bauen, auf `tvneu` installieren und starten |
| `./scripts/webos-deploy.sh --build-only` | Nur bauen und `.ipk` in `dist/` erzeugen |
| `./scripts/webos-deploy.sh --no-launch` | Installieren, aber nicht starten |
| `./scripts/webos-deploy.sh --device <name>` | Anderes eingerichtetes ares-Gerät |
| `./scripts/webos-deploy.sh --host <ip>` | TV per IP (Port 9922); legt ares-Gerät `webos-<ip>` bei Bedarf an |
| `./scripts/webos-deploy.sh --api-url <url>` | Backend-URL beim Build setzen (`""` = nur Laufzeit-Eingabe) |
| `./scripts/webos-deploy.sh --token <token>` | Optionalen API-Token einbacken |
| `./scripts/webos-deploy.sh --fake` | Demo-Modus ohne Backend |
| `./scripts/webos-deploy.sh --no-pub` | `flutter pub get` überspringen |

Umgebungsvariablen werden ebenfalls unterstützt: `API_BASE_URL`, `API_TOKEN`,
`USE_FAKE_REPOSITORY`, `WEBOS_DEVICE`, `WEBOS_HOST`, `WEBOS_PORT`, `WEBOS_USER`,
`WEBOS_KEY`.

## Typische Anfragen

- „Baue und liefere die Music-Generator-App auf dem TV aus“ → Standardaufruf.
- „Nur das Paket bauen“ → `--build-only`.
- „Backend läuft auf `http://192.168.1.50:8766`“ → `--api-url http://192.168.1.50:8766`.
- „Demo-Modus auf dem TV“ → `--fake`.
- „TV hat die IP `10.10.10.50`“ → `--host 10.10.10.50`; schlägt die Vorabprüfung
  fehl, Ist-Zustand melden (siehe IP-Hinweis).

## WebOS-Fallstricke (nicht entfernen)

- **CanvasKit lokal:** Build mit `--no-web-resources-cdn`, damit der TV kein CDN braucht.
- **Relative Basis:** Im fertigen `index.html` muss `<base href="./">` stehen
  (webOS lädt über `file://`).
- **Kein Service Worker:** `flutter_bootstrap.js` wird auf
  `_flutter.loader.load({})` gekürzt und `flutter_service_worker.js` gelöscht.
  Sonst startet die App auf webOS und beendet sich sofort wieder (WAM-Crash).
- **Metadaten:** `webos/appinfo.json` (inkl. `"requiredACG": []`), Icons müssen
  mit ins Paket; App-ID/Version kommen aus `appinfo.json`.
- Kein `flutter run` und kein natives webOS-Flutter – die App läuft als
  Flutter-Web-App im TV-Browser.

## Fehlerbehebung

- **TV nicht erreichbar:** Entwicklermodus auf dem TV aktiv? IP/Port mit
  `ares-setup-device -F` prüfen; TCP-Port 9922 muss offen sein.
- **`ares-install` schlägt fehl:** Schlüssel/Passphrase prüfen, ggf.
  `ares-novacom --device <name> --getkey`.
- **Schwarzer Bildschirm nach Start:** Prüfen, ob `index.html` `./` als Basis
  nutzt, `flutter_service_worker.js` fehlt und im Bootstrap kein
  `serviceWorkerSettings` im `load(...)`-Aufruf steht.
- **App stürzt ab / startet neu:** `ares-launch -d <name> -r` und
  `ares-install -d <name> -l` zur Kontrolle nutzen.
