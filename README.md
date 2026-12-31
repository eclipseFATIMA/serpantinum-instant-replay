# Instant Replay (`eclipsefatima.instant-replay`)

NVIDIA ShadowPlay / Medal.tv-style rolling replay buffer for **Serpantinum**, powered by hardware-accelerated `gpu-screen-recorder`.

## Features
- **Top-bar button & ShadowPlay menu** — clean red armed indicator + active duration in the top bar (0% idle wakeups); left-click opens the menu, right-click saves a clip immediately when armed, middle-click arms/disarms the buffer.
- **Custom clip-length hotkeys** — add one or multiple global shortcuts directly in the top-bar menu or plugin settings (e.g. `Alt+F10 → 30s`, `Alt+F9 → 15s`, `Alt+F11 → 60s`). Checks for duplicate bindings across **MangoWM, Hyprland (Lua & conf), Niri, Sway, and Umbriel**, preserves your original `.bak` backup, writes atomically, and reloads the compositor config.
- **Multi-monitor support** — record the focused screen automatically, all screens, or any specific connected monitor, with live restart whenever duration, quality, audio, or screen settings change.
- **Lossless multi-duration trimming** — the rolling buffer automatically matches your longest bind, and shorter clip binds losslessly stream-copy the exact last N seconds via `ffmpeg -c copy` in under 0.1s.
- **RAM or Disk rolling buffer** — keeps the last 5s–5m in RAM with zero SSD wear, with native Serpantinum OSD, desktop notifications, Control Center quick toggle, and Settings → Screenshot card.
- **Recent clips manager** — play, open folder, or safely trash clips (two-click confirm + `gio trash`) right from the top-bar popup.

## IPC commands
```bash
serpantinum ipc call plugins call eclipsefatima.instant-replay saveClip 30
serpantinum ipc call plugins call eclipsefatima.instant-replay toggle
serpantinum ipc call plugins call eclipsefatima.instant-replay quickTrigger
```

## Removing managed hotkeys before/after uninstall
Shortcuts you add via the plugin are stored inside a marked block (`serpantinum-instant-replay-binds-start` … `serpantinum-instant-replay-binds-end`) in your compositor's keybind config:
- **Before uninstalling:** remove all shortcuts using the `×` button in the popup or plugin settings.
- **After uninstalling:** delete the lines between `serpantinum-instant-replay-binds-start` and `serpantinum-instant-replay-binds-end` in your compositor config (`~/.config/mango/config/keybinds.conf`, `~/.config/hypr/config/keybinds.lua`, `~/.config/hypr/hyprland.lua`, `~/.config/hypr/hyprland.conf`, `~/.config/niri/config/keybinds.kdl`, `~/.config/sway/configDir/keybinds`, or `~/.config/umbriel/config/keybinds.toml`) and reload your compositor.

## Requirements
- Serpantinum `>= 2.8.3`
- `gpu-screen-recorder`, `python3`
- Optional: `pactl` (audio source detection), `xdg-open` (open clips/folder), `ffmpeg` (lossless shorter-bind trimming), `gio` (move deleted clips to trash)

## License
MIT
