import pathlib
import re
import subprocess
import sys

static = "--static" in sys.argv
arguments = [argument for argument in sys.argv[1:] if argument != "--static"]
if len(arguments) != 2:
    raise SystemExit("usage: verify_exports.py HEADER LIBRARY [--static]")

header = pathlib.Path(arguments[0]).read_text()
library = pathlib.Path(arguments[1])
declared = set(re.findall(r"KINEMIUM_API[^;]*?\b(Kinemium_[A-Za-z0-9_]+)\s*\(", header, re.S))
if not declared:
    raise SystemExit("No Kinemium API declarations found")

if sys.platform == "darwin":
    command = ["nm", "-gU", str(library)]
elif static:
    command = ["nm", "-g", "--defined-only", str(library)]
else:
    command = ["nm", "-D", "--defined-only", str(library)]

symbols = subprocess.check_output(command, text=True)
exported = set()
for line in symbols.splitlines():
    name = line.split()[-1] if line.split() else ""
    if name.startswith("_Kinemium_"):
        name = name[1:]
    if name.startswith("Kinemium_"):
        exported.add(name)

missing = declared - exported
if missing:
    raise SystemExit("Missing exported symbols: " + ", ".join(sorted(missing)))
kind = "static archive" if static else "shared library"
print(f"PASS SDK export audit: {len(declared)} declarations found in {kind}")
