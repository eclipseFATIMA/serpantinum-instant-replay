.pragma library

var DURATION_PRESETS = [15, 30, 45, 60, 90, 120, 180, 300];
var QUICK_DURATIONS = [15, 30, 60, 120, 300];

var SAFE_BARE_KEYS = {
    "F1": true, "F2": true, "F3": true, "F4": true,
    "F5": true, "F6": true, "F7": true, "F8": true,
    "F9": true, "F10": true, "F11": true, "F12": true,
    "Print": true, "Pause": true, "Insert": true, "Delete": true,
    "Home": true, "End": true, "Page_Up": true, "Page_Down": true, "Menu": true
};

function isSafeBareKey(keyName) {
    return !!SAFE_BARE_KEYS[String(keyName || "")];
}

function clampDuration(val) {
    var n = parseInt(val, 10);
    if (isNaN(n) || n < 5) return 30;
    if (n > 300) return 300;
    return n;
}

function nextDuration(current) {
    var cur = clampDuration(current);
    for (var i = 0; i < DURATION_PRESETS.length; i++) {
        if (DURATION_PRESETS[i] > cur) return DURATION_PRESETS[i];
    }
    return DURATION_PRESETS[0];
}

function prevDuration(current) {
    var cur = clampDuration(current);
    for (var i = DURATION_PRESETS.length - 1; i >= 0; i--) {
        if (DURATION_PRESETS[i] < cur) return DURATION_PRESETS[i];
    }
    return DURATION_PRESETS[DURATION_PRESETS.length - 1];
}

function formatDurationShort(sec, unitS, unitM) {
    var n = clampDuration(sec);
    var sU = unitS || "s";
    var mU = unitM || "m";
    if (n >= 60 && n % 60 === 0) return String(n / 60) + mU;
    return String(n) + sU;
}

function formatBytes(bytes) {
    var b = Number(bytes) || 0;
    if (b < 1024) return b + " B";
    if (b < 1048576) return (b / 1024).toFixed(1) + " KB";
    if (b < 1073741824) return (b / 1048576).toFixed(1) + " MB";
    return (b / 1073741824).toFixed(2) + " GB";
}

function baseName(path) {
    var s = String(path || "");
    var idx = s.lastIndexOf("/");
    return idx >= 0 ? s.slice(idx + 1) : s;
}

function formatClipTime(epochSec) {
    var ts = Number(epochSec) || 0;
    if (ts <= 0) return "";
    var d = new Date(ts * 1000);
    var hh = String(d.getHours()).padStart(2, "0");
    var mm = String(d.getMinutes()).padStart(2, "0");
    var dd = String(d.getDate()).padStart(2, "0");
    var mo = String(d.getMonth() + 1).padStart(2, "0");
    return dd + "." + mo + " " + hh + ":" + mm;
}

function formatCombo(combo) {
    var s = String(combo || "").trim();
    if (s === "") return "";
    return s.split("+").join(" + ");
}

function wmLabel(wm) {
    if (wm === "mango") return "MangoWM";
    if (wm === "hyprland") return "Hyprland";
    if (wm === "niri") return "Niri";
    if (wm === "sway") return "Sway";
    if (wm === "umbriel") return "Umbriel";
    return "";
}

function parseBindsJson(raw) {
    try {
        var parsed = JSON.parse(String(raw || "[]"));
        if (!Array.isArray(parsed)) return [];
        var out = [];
        for (var i = 0; i < parsed.length; i++) {
            var item = parsed[i];
            if (!item || !item.combo) continue;
            out.push({
                combo: String(item.combo).trim(),
                duration: clampDuration(item.duration)
            });
        }
        return out;
    } catch (e) {
        return [];
    }
}

function maxBindDuration(binds) {
    var mx = 0;
    if (!Array.isArray(binds)) return 0;
    for (var i = 0; i < binds.length; i++) {
        var d = clampDuration(binds[i].duration);
        if (d > mx) mx = d;
    }
    return mx;
}

function qtKeyToName(key, text, QtObj) {
    if (key === QtObj.Key_Shift || key === QtObj.Key_Control || key === QtObj.Key_Alt ||
        key === QtObj.Key_Meta || key === QtObj.Key_Super_L || key === QtObj.Key_Super_R ||
        key === QtObj.Key_AltGr || key === QtObj.Key_CapsLock || key === QtObj.Key_NumLock ||
        key === QtObj.Key_unknown) {
        return "";
    }

    if (key >= QtObj.Key_A && key <= QtObj.Key_Z) {
        return String.fromCharCode(65 + (key - QtObj.Key_A));
    }
    if (key >= QtObj.Key_0 && key <= QtObj.Key_9) {
        return String.fromCharCode(48 + (key - QtObj.Key_0));
    }
    if (key >= QtObj.Key_F1 && key <= QtObj.Key_F12) {
        return "F" + (1 + (key - QtObj.Key_F1));
    }

    var special = {};
    special[QtObj.Key_Space] = "Space";
    special[QtObj.Key_Return] = "Return";
    special[QtObj.Key_Enter] = "Return";
    special[QtObj.Key_Tab] = "Tab";
    special[QtObj.Key_Backspace] = "BackSpace";
    special[QtObj.Key_Print] = "Print";
    special[QtObj.Key_Insert] = "Insert";
    special[QtObj.Key_Delete] = "Delete";
    special[QtObj.Key_Home] = "Home";
    special[QtObj.Key_End] = "End";
    special[QtObj.Key_PageUp] = "Page_Up";
    special[QtObj.Key_PageDown] = "Page_Down";
    special[QtObj.Key_Left] = "Left";
    special[QtObj.Key_Right] = "Right";
    special[QtObj.Key_Up] = "Up";
    special[QtObj.Key_Down] = "Down";
    special[QtObj.Key_Minus] = "minus";
    special[QtObj.Key_Equal] = "equal";
    special[QtObj.Key_QuoteLeft] = "grave";
    special[QtObj.Key_Slash] = "slash";
    special[QtObj.Key_Backslash] = "backslash";
    special[QtObj.Key_BracketLeft] = "bracketleft";
    special[QtObj.Key_BracketRight] = "bracketright";
    special[QtObj.Key_Semicolon] = "semicolon";
    special[QtObj.Key_Apostrophe] = "apostrophe";
    special[QtObj.Key_Comma] = "comma";
    special[QtObj.Key_Period] = "period";
    special[QtObj.Key_Pause] = "Pause";
    special[QtObj.Key_Menu] = "Menu";
    if (special[key]) return special[key];

    var cyr = {
        "й": "Q", "ц": "W", "у": "E", "к": "R", "е": "T", "н": "Y", "г": "U", "ш": "I", "щ": "O", "з": "P",
        "х": "bracketleft", "ъ": "bracketright",
        "ф": "A", "ы": "S", "в": "D", "а": "F", "п": "G", "р": "H", "о": "J", "л": "K", "д": "L",
        "ж": "semicolon", "э": "apostrophe",
        "я": "Z", "ч": "X", "с": "C", "м": "V", "и": "B", "т": "N", "ь": "M",
        "б": "comma", "ю": "period", "ё": "grave"
    };
    var ch = String(text || "").toLowerCase();
    if (ch.length === 1 && cyr[ch]) return cyr[ch];
    if (key >= 0x0410 && key <= 0x0451) {
        var fromCode = String.fromCharCode(key).toLowerCase();
        if (cyr[fromCode]) return cyr[fromCode];
    }
    return "";
}
