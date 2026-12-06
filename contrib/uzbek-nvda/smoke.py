"""Check the Python extension, packaged Uzbek rules and an endpoint read."""
from pathlib import Path
import importlib.util
import os
import sys

os.environ["MATHCAT_IGNORE_USER_PREFS"] = "1"
binary, rules = (Path(argument).resolve() for argument in sys.argv[1:])
spec = importlib.util.spec_from_file_location("libmathcat_py", binary)
mathcat = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mathcat)
mathcat.SetRulesDir(str(rules))
assert mathcat.GetVersion() == "0.7.15-alpha.1", mathcat.GetVersion()
mathcat.SetPreference("Language", "uz")
assert mathcat.GetSupportedSpeechStyles("uz") == ["SimpleSpeak"]
mathcat.SetPreference("SpeechStyle", "SimpleSpeak")
mathcat.SetPreference("TTS", "None")
mathcat.SetMathML("<math><mfrac><mn>1</mn><mn>2</mn></mfrac></math>")
assert mathcat.GetSpokenText() == "ikkidan bir"
mathcat.SetMathML("<math><mn id='first'>7</mn><mo>+</mo><mn>2</mn></math>")
assert "yetti" in mathcat.DoNavigateCommand("ReadStart")
mathcat.DoNavigateCommand("Exit")
print("Uzbek extension, packaged rules, endpoint read and exit passed.")
