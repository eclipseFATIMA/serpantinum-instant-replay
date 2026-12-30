# Instant Replay (`eclipsefatima.instant-replay`)

NVIDIA ShadowPlay / Medal.tv-style rolling replay buffer for **Serpantinum**, powered by hardware-accelerated `gpu-screen-recorder`.

## Features
- **Top-bar button & ShadowPlay menu** — pulsing red dot + active duration in the top bar; left-click opens the menu, right-click saves a clip immediately when armed, middle-click arms/disarms the buffer.
- **Custom clip-length hotkeys** — add one or multiple global shortcuts directly in the top-bar menu or plugin settings (e.g. `Alt+F10 → 30s`, `Alt+F9 → 15s`, `Alt+F11 → 60s`). Automatically writes to and reloads **MangoWM, Hyprland (Lua & conf), Niri, Sway, and Umbriel**.
- **Lossless multi-duration trimming** — the rolling buffer automatically matches your longest bind, and shorter clip binds losslessly stream-copy the exact last N seconds via `ffmpeg -c copy` in under 0.1s.
- **RAM or Disk rolling buffer** — keeps the last 5s–5m in RAM with zero SSD wear, with native Serpantinum OSD, desktop notifications, Control Center quick toggle, and Settings → Screenshot card.
- **Recent clips manager** — play, delete, or open the replays folder right from the top-bar popup.

## IPC commands
```bash
serpantinum ipc call plugins call eclipsefatima.instant-replay saveClip 30
serpantinum ipc call plugins call eclipsefatima.instant-replay toggle
serpantinum ipc call plugins call eclipsefatima.instant-replay quickTrigger
```

## Requirements
- Serpantinum `>= 2.8.3`
- `gpu-screen-recorder`, `python3`
- `ffmpeg` (optional, for shorter clip binds)

## License
MIT
