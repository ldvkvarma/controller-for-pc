"""Windows keyboard & shortcut controller using PyAutoGUI and Win32 Unicode SendInput."""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import logging
import platform
from typing import Protocol

import pyautogui

from security.validator import CommandEnvelope, ValidationError
from server.session import ClientSession

logger = logging.getLogger(__name__)

MAX_TEXT_LENGTH = 1000
MAX_HOTKEY_LEN = 5

KEY_ALIASES: dict[str, str] = {
    "escape": "esc",
    "control": "ctrl",
    "windows": "win",
    "super": "win",
    "return": "enter",
    "del": "delete",
    "prtsc": "printscreen",
    "pgup": "pageup",
    "pgdn": "pagedown",
}

MODIFIER_KEYS = frozenset({"ctrl", "alt", "shift", "win"})

ALLOWED_KEYS = frozenset(
    {
        *list("abcdefghijklmnopqrstuvwxyz"),
        *list("0123456789"),
        *[f"f{i}" for i in range(1, 13)],
        "enter",
        "esc",
        "space",
        "tab",
        "backspace",
        "delete",
        "insert",
        "home",
        "end",
        "pageup",
        "pagedown",
        "up",
        "down",
        "left",
        "right",
        "capslock",
        "printscreen",
        "ctrl",
        "alt",
        "shift",
        "win",
        "`",
        "-",
        "=",
        "[",
        "]",
        "\\",
        ";",
        "'",
        ",",
        ".",
        "/",
    }
)


class KeyboardBackend(Protocol):
    """Abstraction over Windows keyboard actions for production and testing."""

    def key_tap(self, key: str) -> None: ...
    def key_down(self, key: str) -> None: ...
    def key_up(self, key: str) -> None: ...
    def hotkey(self, keys: list[str]) -> None: ...
    def type_text(self, text: str) -> None: ...


# Win32 SendInput structs for Unicode text injection
_INPUT_KEYBOARD = 1
_KEYEVENTF_KEYUP = 0x0002
_KEYEVENTF_UNICODE = 0x0004


class _MOUSEINPUT(ctypes.Structure):
    _fields_ = [
        ("dx", wintypes.LONG),
        ("dy", wintypes.LONG),
        ("mouseData", wintypes.DWORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ctypes.c_size_t),
    ]


class _KEYBDINPUT(ctypes.Structure):
    _fields_ = [
        ("wVk", wintypes.WORD),
        ("wScan", wintypes.WORD),
        ("dwFlags", wintypes.DWORD),
        ("time", wintypes.DWORD),
        ("dwExtraInfo", ctypes.c_size_t),
    ]


class _HARDWAREINPUT(ctypes.Structure):
    _fields_ = [
        ("uMsg", wintypes.DWORD),
        ("wParamL", wintypes.WORD),
        ("wParamH", wintypes.WORD),
    ]


class _INPUT_UNION(ctypes.Union):
    _fields_ = [
        ("mi", _MOUSEINPUT),
        ("ki", _KEYBDINPUT),
        ("hi", _HARDWAREINPUT),
    ]


class _INPUT(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("union", _INPUT_UNION)]


def _send_win32_unicode_char(ch: str) -> None:
    """Inject a single Unicode character using Win32 SendInput (UTF-16 units)."""
    encoded = ch.encode("utf-16-le")
    for idx in range(0, len(encoded), 2):
        code_unit = int.from_bytes(encoded[idx : idx + 2], "little")
        down = _INPUT(
            type=_INPUT_KEYBOARD,
            union=_INPUT_UNION(
                ki=_KEYBDINPUT(wVk=0, wScan=code_unit, dwFlags=_KEYEVENTF_UNICODE, time=0, dwExtraInfo=0)
            ),
        )
        up = _INPUT(
            type=_INPUT_KEYBOARD,
            union=_INPUT_UNION(
                ki=_KEYBDINPUT(
                    wVk=0,
                    wScan=code_unit,
                    dwFlags=_KEYEVENTF_UNICODE | _KEYEVENTF_KEYUP,
                    time=0,
                    dwExtraInfo=0,
                )
            ),
        )
        pair = (_INPUT * 2)(down, up)
        sent = ctypes.windll.user32.SendInput(2, pair, ctypes.sizeof(_INPUT))
        if sent != 2:
            logger.warning("SendInput failed for char %r (sent=%s)", ch, sent)


class WindowsKeyboardBackend:
    """Production keyboard backend combining PyAutoGUI keys and Win32 Unicode SendInput."""

    def __init__(self) -> None:
        pyautogui.PAUSE = 0
        pyautogui.FAILSAFE = False

    def key_tap(self, key: str) -> None:
        pyautogui.press(key, _pause=False)

    def key_down(self, key: str) -> None:
        pyautogui.keyDown(key, _pause=False)

    def key_up(self, key: str) -> None:
        pyautogui.keyUp(key, _pause=False)

    def hotkey(self, keys: list[str]) -> None:
        pyautogui.hotkey(*keys, interval=0.02, _pause=False)

    def type_text(self, text: str) -> None:
        is_windows = platform.system() == "Windows"
        for ch in text:
            if ch == "\n":
                pyautogui.press("enter", _pause=False)
            elif ch == "\t":
                pyautogui.press("tab", _pause=False)
            elif ch == "\r":
                continue
            elif is_windows:
                _send_win32_unicode_char(ch)
            else:
                pyautogui.write(ch, _pause=False)


class KeyboardController:
    """Validates and executes remote keyboard, shortcut, and text commands."""

    def __init__(self, backend: KeyboardBackend | None = None) -> None:
        self._backend: KeyboardBackend = backend or WindowsKeyboardBackend()
        self._held_keys: set[str] = set()

    @property
    def held_keys(self) -> frozenset[str]:
        return frozenset(self._held_keys)

    async def handle_command(
        self,
        session: ClientSession,
        envelope: CommandEnvelope,
    ) -> dict[str, object] | None:
        """Dispatch validated keyboard commands."""
        action = envelope.action
        payload = envelope.payload

        if action == "tap":
            key = normalize_key(payload.get("key"))
            raw_mods = payload.get("modifiers", [])
            if not isinstance(raw_mods, list) or len(raw_mods) > 4:
                raise ValidationError("INVALID_MODIFIERS", "Field 'modifiers' must be a short list.")
            mods = [normalize_modifier(m) for m in raw_mods]
            if mods:
                self._backend.hotkey([*mods, key])
            else:
                self._backend.key_tap(key)
            return None

        if action == "down":
            key = normalize_key(payload.get("key"))
            if key not in self._held_keys:
                self._held_keys.add(key)
                self._backend.key_down(key)
            return None

        if action == "up":
            key = normalize_key(payload.get("key"))
            self._held_keys.discard(key)
            self._backend.key_up(key)
            return None

        if action == "hotkey":
            raw_keys = payload.get("keys")
            if not isinstance(raw_keys, list) or not 1 <= len(raw_keys) <= MAX_HOTKEY_LEN:
                raise ValidationError(
                    "INVALID_HOTKEY",
                    f"Field 'keys' must contain 1 to {MAX_HOTKEY_LEN} allowed keys.",
                )
            keys = [normalize_key(k) for k in raw_keys]
            if len(keys) == 1:
                self._backend.key_tap(keys[0])
            else:
                self._backend.hotkey(keys)
            return None

        if action == "text":
            text = payload.get("text")
            if not isinstance(text, str) or len(text) > MAX_TEXT_LENGTH:
                raise ValidationError(
                    "INVALID_TEXT",
                    f"Field 'text' must be a string <= {MAX_TEXT_LENGTH} characters.",
                )
            if text:
                self._backend.type_text(text)
            return None

        raise ValidationError("UNKNOWN_KEYBOARD_ACTION", f"Unsupported keyboard action: {action!r}")

    def release_all(self, reason: str = "") -> None:
        """Emergency release all held keys and modifiers."""
        for key in list(self._held_keys):
            try:
                self._backend.key_up(key)
            except Exception:
                pass
        self._held_keys.clear()


def normalize_key(raw: object) -> str:
    if not isinstance(raw, str):
        raise ValidationError("INVALID_KEY", "Key name must be a string.")
    key = raw.strip().lower()
    key = KEY_ALIASES.get(key, key)
    if key not in ALLOWED_KEYS:
        raise ValidationError("UNSUPPORTED_KEY", f"Unsupported or disallowed key: {raw!r}")
    return key


def normalize_modifier(raw: object) -> str:
    key = normalize_key(raw)
    if key not in MODIFIER_KEYS:
        raise ValidationError("INVALID_MODIFIER", f"Not a valid modifier key: {raw!r}")
    return key
