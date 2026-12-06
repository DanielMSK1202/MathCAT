"""CI-only plugin that tests the real MathCAT provider inside portable NVDA."""

from collections import deque
import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import struct
import sys
import traceback

import api
import globalPluginHandler
import globalVars
import mathPres
from speech.extensions import pre_speech
import wx


speech_history = deque(maxlen=30)
last_state = None


def record_speech(speechSequence):
    text = " ".join(t.strip() for t in speechSequence if isinstance(t, str) and t.strip())
    if text:
        speech_history.append(text)


def observe_browser():
    global last_state
    focus = api.getFocusObject()
    interactive = type(focus).__module__ == "globalPlugins.MathCAT.MathCAT"
    state = {
        "app": getattr(focus.appModule, "appName", ""),
        "role": focus.role.name,
        "name": focus.name,
        "interaction": interactive,
        "speech": list(speech_history),
    }
    if interactive:
        from globalPlugins.MathCAT._libmathcat_loader import libmathcat

        try:
            state["node"] = libmathcat.GetNavigationMathMLId()[0]
        except OSError:
            state["node"] = ""
    if state != last_state:
        path = Path(globalVars.appArgs.configPath) / "uzbek-browser.json"
        path.write_text(json.dumps(state, ensure_ascii=False), encoding="utf-8")
        last_state = state
    wx.CallLater(250, observe_browser)


def get_windows_architectures():
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.GetCurrentProcess.restype = wintypes.HANDLE
    kernel.IsWow64Process2.argtypes = (
        wintypes.HANDLE, ctypes.POINTER(wintypes.USHORT), ctypes.POINTER(wintypes.USHORT)
    )
    kernel.IsWow64Process2.restype = wintypes.BOOL
    process, host = wintypes.USHORT(), wintypes.USHORT()
    if not kernel.IsWow64Process2(kernel.GetCurrentProcess(), ctypes.byref(process), ctypes.byref(host)):
        raise ctypes.WinError(ctypes.get_last_error())
    names = {0xAA64: "ARM64", 0x8664: "AMD64"}
    return f"0x{process.value:04X}", names[host.value]


def get_pe_machine(path):
    with Path(path).open("rb") as image:
        if image.read(2) != b"MZ":
            raise ValueError(f"No DOS header in {path}")
        image.seek(0x3C)
        image.seek(struct.unpack("<I", image.read(4))[0])
        if image.read(4) != b"PE\0\0":
            raise ValueError(f"No PE signature in {path}")
        return f"0x{struct.unpack('<H', image.read(2))[0]:04X}"


def check_provider():
    out = Path(globalVars.appArgs.configPath) / "uzbek-runtime.json"
    try:
        provider = mathPres.speechProvider
        assert type(provider).__module__ == "globalPlugins.MathCAT.MathCAT", type(provider)
        assert mathPres.interactionProvider is provider
        from globalPlugins.MathCAT._libmathcat_loader import libmathcat

        assert libmathcat.GetSupportedSpeechStyles("uz") == ["SimpleSpeak"]
        libmathcat.SetPreference("Language", "uz")
        libmathcat.SetPreference("SpeechStyle", "SimpleSpeak")
        tokens = provider.getSpeechForMathMl(
            "<math><mfrac id='fraction'><mn id='numerator'>2</mn>"
            "<mn id='denominator'>3</mn></mfrac></math>"
        )
        speech = " ".join(v for v in tokens if isinstance(v, str))
        assert "uchdan ikki" in " ".join(speech.split()), speech
        numerator = libmathcat.DoNavigateCommand("MoveStart")
        assert libmathcat.GetNavigationMathMLId()[0] == "numerator"
        denominator = libmathcat.DoNavigateCommand("MoveNext")
        assert libmathcat.GetNavigationMathMLId()[0] == "denominator"
        assert "ikki" in numerator and "uch" in denominator, (numerator, denominator)
        libmathcat.DoNavigateCommand("Exit")
        process_machine, host_arch = get_windows_architectures()
        result = {
            "passed": True,
            "wow64ProcessMachine": process_machine,
            "nvdaExecutableMachine": get_pe_machine(sys.executable),
            "bindingMachine": get_pe_machine(libmathcat.__file__),
            "nativeArchitecture": os.environ.get("PROCESSOR_ARCHITEW6432") or process_arch,
            "provider": type(provider).__module__,
            "speech": speech,
            "numerator": numerator,
            "denominator": denominator,
        }
    except Exception:
        result = {"passed": False, "error": traceback.format_exc()}
    out.write_text(json.dumps(result, ensure_ascii=False), encoding="utf-8")


class GlobalPlugin(globalPluginHandler.GlobalPlugin):
    def __init__(self):
        super().__init__()
        wx.CallAfter(check_provider)
        if os.environ.get("MATHCAT_BROWSER_CHECK"):
            pre_speech.register(record_speech)
            wx.CallAfter(observe_browser)
