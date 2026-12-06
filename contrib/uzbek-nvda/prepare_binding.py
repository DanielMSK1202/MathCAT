"""Point both MathCATForPython dependencies at an exact local MathCAT checkout."""
from pathlib import Path
import re
import sys

core, wrapper = (Path(argument).resolve() for argument in sys.argv[1:])
manifest = wrapper / "Cargo.toml"
source = manifest.read_text(encoding="utf-8")
source, count = re.subn(
    r'^mathcat\s*=\s*\{[^\n]*\}',
    lambda match: 'mathcat = { path = "../MathCAT"' +
    (', features = ["include-zip"]' if "include-zip" in match[0] else "") + ' }',
    source,
    flags=re.MULTILINE,
)
if count != 2 or (wrapper.parent / "MathCAT").resolve() != core:
    raise SystemExit("Expected two MathCAT dependencies and a sibling checkout named MathCAT")
manifest.write_text(source, encoding="utf-8")
