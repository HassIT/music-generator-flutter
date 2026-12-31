Tech Advisar
<img width="1024" height="1024" alt="TechAdvisar" src="https://github.com/user-attachments/assets/11eb8970-4804-4174-8e24-2447b67e9673" />


# Music Generator (Flutter)

Flutter port of the Music Generator remote app (iOS-first, Android-compatible).
The app talks to the local Music Generator backend (see `../music-generator`).

## Run

```sh
flutter pub get
flutter run \
  --dart-define=API_BASE_URL=http://mein-mac.local:8766 \
  --dart-define=API_TOKEN=...
```

Demo mode without a backend:

```sh
flutter run --dart-define=USE_FAKE_REPOSITORY=true
```

Server address and token can also be entered at runtime under **Verbindung**
(gear icon) and are stored in platform secure storage.

## Optional defines

- `POLL_INITIAL_DELAY_MS` (default `2000`)
- `POLL_MAX_DELAY_MS` (default `15000`)
- `POLL_TIMEOUT_MINUTES` (default `30`)
- `POLL_MAX_ATTEMPTS` (default `0` = unlimited, bounded by timeout)

## LG webOS TV (Flutter Web)

Build, package (`.ipk`), install and launch on the TV with one script:

```sh
./scripts/webos-deploy.sh                 # configured ares device "tvneu"
./scripts/webos-deploy.sh --build-only    # only create dist/<app-id>_<version>_all.ipk
./scripts/webos-deploy.sh --host <ip>     # target a TV by IP (port 9922)
./scripts/webos-deploy.sh --api-url http://10.10.10.20:8766 --token ...
./scripts/webos-deploy.sh --fake          # demo mode without backend
```

The target device can also be set via `WEBOS_DEVICE` (default `tvneu`). The
default backend URL baked into the build is `http://10.10.10.20:8766`; it can
still be changed at runtime under **Verbindung**. The script bundles CanvasKit
locally, sets `<base href="./">` and removes the service worker, which would
otherwise crash the webOS WebAppMgr renderer. Package metadata lives in
`webos/appinfo.json`; the agent skill is in
`.opencode/skills/music-generator-webos/SKILL.md`.

## Verify

```sh
flutter analyze
flutter test
```
<img width="720" height="540" alt="grafik" src="https://github.com/user-attachments/assets/d893d6dd-36c8-4a8e-bd34-68d2b2fb8303" />

Architecture notes and the backend contract are documented in
[`flutter_spec_f_r_cody_memory_heap.md`](flutter_spec_f_r_cody_memory_heap.md).




https://github.com/user-attachments/assets/d37ff24b-5d26-457c-9a4d-b8f6439e85f6





