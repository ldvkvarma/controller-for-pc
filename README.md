# Controller (Phone-to-PC Wireless Controller)

Local-network Android-to-Windows remote controller supporting Mouse, Keyboard, Gaming Joystick (WASD & genuine XInput Virtual Xbox 360 Controller), Media, and Windows PC Controls.

## Direct Downloads (GitHub Releases)

- **Android App (`Controller.apk`)**: https://github.com/ldvkvarma/controller-for-pc/releases/latest/download/Controller.apk
- **Windows Server Portable (`ControllerServer-Windows.zip`)**: https://github.com/ldvkvarma/controller-for-pc/releases/latest/download/ControllerServer-Windows.zip
- **Windows Installer (`ControllerServerSetup.exe`, if built with Inno Setup)**: https://github.com/ldvkvarma/controller-for-pc/releases/latest/download/ControllerServerSetup.exe

## Network & Hardware Architecture

```text
Android Smartphone
        |  Wi-Fi (Local LAN, no internet required)
        v
   Wi-Fi Router
        |  Ethernet (Windows 11 Desktop PC)
        v
Windows 11 Desktop PC (Python WebSocket Server)
        |
        +--> PyAutoGUI / Win32 SendInput (Mouse, Keyboard, Media, Shortcuts)
        +--> ViGEmBus + vgamepad (Genuine Virtual Xbox 360 / XInput Gamepad)
        +--> Win32 API / psutil (PC Power, Lock, Window Switch, Telemetry)
```

## Project Structure

- `mobile_app/` - Flutter Android application (Material 3 dark theme)
  - `lib/core/` - Constants, protocol definitions
  - `lib/models/` - Connection state, device info, gaming profiles, shortcuts, telemetry
  - `lib/services/` - UDP discovery, pinned TLS WebSocket client, secure storage
  - `lib/providers/` - Reactive state providers
  - `lib/screens/` - Home, Mouse, Keyboard, Gaming (fixed fullscreen), Media & PC Controls, Settings
  - `lib/widgets/` - Reusable dark/purple UI cards, touchpad, analog joystick, gamepad controls
  - `lib/controllers/` - Input throttling, mouse, keyboard, gaming, media/system controllers
  - `lib/theme/` - Black/charcoal + purple/blue Material 3 theme
- `windows_server/` - Python Windows 11 server
  - `server/` - Async WebSocket server & session lifecycle (`TCP_NODELAY`)
  - `network/` - UDP LAN discovery responder & system telemetry
  - `input/` - Mouse, keyboard, media, and confirmation-gated PC control handlers
  - `gamepad/` - WASD scan-code mapper & ViGEmBus Xbox 360 XInput controller
  - `security/` - TLS cert generator, PIN pairing, trusted-device store, validator, rate limiter
  - `config/` - `.env` & validated runtime configuration
  - `packaging/` - PyInstaller build, per-user Windows installer, and Inno Setup script
  - `utils/` - Environment diagnostics and Private-network firewall check script

## Building Release Deliverables

### Windows Server Executable & Installer
```powershell
cd windows_server
.\packaging\build_windows_exe.ps1
.\packaging\install_local_user.ps1 -DesktopShortcut
```
*(Optional Inno Setup 6 installer: open or compile `windows_server\packaging\PCRemoteServer.iss` with `ISCC.exe`.)*

### Android Release APK
```powershell
cd mobile_app
.\build_release_apk.ps1
```
Output APK: `mobile_app/build/app/outputs/flutter-apk/app-release.apk`.
