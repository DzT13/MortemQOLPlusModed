"""Create a fresh development mod directory with exactly one replay entry point."""
import argparse
import shutil
import hashlib
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("suite", choices=["regression", "parity", "polychrome_probe", "overnight", "focused", "soak"])
parser.add_argument("destination", type=Path, help="New directory in an isolated Mods folder")
parser.add_argument("--dll", type=Path, default=root/"engine/target/release/mortemqol_engine.dll")
args = parser.parse_args()
dst = args.destination
if not args.dll.is_file():
    parser.error("Build the release DLL first or pass --dll")
name = "autoplay" if args.suite == "soak" else "autoplay_" + args.suite
runner = root/"tests/ingame"/(name+".lua")
if not runner.is_file() or dst.exists():
    parser.error("Runner missing or output directory already exists")
dst.mkdir(parents=True)
for folder in ["src", "assets", "tests/ingame"]:
    shutil.copytree(root/folder, dst/folder)
for file in ["MortemQOL.json", "config.lua", "icon.png", "LICENSE", "manifest.json"]:
    shutil.copy2(root/file, dst/file)
(dst/"native/windows").mkdir(parents=True)
shutil.copy2(args.dll, dst/"native/windows/mortemqol_engine.dll")
    sha = "unknown"
    if shutil.which("git"):
        revision = subprocess.run(["git","rev-parse","HEAD"], cwd=root, capture_output=True, text=True)
        sha = revision.stdout.strip() or sha
    dll_hash = hashlib.sha256((dst/"native/windows/mortemqol_engine.dll").read_bytes()).hexdigest()
    (dst/"tests/ingame/soak_build.lua").write_text(
        f'return {{engine_commit="{sha}", dll_sha256="{dll_hash}"}}\n', encoding="ascii")
entry = (root/"MortemQOL.lua").read_bytes()
(dst/"MortemQOL.lua").write_bytes(entry + b"\n\ndo\n" + runner.read_bytes() + b"\nend\n")
print("Development replay only. Use a disposable save and profile 3.", dst)
entry = (root/"MortemQOL.lua").read_bytes()
(dst/"MortemQOL.lua").write_bytes(entry + b"\n\ndo\n" + runner.read_bytes() + b"\nend\n")
print("Development replay only. Use a disposable save and profile 3.", dst)
