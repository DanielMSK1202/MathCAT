"""CI-only plugin that tests the real MathCAT provider inside portable NVDA."""

import json
from pathlib import Path
import traceback

import globalPluginHandler
import globalVars
import mathPres
import wx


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
