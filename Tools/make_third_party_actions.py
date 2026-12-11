#!/usr/bin/env python3
# ===================================
# Third-Party Actions Slimmer
# v0.0.1 BUILD 2026-12-10 15:24
# Shrinks the full action catalog (extract_action_catalog.py) into the small ThirdPartyActions.json the app ships, so the importer can name the app behind an action it doesn't support.
# dev by @dastefster 🍒🔨
# ===================================

import argparse
import json
import re
import sys


# ===================================
# CONSTANTS
# ===================================

VERSION = "v0.0.1"
CATALOG_SCHEMA = 1


# ===================================
# DEV LOG
# ===================================

DEV_LOG = []

def dev_log(tag, message, data=None):
    entry = {"tag": tag, "message": message}
    if data is not None:
        entry["data"] = data
    DEV_LOG.append(entry)
    print("[" + tag + "] " + message + (" " + json.dumps(data, default=str) if data is not None else ""), file=sys.stderr)


# ===================================
# ROW BUILDING
# ===================================

def has_entity(value_type):
    # An entity picker (or a list of them) is what the importer's tip about "re-pick your choices" is for.
    if not isinstance(value_type, dict):
        return False
    kind = value_type.get("kind")
    if kind == "entity":
        return True
    if kind == "array":
        return has_entity(value_type.get("member"))
    return False


def fallback_title(intent_id):
    # Some intents ship with no title at all. A readable name from the intent id beats an empty row, which once made the app drop the whole catalog.
    name = re.sub(r"(App)?Intent$", "", intent_id)
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])", " ", name)


def build_rows(catalog):
    rows = {}
    for a in catalog["actions"]:
        key = a["actionIdentifier"]
        if not key:
            continue
        title = a.get("title") or fallback_title(a["intentIdentifier"])
        entity = int(any(has_entity(p["type"]) for p in a["parameters"]))
        # The app's id, never an extension's: the importer compares it to the Actions app's id for the "Open Actions" button.
        # A few apps have no display name in their Info.plist, so the bundle id stands in (as the first catalog did).
        rows[key] = [a["appName"] or a["appBundleIdentifier"], title, entity, a["appBundleIdentifier"]]
    return rows


# ===================================
# MAIN
# ===================================

def main():
    parser = argparse.ArgumentParser(description="Build the slim ThirdPartyActions.json from the full action catalog.")
    parser.add_argument("--catalog", required=True, help="full catalog JSON from extract_action_catalog.py")
    parser.add_argument("--out", required=True, help="slim JSON to write")
    args = parser.parse_args()

    dev_log("start", "slimmer " + VERSION)
    with open(args.catalog, "r", encoding="utf-8") as fh:
        catalog = json.load(fh)
    if catalog.get("catalogSchema") != CATALOG_SCHEMA:
        raise SystemExit("Catalog schema is " + str(catalog.get("catalogSchema")) + ", this script expects " + str(CATALOG_SCHEMA) + ". Refusing to guess.")

    rows = build_rows(catalog)
    # Compact and sorted so a regenerated file only differs where the catalog did.
    with open(args.out, "w", encoding="utf-8") as fh:
        fh.write(json.dumps(rows, separators=(",", ":"), ensure_ascii=False, sort_keys=True))
    dev_log("done", "wrote slim catalog", {"out": args.out, "rows": len(rows)})


if __name__ == "__main__":
    main()
