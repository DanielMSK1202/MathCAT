"""CI-only plugin that tests the real MathCAT provider inside portable NVDA."""

from collections import deque
import json
import os
from pathlib import Path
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
        result = {
            "passed": True,
            "processArchitecture": os.environ.get("PROCESSOR_ARCHITECTURE"),
            "nativeArchitecture": os.environ.get("PROCESSOR_ARCHITEW6432") or os.environ.get("PROCESSOR_ARCHITECTURE"),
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
