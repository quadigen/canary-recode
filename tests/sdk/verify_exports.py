import pathlib
import re
import shutil
import subprocess
import sys

static = "--static" in sys.argv
engine = "--engine" in sys.argv
arguments = [argument for argument in sys.argv[1:] if argument not in ("--static", "--engine")]
if len(arguments) != 2:
    raise SystemExit("usage: verify_exports.py HEADER LIBRARY [--static | --engine]")

header_path = pathlib.Path(arguments[0])
header = header_path.read_text(encoding="utf-8")
language_header = header_path.with_name("kinemium_language.h")
if language_header.is_file():
    header += language_header.read_text(encoding="utf-8")
library = pathlib.Path(arguments[1])
declared = set(re.findall(r"KINEMIUM_API[^;]*?\b(Kinemium_[A-Za-z0-9_]+)\s*\(", header, re.S))
if not declared:
    raise SystemExit("No Kinemium API declarations found")

if engine:
    sources = pathlib.Path(__file__).resolve().parents[2] / "src/shared_library"
    for source in sources.glob("*.odin"):
        declared -= set(re.findall(r"(?m)^\s*(Kinemium_\w+) ::", source.read_text(encoding="utf-8")))

if sys.platform == "win32" and not static:
    readobj = shutil.which("llvm-readobj")
    dumpbin = shutil.which("dumpbin")
    if readobj:
        command = [readobj, "--coff-exports", str(library)]
        symbols = subprocess.check_output(command, text=True)
        exported = set(re.findall(r"(?m)^\s*Name:\s*(Kinemium_[A-Za-z0-9_]+)\s*$", symbols))
    elif dumpbin:
        command = [dumpbin, "/exports", str(library)]
        symbols = subprocess.check_output(command, text=True)
        exported = set(re.findall(r"(?m)^\s*\d+\s+[0-9A-Fa-f]+\s+[0-9A-Fa-f]+\s+(Kinemium_[A-Za-z0-9_]+)\s*$", symbols))
    else:
        raise SystemExit("Windows export verification requires llvm-readobj or dumpbin")
else:
    if sys.platform == "darwin":
        nm = shutil.which("nm")
        command = [nm or "nm", "-gU", str(library)]
    else:
        nm = shutil.which("llvm-nm") or shutil.which("nm")
        if not nm:
            raise SystemExit("Export verification requires llvm-nm or nm")
        if sys.platform == "win32":
            command = [nm, "-g", "--defined-only", str(library)]
        elif static:
            command = [nm, "-g", "--defined-only", str(library)]
        else:
            command = [nm, "-D", "-g", "--defined-only", str(library)]

    symbols = subprocess.check_output(command, text=True)
    exported = set()
    for line in symbols.splitlines():
        name = line.split()[-1] if line.split() else ""
        name = name.lstrip("_")
        if name.startswith("Kinemium_"):
            exported.add(name)

missing = declared - exported
if missing:
    raise SystemExit("Missing exported symbols: " + ", ".join(sorted(missing)))
kind = "engine executable" if engine else "static archive" if static else "shared library"
print(f"PASS SDK export audit: {len(declared)} declarations found in {kind}")
