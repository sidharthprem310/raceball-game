# RaceBall — Export & Share Checklist

Both **Windows Desktop** and **Android** presets are already configured in `export_presets.cfg` with:
- `addons/godot_antigravity_mcp/*` excluded from exports
- Single-file embedded `.exe` (`build/windows/RaceBall.exe`)
- Landscape ARM64 `.apk` (`build/android/RaceBall.apk`) with Wi-Fi / LAN / Multicast permissions enabled for room discovery

## Before You Export (One Time)
1. **Install Export Templates:** In Godot, go to **Editor → Manage Export Templates → Download and Install** for Godot `4.7.2-stable`.
2. **Disable Editor Bridge Autoload for Release Builds:**
   - Open **Project → Project Settings → Globals → Autoload**.
   - Temporarily uncheck **Enable** on `GodotAntigravityRuntime` before exporting so the exported build doesn't look for the excluded editor-bridge script.
   - *(Re-enable it afterward if you want live MCP runtime debugging in the editor.)*
3. **Create Output Folders** (if Godot prompts): `build/windows/` and `build/android/`.

## Export Windows `.exe` (for PC Testers)
1. Open **Project → Export...** and select **Windows Desktop**.
2. Click **Export Project...**, uncheck **Export With Debug**, and save to `build/windows/RaceBall.exe`.
3. Zip `RaceBall.exe` (or share it directly) via Google Drive, OneDrive, Discord, or itch.io (private draft link with password).
4. Testers simply unzip and run `RaceBall.exe` (if SmartScreen shows "Unknown publisher", click **More info → Run anyway**).

## Export Android `.apk` (for Mobile Testers)
1. Confirm SDK/Java paths under **Editor → Editor Settings → Export → Android** (SDK detected at `C:\Users\ACER\AppData\Local\Android\Sdk`).
2. Open **Project → Export...** and select **Android**.
3. Click **Export Project...** and save to `build/android/RaceBall.apk`.
4. Send `RaceBall.apk` to testers (they allow "Install from unknown sources" once to install).

## Multiplayer Testing Checklist
- **Same Wi-Fi / Hotspot:** Host opens **Play Online / Rooms → Create Room** → Guest filters by Region under **Discover Rooms** → click **Join** (enter PIN if private).
- **Over the Internet:** Both players install a free virtual-LAN app (e.g. **Tailscale** or **ZeroTier**), then the guest uses **Direct Join** with the host's virtual IP, port `7777`, and PIN.
- **Windows Firewall:** Click **Allow access** when Windows asks on first host so UDP ports `7777` (game) and `7778` (room discovery) work.
