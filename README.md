<p align="center">
  <img src="assets/raceball_logo.png" alt="RaceBall Logo" width="160" />
</p>

# RaceBall

> **Controller-friendly arcade car-football arena built for PC & Android** — created by **Sidharth Prem**.

RaceBall combines snappy Rocket-League-inspired arcade vehicle physics, curved stadium walls, cheering team audiences, live car customization & performance upgrades, region-wise LAN multiplayer with PIN-protected private rooms, an Anti-Bot Shield, procedural synthesized audio, and cross-platform touch + gamepad controls in a sleek Godot 4.7 project.

---

## Downloads

Downloadable builds are published on the [**GitHub Releases**](https://github.com/sidharthprem310/raceball-game/releases) page:

| Platform | File | Notes |
| --- | --- | --- |
| **Windows (64-bit)** | `RaceBall-Windows.exe` | Single embedded executable — download & run |
| **Windows (ZIP)** | `RaceBall-Windows.zip` | Zipped copy of the Windows build for easy sharing |
| **Android (ARM64)** | `RaceBall-Android.apk` | Landscape touch-ready APK with LAN/Wi-Fi permissions |
| **Source Code (ZIP)** | [Download ZIP](https://github.com/sidharthprem310/raceball-game/archive/refs/heads/main.zip) | Full Godot 4.7.2 project source |

> **Generating fresh release binaries:**
> - **Automatic (GitHub Actions):** Push a version tag (`git tag v1.0.0 && git push origin v1.0.0`) or click **Actions → Build & Release RaceBall → Run workflow** on GitHub to automatically export and attach `RaceBall-Windows.exe`, `RaceBall-Windows.zip`, and `RaceBall-Android.apk` to Releases.
> - **Manual (Godot Editor):** Follow [EXPORT_CHECKLIST.md](EXPORT_CHECKLIST.md) using the preconfigured [export_presets.cfg](export_presets.cfg).

---

## Game Info

- **Title:** RaceBall (`v1.3.0` — Mega Update: Themes, Cosmetics, Goal Replays, Leaderboards, Tournament Cup, Quick-Chat, Cloud Rooms & Invisible Admin Spectator)
- **Genre:** Arcade Car-Football / Sports Action
- **Engine:** Godot Engine `4.7.2-stable` + **Jolt Physics 3D**
- **Platforms:** Windows Desktop (`x86_64`) & Android (`ARM64`), Gamepad + Keyboard + Mobile Touch
- **Modes:** Solo 1v1 vs AI (`Easy` / `Normal` / `Pro`), Practice Match & Interactive Tutorials, Local 2P (Shared Keyboard), and LAN 1v1 Multiplayer (with Region-Wise Room Discovery & Private PIN Rooms)

---

## Key Features

### Gameplay & Driving Dynamics
- **Custom Arcade Raycast Suspension (`RigidBody3D`):** Low custom center of mass, 4-corner spring-damper suspension tuned for Jolt Physics, speed-sensitive steering curve, handbrake powerslides, and **wall-adhesion downforce** so you can drive up curved walls.
- **Jump, Double-Jump & Dodge-Flips:** Instant jump with coyote time and a `1.25s` double-jump / directional dodge-flip window, plus full mid-air pitch, yaw, and barrel-roll control.
- **Supersonic Boost System:** `0–100` boost meter, thruster force & particles, supersonic nose wind-ring aura above `33.5 m/s`, **6 full-boost orbs** (`+100`), and **8 small boost pads** (`+22`).
- **Punchy Ball Physics:** `150:30` car-to-ball mass ratio, `bounce = 0.62`, `friction = 0.2`, front-bumper hit impulse override scaled by speed/boost/dodge, subtle **Magnus spin curve**, glowing spin belts, hit sparks, shot-speed telemetry (`KM/H`), and a ground drop ring.
- **Dynamic Dual Camera:** Smooth **Follow Cam** (velocity look-ahead) & **Ball Cam** (`Basis.looking_at` with overhead tilt clamp at `34°`), dynamic boost FOV, and micro camera shake.

### Stadium, Audience & Audio
- **Closed Curved Stadium (`@tool` `PitchBuilder`):** Turf stripes, crisp field markings, translucent glass walls with steel ribs, smooth curved corner walls & floor-to-wall fillets, glowing team goals, tiered grandstands, corner floodlight towers, and an outer concrete apron.
- **Live Cheering Audiences (`CrowdManager`):** High-performance `MultiMeshInstance3D` Blue & Orange fan sections waving team flags, jumping harder near close shots, erupting with confetti & pulsing lights on goals, and flashing motivational `Label3D` stadium chants.
- **Zero-Asset Procedural Audio (`SoundManager`):** In-memory signed 8-bit PCM `AudioStreamWAV` synthesizer for pitch-shifting engine hum, boost jet loop, jumps/dodges, velocity-scaled ball hits, pad chimes, goal horn + crowd cheer, stadium chant swells, and UI clicks.

### UI, Progression & Customization
- **Dynamic Animated Loading Screen:** Live rallying mini-match clip, rotating tips, and async threaded scene loading.
- **Open Live-3D Home Screen:** Orbiting real-time stadium preview with on-demand translucent overlay screens (does not block the background view).
- **Interactive Practice Tutorial:** 7 live-tracked tasks awarding `+150 XP`, `+2 Upgrade Points`, and the *Academy Graduate* achievement.
- **13 Trackable Achievements:** Live in-match toast banners and progress bars awarding Upgrade Points & XP.
- **Car Configuration & Performance Upgrades (Garage):** Live paint presets, spoiler styles (`None`, `Street`, `GT Wing`, `Aero Twin`), neon underglow toggle/colors, wheel scale, dynamic chassis tuning sliders (suspension stiffness, ride height, steering, grip, jump power), and 5-tier upgrades (Engine, Boost, Handling, Bumper, Air Control).
- **Pause Menu & Full Settings (`Esc` / `Start`):** Resume, Restart Game, Quick Save, Return to Home Screen, Graphics (Presets, Glow, Shadows, MSAA, Render Scale, FPS Limit), Audio (Master/SFX/Engine/Crowd/Mute), Display (Windowed/Borderless/Fullscreen, VSync, FPS counter, FOV, Shake), and live Keyboard/Gamepad **Control Rebinding**.
- **3-Slot Save / Load System:** Continuous auto-save plus 3 manual save slots (`user://raceball_slot_<n>.cfg`).

### Multiplayer & Anti-Bot Shield
- **Create Room (Host):** Room Name, Host Name, Region (`Asia`, `Europe`, `North America`, `South America`, `Oceania`, `Middle East & Africa`), Port, and optional **Private PIN/Key**.
- **Discover Rooms Region-Wise:** Automatic UDP broadcast discovery (port `7778`) with region filtering, `[PUBLIC]` / `[PRIVATE]` badges, and masked PIN prompt dialogs.
- **Anti-Bot Shield:**
  - Strictly **1v1 human vs human** — AI bots are banned in multiplayer rooms.
  - **SHA-256 challenge-response handshake** (raw PIN is never broadcast or sent in plaintext).
  - **3-strike PIN auto-ban** (5-minute IP ban).
  - **Packet rate limiting** (`45` packets/sec flood kick + ban).
  - **Strict sender-ID, finite-math, bounds, and speed sanitization.**
- *Note:* Each player must install RaceBall on their device. Discovery works automatically on the same Wi-Fi/LAN/hotspot; for internet play across different networks, use a virtual-LAN tool like **Tailscale** or **ZeroTier** and **Direct Join**.

---

## Controls

| Action | Keyboard | Gamepad | Local 2P (Orange) |
| --- | --- | --- | --- |
| Throttle | `W` / `Up` | Right Trigger (Axis 5) | `Up Arrow` |
| Reverse / Brake | `S` / `Down` | Left Trigger (Axis 4) | `Down Arrow` |
| Steer Left / Right | `A` / `D` | Left Stick X (Axis 0) | `Left` / `Right` |
| Jump / Dodge-Flip | `Space` | `A` / Cross | `Enter` |
| Boost | `Shift` / `E` | `B` / Circle / `RB` | `/` |
| Drift / Air Roll | `Ctrl` / `Q` | `X` / Square / `LB` | `.` |
| Ball Cam Toggle | `F` / `C` | `Y` / Triangle | — |
| Kickoff Reset | `R` | Back / Select | — |
| Pause Menu | `Esc` | Start / Menu | — |

On mobile/touchscreens, the virtual thumbstick and action buttons appear automatically when no gamepad is connected and auto-hide as soon as a controller is paired.

---

## Credits

- **Creator & Lead Developer:** **Sidharth Prem**
- **Engine & Physics:** Godot Engine `4.7.2-stable` & Jolt Physics 3D
- **Networking:** Godot `ENetMultiplayerPeer` & `PacketPeerUDP`
- **Audio:** In-memory procedural `AudioStreamWAV` synthesizer
- **Special Thanks:** The open-source Godot & Jolt Physics communities and everyone playtesting RaceBall on PC, Gamepad, and Android.

**Copyright © 2026 Sidharth Prem**
