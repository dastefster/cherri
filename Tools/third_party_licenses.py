# ===================================
# Third-Party Licenses
# v0.0.1 BUILD 2027-01-01 06:36
# Collects the license of every Go library compiled into Cherri.xcframework, and writes the list the app shows under Settings > Licenses. Run it after build.sh whenever the libraries change.
# dev by @dastefster 🍒🔨
# ===================================

import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIBRARY = ROOT / "build" / "cherrilib"
OUTPUT = ROOT / "CherriApp" / "CherriApp" / "ThirdPartyLicenses.json"

# ===================================
# GO
# ===================================


def go(*arguments):
    # Asks for the iPhone's list, because some libraries are only used on a Mac.
    settings = {**os.environ, "GOOS": "ios", "GOARCH": "arm64", "CGO_ENABLED": "1"}
    return subprocess.run(["go", *arguments], cwd=LIBRARY, env=settings, capture_output=True, text=True, check=True).stdout


def modules():
    found = {}
    # bind.sh adds gomobile after the checksums were written, so Go has to be allowed to fill in the missing ones.
    template = "{{with .Module}}{{if not .Main}}{{.Path}}\t{{.Dir}}{{end}}{{end}}"
    for line in go("list", "-mod=mod", "-deps", "-f", template, "./bind").splitlines():
        if "\t" in line:
            name, folder = line.split("\t")
            found[name] = Path(folder)

    # gomobile's own bridge code ends up in the framework too, without being in the list above.
    mobile = go("list", "-mod=mod", "-m", "-f", "{{.Dir}}", "golang.org/x/mobile").strip()
    found["golang.org/x/mobile"] = Path(mobile)
    found["Go"] = Path(go("env", "GOROOT").strip())
    return found


# ===================================
# LICENSE TEXT
# ===================================


def texts(folder):
    wanted = re.compile(r"^(licen[sc]e|copying|notice)", re.IGNORECASE)
    files = sorted(path for path in folder.iterdir() if path.is_file() and wanted.match(path.name))
    # Homebrew keeps Go's license one folder up.
    if not files and folder.name == "libexec":
        files = sorted(path for path in folder.parent.iterdir() if path.is_file() and wanted.match(path.name))
    return [path.read_text(encoding="utf-8", errors="replace").strip() for path in files]


# ===================================
# RUN
# ===================================

entries = []
for name, folder in sorted(modules().items(), key=lambda item: item[0].lower()):
    found = texts(folder)
    if not found:
        raise SystemExit(f"No license file found for {name}")
    entries.append({"name": name, "text": "\n\n".join(found)})

content = json.dumps(entries, ensure_ascii=False, indent=1) + "\n"
OUTPUT.write_text(content, encoding="utf-8")
print(f"{len(entries)} libraries, {len(content) // 1024} KB")
