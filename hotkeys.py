#!/usr/bin/env python3
"""Multi-WM global hotkey manager for Serpantinum Instant Replay plugin.

Explicitly invoked by user actions in ReplayPopup.qml / Settings.qml to add,
update, or remove clip-save keybinds in the active Wayland compositor config.
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

BLOCK_START = "serpantinum-instant-replay-binds-start"
BLOCK_END = "serpantinum-instant-replay-binds-end"
PLUGIN_ID = "eclipsefatima.instant-replay"

_VALID_KEY_RE = re.compile(r"^[A-Za-z0-9_]+$")
_VALID_MODS = ("Super", "Ctrl", "Alt", "Shift")
_SAFE_BARE_KEYS = frozenset({
    "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12",
    "Print", "Pause", "Insert", "Delete", "Home", "End", "Page_Up", "Page_Down", "Menu",
})


def out_json(payload):
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def detect_compositor():
    desktop = (
        os.environ.get("XDG_CURRENT_DESKTOP", "")
        + " "
        + os.environ.get("XDG_SESSION_DESKTOP", "")
    ).lower()
    if os.environ.get("NIRI_SOCKET") or "niri" in desktop:
        return "niri"
    if os.environ.get("MANGO_INSTANCE_SIGNATURE") or "mango" in desktop:
        return "mango"
    if os.environ.get("UMBRIEL_SOCKET") or "umbriel" in desktop:
        return "umbriel"
    if os.environ.get("SWAYSOCK") or "sway" in desktop:
        return "sway"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") or "hyprland" in desktop:
        return "hyprland"
    return "unknown"


def _run_ok(cmd, timeout=3.0):
    if not cmd or not shutil.which(cmd[0]):
        return False, ""
    try:
        res = subprocess.run(
            cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
        )
        return res.returncode == 0, (res.stdout or "")
    except Exception:
        return False, ""


def _parse_hotkey(combo):
    raw = str(combo or "").strip()
    if not raw:
        return [], "", "empty"
    parts = [p.strip() for p in raw.split("+") if p.strip()]
    mods = []
    key = ""
    mod_aliases = {
        "super": "Super", "meta": "Super", "mod": "Super", "mod4": "Super", "win": "Super",
        "ctrl": "Ctrl", "control": "Ctrl",
        "alt": "Alt", "mod1": "Alt",
        "shift": "Shift",
    }
    for p in parts:
        low = p.lower()
        if low in mod_aliases:
            m = mod_aliases[low]
            if m not in mods:
                mods.append(m)
        else:
            key = p
    mods = [m for m in _VALID_MODS if m in mods]
    if not key or not _VALID_KEY_RE.match(key):
        return [], "", "invalid_key"
    if not mods and key not in _SAFE_BARE_KEYS:
        return [], "", "needs_modifier"
    return mods, key, ""


def _clamp_duration(val):
    try:
        n = int(round(float(val)))
    except Exception:
        n = 30
    return max(5, min(300, n))


def _atomic_write_text(path, content):
    real_path = os.path.realpath(path)
    parent_dir = os.path.dirname(real_path)
    os.makedirs(parent_dir, exist_ok=True)
    mode = None
    if os.path.exists(real_path):
        try:
            mode = os.stat(real_path).st_mode & 0o777
        except OSError:
            mode = None
        bak_path = real_path + ".bak"
        # Preserve the original untouched user config backup on first edit only
        if not os.path.exists(bak_path):
            shutil.copy2(real_path, bak_path)
    fd, tmp_path = tempfile.mkstemp(prefix=".ir-hk-", dir=parent_dir)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(content)
        if mode is not None:
            try:
                os.chmod(tmp_path, mode)
            except OSError:
                pass
        os.replace(tmp_path, real_path)
    finally:
        if os.path.exists(tmp_path):
            try:
                os.remove(tmp_path)
            except OSError:
                pass


def _strip_managed_block(lines):
    """Remove only a well-formed start..end block. If end marker is missing,
    remove only the orphaned start marker and immediately following plugin lines
    so unrelated user config lines are never deleted."""
    out = []
    i = 0
    n = len(lines)
    while i < n:
        if BLOCK_START in lines[i]:
            end_idx = -1
            for j in range(i + 1, n):
                if BLOCK_END in lines[j]:
                    end_idx = j
                    break
            if end_idx >= 0:
                i = end_idx + 1
                continue
            # Orphaned start marker: only drop it and contiguous lines for this plugin
            i += 1
            while i < n and PLUGIN_ID in lines[i]:
                i += 1
            continue
        if BLOCK_END in lines[i]:
            i += 1
            continue
        out.append(lines[i])
        i += 1
    while out and out[-1].strip() == "":
        out.pop()
    return out


def _kdl_find_binds_block(lines):
    in_block_comment = False
    depth = 0
    binds_open = -1
    binds_depth = -1

    for idx, line in enumerate(lines):
        i = 0
        n = len(line)
        in_str = False
        esc = False
        code_chars = []
        while i < n:
            ch = line[i]
            nxt = line[i + 1] if i + 1 < n else ""
            if in_block_comment:
                if ch == "*" and nxt == "/":
                    in_block_comment = False
                    i += 2
                    continue
                i += 1
                continue
            if in_str:
                if esc:
                    esc = False
                elif ch == "\\":
                    esc = True
                elif ch == '"':
                    in_str = False
                i += 1
                continue
            if ch == "/" and nxt == "/":
                break
            if ch == "/" and nxt == "*":
                in_block_comment = True
                i += 2
                continue
            if ch == '"':
                in_str = True
                code_chars.append(ch)
                i += 1
                continue
            code_chars.append(ch)
            i += 1

        stripped = "".join(code_chars)
        if binds_open < 0 and depth == 0 and re.match(r"^\s*binds\b.*\{", stripped):
            binds_open = idx
            binds_depth = depth

        for ch in stripped:
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth = max(0, depth - 1)
                if binds_open >= 0 and depth == binds_depth:
                    return binds_open, idx
    return -1, -1


def _norm_combo_key(combo_str):
    parts = [p.strip().lower() for p in re.split(r"[\+\s]+", str(combo_str or "").strip()) if p.strip()]
    key_aliases = {
        "prior": "page_up",
        "next": "page_down",
        "return": "return",
        "enter": "return",
    }
    mapped = []
    for p in parts:
        if p in ("none", ""):
            continue
        if p in ("mod", "mod4", "$mod", "super", "meta", "win", "logo"):
            mapped.append("super")
        elif p in ("ctrl", "control"):
            mapped.append("ctrl")
        elif p in ("alt", "mod1"):
            mapped.append("alt")
        elif p == "shift":
            mapped.append("shift")
        else:
            mapped.append(key_aliases.get(p, p))
    if len(mapped) <= 1:
        return "+".join(mapped)
    return "+".join(sorted(mapped[:-1]) + [mapped[-1]])


def _kdl_has_duplicate_key(lines, start_idx, end_idx, combo_str):
    want = _norm_combo_key(combo_str)
    for ln in lines[start_idx:end_idx + 1]:
        s = re.sub(r"//.*$", "", ln).strip()
        if not s or s.startswith("binds"):
            continue
        m = re.match(r'^"?([A-Za-z0-9_+-]+)"?\s*(?:\{|[a-zA-Z])', s)
        if m and _norm_combo_key(m.group(1)) == want:
            return True
    return False


def _toml_find_keybinds_section(lines):
    hdr = -1
    for idx, line in enumerate(lines):
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        if re.match(r"^\[\s*keybinds\s*\]\s*(?:#.*)?$", s):
            hdr = idx
            continue
        if hdr >= 0 and re.match(r"^\[[^\[\]]+\]\s*(?:#.*)?$", s):
            return hdr, idx
    if hdr >= 0:
        return hdr, len(lines)
    return -1, -1


def _toml_has_duplicate_key(lines, start_idx, end_idx, combo_str):
    want = _norm_combo_key(combo_str)
    for ln in lines[start_idx + 1:end_idx]:
        s = ln.strip()
        if not s or s.startswith("#"):
            continue
        m = re.match(r'^(?:"([^"]+)"|\'([^\']+)\'|([A-Za-z0-9_+-]+))\s*=', s)
        if m:
            found = (m.group(1) or m.group(2) or m.group(3) or "").strip()
            if _norm_combo_key(found) == want:
                return True
    return False


def _mango_has_duplicate_key(lines, mods, key):
    want = _norm_combo_key("+".join(mods + [_mango_key(key)]))
    for ln in lines:
        s = ln.split("#", 1)[0].strip()
        m = re.match(r"^bind[a-z]*\s*=\s*([^,]+),([^,]+),", s, re.IGNORECASE)
        if m:
            raw_mods = m.group(1).strip()
            raw_key = m.group(2).strip()
            existing = _norm_combo_key(f"{raw_mods}+{raw_key}")
            if existing == want:
                return True
    return False


def _lua_eval_first_arg(expr, lua_vars):
    """Evaluate a simple Lua string/concatenation expression like `mainMod .. " + Q"`."""
    # Split on top-level `..` outside quotes
    tokens = []
    cur = []
    in_q = ""
    esc = False
    i = 0
    n = len(expr)
    while i < n:
        ch = expr[i]
        if in_q:
            cur.append(ch)
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == in_q:
                in_q = ""
            i += 1
            continue
        if ch in ('"', "'"):
            in_q = ch
            cur.append(ch)
            i += 1
            continue
        if ch == "." and i + 1 < n and expr[i + 1] == ".":
            tokens.append("".join(cur).strip())
            cur = []
            i += 2
            continue
        cur.append(ch)
        i += 1
    if cur:
        tokens.append("".join(cur).strip())

    parts = []
    for tok in tokens:
        if not tok:
            continue
        if (len(tok) >= 2) and ((tok[0] == '"' and tok[-1] == '"') or (tok[0] == "'" and tok[-1] == "'")):
            parts.append(tok[1:-1])
        elif tok in lua_vars:
            parts.append(lua_vars[tok])
        elif tok.startswith("_G.") and tok[3:] in lua_vars:
            parts.append(lua_vars[tok[3:]])
        else:
            # Handle inline fallback like `(_G.mainMod or "SUPER")`
            m_or = re.search(r'\bor\s*["\']([^"\']+)["\']', tok)
            if m_or:
                parts.append(m_or.group(1))
    return "".join(parts).strip()


def _lua_extract_first_call_arg(s, open_paren_idx):
    """Return substring inside `(...)` up to the first top-level comma or closing paren."""
    in_q = ""
    esc = False
    depth = 0
    start = open_paren_idx + 1
    for i in range(start, len(s)):
        ch = s[i]
        if in_q:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == in_q:
                in_q = ""
            continue
        if ch in ('"', "'"):
            in_q = ch
            continue
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            if depth == 0:
                return s[start:i].strip()
            depth -= 1
        elif ch == "," and depth == 0:
            return s[start:i].strip()
    return ""


def _hypr_lua_has_duplicate_key(lines, mods, key):
    want = _norm_combo_key("+".join(mods + [_mango_key(key)]))
    lua_vars = {"mainMod": "SUPER"}
    for ln in lines:
        s = ln.split("--", 1)[0].strip()
        if not s:
            continue
        # Match `local mainMod = _G.mainMod or "SUPER"` or `local mainMod = "SUPER"` or `mainMod = "SUPER"`
        mv = re.match(r'^(?:local\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.+)$', s)
        if mv:
            vname = mv.group(1)
            rhs = mv.group(2).strip()
            m_lit = re.search(r'["\']([^"\']+)["\']', rhs)
            if m_lit:
                lua_vars[vname] = m_lit.group(1)
    for ln in lines:
        s = ln.split("--", 1)[0].strip()
        if not s:
            continue
        for m in re.finditer(r'\bhl\.bind\w*\s*\(', s):
            first_arg = _lua_extract_first_call_arg(s, m.end() - 1)
            if not first_arg:
                continue
            resolved = _lua_eval_first_arg(first_arg, lua_vars)
            if resolved and _norm_combo_key(resolved) == want:
                return True
    return False


def _hypr_conf_has_duplicate_key(lines, mods, key):
    want = _norm_combo_key("+".join(mods + [_mango_key(key)]))
    # Resolve $mainMod variable if defined in hyprland.conf
    main_mod = "SUPER"
    for ln in lines:
        s = ln.split("#", 1)[0].strip()
        mm = re.match(r"^\$mainMod\s*=\s*(\S+)", s)
        if mm:
            main_mod = mm.group(1).strip()
    for ln in lines:
        s = ln.split("#", 1)[0].strip()
        m = re.match(r"^bind[a-z]*\s*=\s*([^,]*),([^,]+),", s, re.IGNORECASE)
        if m:
            raw_mods = m.group(1).strip().replace("$mainMod", main_mod)
            raw_key = m.group(2).strip()
            existing = _norm_combo_key(f"{raw_mods} {raw_key}")
            if existing == want:
                return True
    return False


def _sway_has_duplicate_key(lines, mods, key):
    want = _norm_combo_key("+".join(mods + [_sway_key(key)]))
    mod_var = "Mod4"
    for ln in lines:
        s = ln.split("#", 1)[0].strip()
        mm = re.match(r"^set\s+\$mod\s+(\S+)", s)
        if mm:
            mod_var = mm.group(1).strip()
    for ln in lines:
        s = ln.split("#", 1)[0].strip()
        m = re.match(r"^bindsym\s+(?:--[a-z-]+\s+)*(\S+)\s+", s)
        if m:
            combo_raw = m.group(1).replace("$mod", mod_var)
            if _norm_combo_key(combo_raw) == want:
                return True
    return False


def _mango_key(key):
    m = {"Space": "space", "Page_Up": "Prior", "Page_Down": "Next"}
    return m.get(key, key.upper() if len(key) == 1 else key)


def _niri_key(key):
    m = {"Page_Up": "Page_Up", "Page_Down": "Page_Down", "Return": "Return", "Space": "Space"}
    return m.get(key, key.upper() if len(key) == 1 else key)


def _sway_key(key):
    m = {"Space": "space", "Page_Up": "Prior", "Page_Down": "Next"}
    return m.get(key, key.lower() if len(key) == 1 else key)


def _find_wm_keybinds_file(wm):
    home = os.path.expanduser("~")
    if wm == "mango":
        for p in (
            os.path.join(home, ".config/mango/config/keybinds.conf"),
            os.path.join(home, ".config/mango/config.conf"),
        ):
            if os.path.exists(p):
                return p, "mango"
        return "", "mango"
    if wm == "hyprland":
        for p, fmt in (
            (os.path.join(home, ".config/hypr/config/keybinds.lua"), "hypr_lua"),
            (os.path.join(home, ".config/hypr/hyprland.lua"), "hypr_lua"),
            (os.path.join(home, ".config/hypr/hyprland.conf"), "hypr_conf"),
        ):
            if os.path.exists(p):
                return p, fmt
        return "", "hypr_conf"
    if wm == "niri":
        for p in (
            os.path.join(home, ".config/niri/config/keybinds.kdl"),
            os.path.join(home, ".config/niri/config.kdl"),
        ):
            if os.path.exists(p):
                return p, "niri"
        return "", "niri"
    if wm == "sway":
        for p in (
            os.path.join(home, ".config/sway/configDir/keybinds"),
            os.path.join(home, ".config/sway/config"),
        ):
            if os.path.exists(p):
                return p, "sway"
        return "", "sway"
    if wm == "umbriel":
        for p in (
            os.path.join(home, ".config/umbriel/config/keybinds.toml"),
            os.path.join(home, ".config/umbriel/config.toml"),
        ):
            if os.path.exists(p):
                return p, "umbriel"
        return "", "umbriel"
    return "", "unknown"


def _reload_wm_config(wm):
    if wm == "mango":
        ok, _ = _run_ok(["mmsg", "dispatch", "reload_config"], timeout=3.0)
        return ok
    if wm == "hyprland":
        ok, _ = _run_ok(["hyprctl", "reload"], timeout=3.0)
        return ok
    if wm == "sway":
        ok, _ = _run_ok(["swaymsg", "reload"], timeout=3.0)
        return ok
    if wm == "niri":
        return True
    if wm == "umbriel":
        ok, _ = _run_ok(["umbriel", "msg", "reload"], timeout=3.0)
        return ok
    return False


def _cmd_for_duration(duration):
    argv = [
        "serpantinum", "ipc", "call", "plugins", "call",
        PLUGIN_ID, "saveClip", str(duration),
    ]
    return argv, " ".join(argv)


def cmd_info():
    wm = detect_compositor()
    cfg_path, fmt = _find_wm_keybinds_file(wm)
    out_json({
        "ok": True,
        "wm": wm,
        "format": fmt,
        "configPath": cfg_path,
        "supported": wm != "unknown" and bool(cfg_path),
        "exampleCommand": f"serpantinum ipc call plugins call {PLUGIN_ID} saveClip 30",
    })
    return 0


def cmd_sync(binds_json):
    wm = detect_compositor()
    cfg_path, fmt = _find_wm_keybinds_file(wm)
    if wm == "unknown" or not cfg_path:
        out_json({
            "ok": False,
            "code": "unsupported_wm" if wm == "unknown" else "config_not_found",
            "wm": wm,
            "error": (
                "Unsupported Wayland compositor. Bind the IPC command manually in your WM config."
                if wm == "unknown"
                else f"No active {wm} keybinds config file found. Bind the IPC command manually."
            ),
        })
        return 1

    try:
        raw_binds = json.loads(binds_json or "[]")
        if not isinstance(raw_binds, list):
            raw_binds = []
    except Exception as e:
        out_json({"ok": False, "code": "invalid_json", "wm": wm, "error": str(e)})
        return 1

    # Validate & deduplicate by normalized combo
    normalized = []
    seen = set()
    for item in raw_binds:
        if not isinstance(item, dict):
            continue
        mods, key, err = _parse_hotkey(item.get("combo", ""))
        if err == "needs_modifier":
            out_json({
                "ok": False,
                "code": "needs_modifier",
                "wm": wm,
                "error": "Add a modifier (Alt, Ctrl, Super, Shift) or use F1–F12.",
            })
            return 1
        if not key:
            continue
        canonical = "+".join(mods + [key])
        norm = _norm_combo_key(canonical)
        if norm in seen:
            continue
        seen.add(norm)
        dur = _clamp_duration(item.get("duration", 30))
        normalized.append({"combo": canonical, "mods": mods, "key": key, "duration": dur})

    try:
        with open(cfg_path, "r", encoding="utf-8", errors="replace") as f:
            existing_text = f.read()
    except OSError as e:
        out_json({"ok": False, "code": "read_failed", "wm": wm, "error": str(e)})
        return 1

    cleaned = _strip_managed_block(existing_text.splitlines())

    if normalized:
        if fmt == "mango":
            mod_map = {"Super": "SUPER", "Ctrl": "CTRL", "Alt": "ALT", "Shift": "SHIFT"}
            block = [f"# {BLOCK_START}"]
            for b in normalized:
                if _mango_has_duplicate_key(cleaned, b["mods"], b["key"]):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {b['combo']} is already bound in MangoWM config.",
                    })
                    return 1
                mod_str = "+".join(mod_map[m] for m in b["mods"]) if b["mods"] else "NONE"
                _, cmd_str = _cmd_for_duration(b["duration"])
                block.append(f"bind={mod_str},{_mango_key(b['key'])},spawn,{cmd_str}")
            block.append(f"# {BLOCK_END}")
            if cleaned:
                cleaned.append("")
            cleaned.extend(block)
        elif fmt == "hypr_lua":
            mod_map = {"Super": "SUPER", "Ctrl": "CTRL", "Alt": "ALT", "Shift": "SHIFT"}
            block = [f"-- {BLOCK_START}"]
            for b in normalized:
                if _hypr_lua_has_duplicate_key(cleaned, b["mods"], b["key"]):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {b['combo']} is already bound in Hyprland config.",
                    })
                    return 1
                parts = [mod_map[m] for m in b["mods"]] + [_mango_key(b["key"])]
                combo_lua = " + ".join(parts)
                _, cmd_str = _cmd_for_duration(b["duration"])
                block.append(f'hl.bind("{combo_lua}", hl.dsp.exec_cmd("{cmd_str}"))')
            block.append(f"-- {BLOCK_END}")
            if cleaned:
                cleaned.append("")
            cleaned.extend(block)
        elif fmt == "hypr_conf":
            mod_map = {"Super": "SUPER", "Ctrl": "CTRL", "Alt": "ALT", "Shift": "SHIFT"}
            block = [f"# {BLOCK_START}"]
            for b in normalized:
                if _hypr_conf_has_duplicate_key(cleaned, b["mods"], b["key"]):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {b['combo']} is already bound in Hyprland config.",
                    })
                    return 1
                mod_str = " ".join(mod_map[m] for m in b["mods"])
                _, cmd_str = _cmd_for_duration(b["duration"])
                block.append(f"bind = {mod_str}, {_mango_key(b['key'])}, exec, {cmd_str}")
            block.append(f"# {BLOCK_END}")
            if cleaned:
                cleaned.append("")
            cleaned.extend(block)
        elif fmt == "sway":
            mod_map = {"Super": "Mod4", "Ctrl": "Control", "Alt": "Mod1", "Shift": "Shift"}
            block = [f"# {BLOCK_START}"]
            for b in normalized:
                if _sway_has_duplicate_key(cleaned, b["mods"], b["key"]):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {b['combo']} is already bound in Sway config.",
                    })
                    return 1
                parts = [mod_map[m] for m in b["mods"]] + [_sway_key(b["key"])]
                _, cmd_str = _cmd_for_duration(b["duration"])
                block.append(f"bindsym {'+'.join(parts)} exec {cmd_str}")
            block.append(f"# {BLOCK_END}")
            if cleaned:
                cleaned.append("")
            cleaned.extend(block)
        elif fmt == "niri":
            mod_map = {"Super": "Super", "Ctrl": "Ctrl", "Alt": "Alt", "Shift": "Shift"}
            b_open, b_close = _kdl_find_binds_block(cleaned)
            block = [f"    // {BLOCK_START}"]
            for b in normalized:
                parts = [mod_map[m] for m in b["mods"]] + [_niri_key(b["key"])]
                combo_kdl = "+".join(parts)
                if b_open >= 0 and b_close >= b_open and _kdl_has_duplicate_key(cleaned, b_open, b_close, combo_kdl):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {combo_kdl} is already bound in Niri config.",
                    })
                    return 1
                argv, _ = _cmd_for_duration(b["duration"])
                spawn_args = " ".join(f'"{a}"' for a in argv)
                block.append(f"    {combo_kdl} {{ spawn {spawn_args}; }}")
            block.append(f"    // {BLOCK_END}")
            if b_open >= 0 and b_close >= b_open:
                close_line = cleaned[b_close]
                if close_line.strip() == "}":
                    cleaned = cleaned[:b_close] + block + cleaned[b_close:]
                else:
                    brace_pos = close_line.rfind("}")
                    before = close_line[:brace_pos].rstrip()
                    after = close_line[brace_pos:]
                    cleaned = cleaned[:b_close] + ([before] if before else []) + block + [after] + cleaned[b_close + 1:]
            else:
                if cleaned:
                    cleaned.append("")
                cleaned.extend(["binds {"] + block + ["}"])
        elif fmt == "umbriel":
            mod_map = {"Super": "Mod", "Ctrl": "Ctrl", "Alt": "Alt", "Shift": "Shift"}
            sec_start, sec_end = _toml_find_keybinds_section(cleaned)
            block = [f"# {BLOCK_START}"]
            for b in normalized:
                parts = [mod_map[m] for m in b["mods"]] + [_niri_key(b["key"])]
                combo_toml = "+".join(parts)
                if sec_start >= 0 and _toml_has_duplicate_key(cleaned, sec_start, sec_end, combo_toml):
                    out_json({
                        "ok": False,
                        "code": "duplicate_key",
                        "wm": wm,
                        "combo": b["combo"],
                        "error": f"Shortcut {combo_toml} is already bound in Umbriel config.",
                    })
                    return 1
                _, cmd_str = _cmd_for_duration(b["duration"])
                block.append(f'"{combo_toml}" = {{ action = "spawn {cmd_str}", repeat = false }}')
            block.append(f"# {BLOCK_END}")
            if sec_start >= 0:
                insert_at = sec_end
                while insert_at > sec_start + 1 and cleaned[insert_at - 1].strip() == "":
                    insert_at -= 1
                suffix = [""] if (sec_end < len(cleaned) and (insert_at == sec_end or cleaned[insert_at].strip() != "")) else []
                cleaned = cleaned[:insert_at] + block + suffix + cleaned[insert_at:]
            else:
                if cleaned:
                    cleaned.append("")
                cleaned.extend(["[keybinds]"] + block)

    new_text = "\n".join(cleaned) + ("\n" if cleaned else "")
    try:
        _atomic_write_text(cfg_path, new_text)
    except OSError as e:
        out_json({"ok": False, "code": "write_failed", "wm": wm, "error": str(e)})
        return 1

    reloaded = _reload_wm_config(wm)
    out_json({
        "ok": True,
        "wm": wm,
        "configPath": cfg_path,
        "binds": [{"combo": b["combo"], "duration": b["duration"]} for b in normalized],
        "reloaded": reloaded,
    })
    return 0


def main():
    if len(sys.argv) < 2:
        out_json({"ok": False, "error": "Missing command"})
        return 1
    cmd = sys.argv[1]
    if cmd == "info":
        return cmd_info()
    if cmd == "sync":
        payload = sys.argv[2] if len(sys.argv) > 2 else "[]"
        return cmd_sync(payload)
    out_json({"ok": False, "error": f"Unknown command: {cmd}"})
    return 1


if __name__ == "__main__":
    sys.exit(main())
