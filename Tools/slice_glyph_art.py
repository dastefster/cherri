import re, os, json, shutil, sys
from PIL import Image

SRC = "/tmp/shortcut-icons"
APP = os.path.expanduser("~/cherri-app/CherriApp/CherriApp")
OUT = APP + "/GlyphArt.xcassets"
CELL, COLS, ROWS = 180, 20, 36

# 1. Each glyph class carries its column as background-position-x and its row as -y.
css = open(SRC + "/shortcut-icons.css").read()
rule = re.compile(r'((?:\.g\d+::after\s*,\s*)*\.g\d+::after)\s*\{\s*background-position-([xy]):\s*([\d.]+)%', re.S)
xs, ys = {}, {}
for m in rule.finditer(css):
    target = xs if m.group(2) == "x" else ys
    for n in re.findall(r'\.g(\d+)::after', m.group(1)):
        target[int(n)] = float(m.group(3))
both = sorted(set(xs) & set(ys))
print("css glyphs: x", len(xs), "y", len(ys), "both", len(both))

# 2. Only keep glyphs the app's catalog knows about.
cat = open(APP + "/GlyphCatalog.swift").read()
catalog = {int(n): name for name, n in re.findall(r'ShortcutGlyph\(name: "(\w+)", number: (\d+),', cat)}
print("catalog glyphs", len(catalog))

sheet = Image.open(SRC + "/ios26-glyphs.png").convert("RGBA")
assert sheet.size == (CELL * COLS, CELL * ROWS), sheet.size

# 3. Slice.
if os.path.isdir(OUT):
    shutil.rmtree(OUT)
os.makedirs(OUT)
json.dump({"info": {"author": "xcode", "version": 1}}, open(OUT + "/Contents.json", "w"), indent=2)

kept, empty, missing = [], [], []
total = 0
for number, name in sorted(catalog.items()):
    if number not in xs or number not in ys:
        missing.append(name)
        continue
    col = round(xs[number] / 100 * (COLS - 1))
    row = round(ys[number] / 100 * (ROWS - 1))
    tile = sheet.crop((col * CELL, row * CELL, (col + 1) * CELL, (row + 1) * CELL))
    if tile.getchannel("A").getextrema()[1] < 10:
        empty.append(name)
        continue
    d = f"{OUT}/glyph{number}.imageset"
    os.makedirs(d)
    tile.save(f"{d}/glyph{number}.png", optimize=True)
    total += os.path.getsize(f"{d}/glyph{number}.png")
    json.dump({
        "images": [{"filename": f"glyph{number}.png", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
        "properties": {"template-rendering-intent": "template"},
    }, open(d + "/Contents.json", "w"), indent=2)
    kept.append(number)

print("kept", len(kept), "| empty cells", len(empty), empty[:12], "| not in css", len(missing), missing[:12])
print("total png bytes", total)

# 4. Index so the picker knows which glyphs have art without probing the bundle.
rows = []
line = "        "
for i, n in enumerate(kept):
    line += f"{n}, "
    if (i + 1) % 10 == 0:
        rows.append(line.rstrip()); line = "        "
if line.strip():
    rows.append(line.rstrip())
open(APP + "/GlyphArtIndex.swift", "w").write(
"""// ===================================
// Glyph Art Index
// v0.0.1 BUILD 2026-12-01 08:40
// Generated: the glyph numbers that have artwork in GlyphArt.xcassets, sliced from the iOS 26 Shortcuts glyph sheet. Do not hand-edit; regenerate with the slice script. GlyphArt.enabled is the single switch that turns the artwork off (the picker then falls back to SF Symbols and names).
// dev by @dastefster 🍒🔨
// ===================================

import UIKit

// ===================================
// SWITCH AND INDEX
// ===================================

enum GlyphArt {
    // The glyphs are Apple's artwork, shown only to represent what each icon looks like in Shortcuts. Set to false to ship without them; nothing else needs to change.
    static let enabled = true

    static func assetName(for number: Int) -> String { "glyph\\(number)" }

    static func has(_ number: Int) -> Bool { enabled && numbers.contains(number) }

    // Kept for tests, which check every listed number really has an image.
    static let numbers: Set<Int> = [
""" + "\n".join(rows) + """
    ]
}
""")
print("wrote index with", len(kept))
