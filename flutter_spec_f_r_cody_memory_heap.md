# Flutter Port Specification: AI Music Generator (Target Agent: `cody-memory-heap`)

> **Agent-Kontext (`cody-memory-heap`):**  
> Diese Spezifikation dient als **persistentes Arbeitsgedächtnis (Memory Anchor)**.  
> Aktualisiere die Abschnitte **Status-Board**, **Repo-Mapping** und **API-Verträge** nach jedem abgeschlossenen Schritt, statt Annahmen im Chatverlauf zu verlieren.

---

## 1. Projektziel & Systemgrenzen
Portierung von `rabbitfiremediacreation/music-generator-ios` nach **Flutter** (iOS-first, Android-kompatibel).

- **Architektur:** Feature-First Clean Architecture (`data` / `domain` / `presentation`).
- **Harte Regeln:**
  - Keine fest verdrahteten Secrets oder Produktions-API-Keys im Code (`--dart-define` / `.env`).
  - Kein erfundenes Backend-Schema als „Fakt“ – solange iOS-Quellen fehlen, nutze das `MusicRepository`-Interface + `FakeMusicRepository`.
  - Jede Audio-Instanz muss deterministisch entsorgt (`dispose`) werden.

---

## 2. Memory-Heap State (vom Agenten pflegen)

```yaml
agent: cody-memory-heap
source_repo: https://github.com/rabbitfiremediacreation/music-generator-ios
ios_files_inspected: false # iOS-Repo lokal nicht vorhanden; Vertrag aus dem
  # lokalen Music-Generator-Backend (../music-generator) und den Spezifikations-
  # modellen abgeleitet, statt Fakten zu erfinden.
current_phase: PHASE_5_COMPLETE
state_management: flutter_riverpod
audio_engine: just_audio + audio_service
network_client: dio
local_storage: hive_ce (Metadaten-Cache) + flutter_secure_storage (Server/Token)
verification: flutter analyze = 0 Issues; flutter test = 38 Tests grün
```

### Repo-Mapping
| Bereich | iOS-Original (Pfad/Datei) | Flutter-Ziel (Pfad/Datei) | Status |
| :--- | :--- | :--- | :--- |
| Einstieg / App | nicht lokal vorhanden | `lib/main.dart`, `lib/app.dart` | `DONE` |
| Generator UI | nicht lokal vorhanden | `lib/features/generator/presentation/` | `DONE` |
| Library / History UI | nicht lokal vorhanden | `lib/features/library/presentation/` | `DONE` |
| Audio-Player / Queue | nicht lokal vorhanden | `lib/features/player/` | `DONE` |
| API / Generation Client | nicht lokal vorhanden | `lib/features/generator/data/` | `DONE` |
| Auth / Credits / Keys | nicht lokal vorhanden | `lib/core/auth/` (`connection_screen.dart`) | `DONE` |

---

## 3. Verzeichnisstruktur (Soll-Zustand)
```text
lib/
  core/
    config/          # Env, Base-URLs, Feature-Flags
    error/           # Failure-Typen, HTTP/Audio Error-Mapping
    network/         # Dio-Client, Interceptors, Retry/Polling
    storage/         # Secure Storage (Tokens), lokale Metadaten
    theme/           # Farben, Typografie, Design-Tokens
  features/
    generator/
      data/          # DTOs, RemoteDataSource, RepositoryImpl
      domain/        # Entities, UseCases, Repository-Interface
      presentation/  # State, GeneratorScreen, Widgets
    library/
      data/
      domain/
      presentation/  # Track-Liste, Favoriten, Export, Löschen
    player/
      data/
      domain/
      presentation/  # MiniPlayer, FullPlayer, Seekbar, Background-Audio
  shared/
    widgets/
  main.dart
```

---

## 4. Domänenmodell & Status-Maschine
```dart
enum GenerationStatus { queued, processing, ready, failed }

class MusicTrack {
  final String id;
  final String title;
  final String prompt;
  final GenerationStatus status;
  final Uri? audioUrl;
  final String? localFilePath;
  final Duration? duration;
  final DateTime createdAt;

  const MusicTrack({
    required this.id,
    required this.title,
    required this.prompt,
    required this.status,
    this.audioUrl,
    this.localFilePath,
    this.duration,
    required this.createdAt,
  });
}
```

### API-Verträge (verifiziert gegen `../music-generator` Backend)
- `POST /api/generate` -> Request: `prompt`, `style`, `lyrics`, `instrumental`, `title`, `duration`, `bpm`, `keyscale`, `timesignature`, `inference_steps`, `lm_temperature`, `vocal_language`, `variants`, optional `folder_id` -> Response: `{ group_id, ids[] }`.
- `GET /api/songs?q=&favorites=true&folder=` -> Liste von Songs; `folder` = `''` (alle), `'none'` (unsortiert) oder Ordner-ID.
- `GET /api/songs/{id}` -> Song (`id`, `title`, `caption`, `lyrics`, `status`, `message`, `favorite`, `letter`, `url`, `folder_id`, `created_at`, `params`, `result_meta`).
- `PATCH /api/songs/{id}` -> `{ title?, favorite?, folder_id? }`; `folder_id: null` verschiebt nach „Unsortiert“.
- `POST /api/songs/{id}/retry`, `DELETE /api/songs/{id}`.
- `GET /api/songs/{id}/audio?download=true` -> Audiodatei inkl. `Content-Disposition`-Dateiname.
- `GET /api/folders` -> `{ folders: [{id,name,count}], all, none }`; `POST /api/folders` -> `{ id, name }`.
- `GET /api/queue` -> `{ running: [{id,message,caption}], queued }`.
- Header: `X-Lang: de`, optional `Authorization: Bearer <token>`.
- **Status-Mapping:** `queued|pending -> queued`, `running|processing -> processing`, `done|ready|completed -> ready`, `error|failed|cancelled -> failed`.
- **Polling-Regeln:** exponentielles Backoff (`initialDelay`, `backoffFactor`, `maxDelay`), Gesamt-Timeout, optionales `maxAttempts`, Abbruch per Dio `CancelToken`; transiente Fehler (Netzwerk/Timeout/5xx/429/408) werden wiederholt, 4xx/Validierung nicht.

---

## 5. Task-Graph für `cody-memory-heap`

- [x] **T0 (Discovery):** Lokales Backend/Web-UI (`../music-generator`) als Vertragsquelle genutzt; iOS-Repo lokal nicht vorhanden (in Abschnitt 2 dokumentiert).
- [x] **T1 (Skeleton):** `core/` + `features/` (generator, library, player), Entities, `MusicRepository`, `RemoteMusicRepository`, `FakeMusicRepository`, DTOs.
- [x] **T2 (Generator):** `GeneratorScreen`, Formularvalidierung, Dice, Submit-Flow, Polling mit Backoff/Timeout/Cancel/Retry.
- [x] **T3 (Library):** Hive-CE-Metadaten-Cache, `LibraryScreen`, Suche/Favoriten/Ordner, Umbenennen, Löschen, Verschieben, Download/Fortschritt/Entfernen, Teilen, Retry, Queue-Polling.
- [x] **T4 (Player):** `just_audio` + `audio_service`, `MusicAudioHandler`, Mini-/Full-Player, Seekbar, Lautstärke, Queue/Nächster/Vorheriger; Android-Manifest + iOS `UIBackgroundModes: audio`.
- [x] **T5 (Tests):** 38 Tests (`dto_test`, `polling_test`, `domain_test`, `widget_test`) für DTO-Parsing, Validierung, Status-Mapping, Polling-Retries/Timeout/Cancel, Generator-State-Transitions, Cache-Persistenz, Fake-Repository und Generator-Widget.

---

## 6. Guardrails & Verification Checklist
- `flutter analyze` ohne neue Fehler/Warnungen.
- `flutter test` für DTOs, Repository und State-Transitions grün.
- Keine ungeschützten `BuildContext`-Zugriffe nach `await`.
- iOS `Info.plist` enthält `UIBackgroundModes: audio` (falls Background-Wiedergabe aktiv).