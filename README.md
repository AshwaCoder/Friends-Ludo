# Friends Ludo

A warm, tactile tabletop **Ludo** game built with Flutter & Dart — featuring **Offline Play**, **LAN/Hotspot P2P (no internet)**, **Online Multiplayer**, and **Live Voice & Text Chat** during play.

## Features

- **Offline Play**
  - Pass & Play for 2, 3, or 4 players on one device (classic diagonal seating for 2P)
  - Smart AI Bots with 3 difficulties (**Easy**, **Smart**, **Master**)
  - Custom House Rules: Safe Star Squares, Triple-6 Forfeit, Capture Bonus Roll, Finish Bonus Roll, Blockades (2-token walls), Quick Start
  - Auto-save & resume unfinished matches + persistent career stats
- **P2P Nearby (No Internet Required)**
  - Host a room directly over your phone hotspot or local Wi-Fi
  - QR code & invite link (`ludo://ip:port?room=CODE`) for instant joining
  - Fill empty seats with AI bots
  - Real-time synced dice, moves, text chat, and live voice directly peer-to-host-to-peer
- **Online Multiplayer**
  - Create & join private rooms using 6-character room codes
  - Includes a self-hostable Node.js WebSocket relay server (`server/`) with authoritative dice & turn validation, chat, and voice relay
  - Configurable relay server URL right inside the **Play Online** screen
- **Talk During Play (Voice + Text + Reactions)**
  - Native Android live voice (`AudioRecord` / `AudioTrack` with hardware echo cancellation & noise suppression)
  - Pure-Dart **IMA-ADPCM 4:1 audio compression** for smooth low-bandwidth voice over LAN & mobile data
  - **Push-to-Talk (PTT)** hold button or **Open Mic** mode with noise gating, Mute, Deafen & Speakerphone controls
  - Live speaking rings on player corners, text chat drawer with quick reaction chips, and floating speech bubbles on the board!
- **Crafted Board & Audio**
  - Custom-painted 15×15 ivory & brass Ludo board with glossy 3D tokens, smart stacking, pulsing legal move halos, and victory confetti
  - 10 custom synthesized tactile WAV sound effects (`assets/sounds/`)

## Project Structure

```text
lib/
  audio/          # IMA-ADPCM codec, SoundService, native Android VoiceService bridge
  game/           # LudoEngine rules engine & LudoAi bot heuristics
  models/         # Core types, 15x15 coordinates, chat, stats, network protocol
  screens/        # Home, Offline Setup, P2P Lobby, Online Lobby, Game, Stats/Rules
  services/       # LAN host server, WebSocket client, SessionController, storage
  theme/          # Warm walnut & brass tabletop Material 3 theme
  widgets/        # Custom LudoBoard, DiceWidget, PlayerPanel, VoiceBar, ChatDrawer
android_config/   # Zero-dependency Kotlin VoiceChatPlugin & manifest patch script
server/           # Node.js WebSocket relay & authoritative online game server
test/             # Unit & integration tests (engine, AI, ADPCM codec, LAN P2P)
```

## Download & Build

### Download APK
Every push to `main` automatically runs tests, builds the release APK via GitHub Actions (`.github/workflows/build_apk.yml`), and publishes it to the **`latest` GitHub Release** (`FriendsLudo.apk`).

### Local Development

```bash
flutter create . --project-name friends_ludo --org com.friendsludo.app --platforms=android
python3 android_config/patch_android.py
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

### Online Relay Server

See [`server/README.md`](server/README.md) to run the WebSocket relay locally or deploy it for free on Render / Railway / Docker.
