"""Check that SCons included the exact extension and Uzbek speech rules just smoke-tested."""

from pathlib import Path
import sys
from zipfile import ZipFile

addon, extension, rules = (Path(argument).resolve() for argument in sys.argv[1:])
plugin = "globalPlugins/MathCAT"
with ZipFile(addon) as archive:
    assert archive.testzip() is None
    assert archive.read(f"{plugin}/{extension.name}") == extension.read_bytes()
    uzbek_rules = rules / "Languages" / "uz"
    assert (uzbek_rules / "SimpleSpeak_Rules.yaml").exists()
    for path in uzbek_rules.rglob("*.yaml"):
        assert archive.read(f"{plugin}/Rules/{path.relative_to(rules).as_posix()}") == path.read_bytes()
    assert "version = 0.7.15-uz." in archive.read("manifest.ini").decode("utf-8-sig")
print("Add-on includes the smoke-tested extension and every bundled Uzbek YAML file.")
