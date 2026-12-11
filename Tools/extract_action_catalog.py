#!/usr/bin/env python3
# ===================================
# Action Catalog Extractor
# v0.0.4 BUILD 2026-12-10 15:10
# Reads App Intents metadata (extract.actionsdata) from installed Mac apps and cross-checks it against Shortcuts' ToolKit database, then writes one catalog JSON of third-party actions (identifier, parameter keys, titles, optional flags, types, enum cases).
# dev by @dastefster 🍒🔨
# ===================================

import argparse
import glob
import json
import os
import plistlib
import sqlite3
import sys
from datetime import datetime, timezone


# ===================================
# CONSTANTS
# ===================================

VERSION = "v0.0.4"
CATALOG_SCHEMA = 1

# ToolKit's schema version this script was written against. A different value
# means Apple changed the format, so we stop instead of emitting bad data.
EXPECTED_TOOLKIT_VERSION = 80

# Numeric type codes in extract.actionsdata, decoded by pairing ~1,000 parameters with
# the readable type names in ToolKit's ToolParameterTypes table (every code mapped to
# exactly one name). Codes not seen yet are left as "unknown(N)" instead of guessed.
PRIMITIVE_TYPES = {
    0: "string",
    1: "bool",
    2: "int",
    7: "number",
    8: "date",
    9: "dateComponents",
    10: "placemark",
    11: "url",
    12: "attributedString",
}
FOUNDATION_TYPES = {0: "recurrenceRule"}
INTENTS_TYPES = {12: "file"}
SEARCH_CRITERIA_TYPES = {0: "string"}

# Parameters Apple adds to some actions itself ("Show When Run", focus filter fields).
# They are in ToolKit but not in the app's own metadata, so they are not mismatches.
SYSTEM_KEYS = {"ShowWhenRun", "OpenWhenRun", "FocusMode", "Mode"}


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
# BUNDLE LOOKUP
# ===================================

def bundle_root_for(actionsdata_path):
    # Walk up to the nearest .app/.appex instead of assuming Contents/Resources,
    # because some apps (Catalyst-style) keep Metadata.appintents at a different depth.
    parts = actionsdata_path.split(os.sep)
    for i in range(len(parts) - 1, -1, -1):
        if parts[i].endswith(".app") or parts[i].endswith(".appex"):
            return os.sep.join(parts[: i + 1])
    return None


def read_bundle_info(bundle_root):
    # macOS bundles keep Info.plist under Contents/, flat (iOS-style) bundles at the root
    for info_path in (os.path.join(bundle_root, "Contents", "Info.plist"), os.path.join(bundle_root, "Info.plist")):
        if not os.path.exists(info_path):
            continue
        try:
            with open(info_path, "rb") as fh:
                info = plistlib.load(fh)
            return {
                "bundleIdentifier": info.get("CFBundleIdentifier"),
                "name": info.get("CFBundleDisplayName") or info.get("CFBundleName"),
            }
        except Exception as err:
            dev_log("bundle", "could not read Info.plist", {"path": info_path, "error": str(err)})
    dev_log("bundle", "no readable Info.plist", {"bundle": bundle_root})
    return {"bundleIdentifier": None, "name": None}


def top_level_app_root(bundle_root):
    # an .appex lives inside Foo.app/Contents/PlugIns/, so the app is the first .app prefix
    parts = bundle_root.split(os.sep)
    for i, part in enumerate(parts):
        if part.endswith(".app"):
            return os.sep.join(parts[: i + 1])
    return bundle_root


# ===================================
# TYPE DESCRIPTION
# ===================================

def describe_type(value_type, enums_by_id):
    # valueType is {"<kind>": {"wrapper": {...}}}; arrays nest a memberValueType.
    kind = next(iter(value_type))
    wrapper = value_type[kind].get("wrapper", {})
    result = {"kind": kind}

    if kind == "array":
        result["isArray"] = True
        inner = describe_type(wrapper.get("memberValueType", {}), enums_by_id) if wrapper.get("memberValueType") else {"kind": "unknown"}
        result["member"] = inner
        return result

    if kind in ("primitive", "foundation", "intents", "searchCriteria"):
        code = wrapper.get("typeIdentifier")
        names = {"primitive": PRIMITIVE_TYPES, "foundation": FOUNDATION_TYPES, "intents": INTENTS_TYPES, "searchCriteria": SEARCH_CRITERIA_TYPES}[kind]
        result["typeCode"] = code
        result["typeName"] = names.get(code, "unknown(" + str(code) + ")")
        if result["typeName"].startswith("unknown"):
            dev_log("type", "undecoded type code", {"kind": kind, "code": code})
    elif kind == "entity":
        result["entity"] = wrapper.get("typeName")
    elif kind == "linkEnumeration":
        enum_id = wrapper.get("identifier")
        result["enum"] = enum_id
        enum = enums_by_id.get(enum_id)
        if enum:
            result["cases"] = [
                {"id": case.get("identifier"), "title": case.get("displayRepresentation", {}).get("title", {}).get("key")}
                for case in enum.get("cases", [])
            ]
    elif kind == "measurement":
        result["unitType"] = wrapper.get("unitType")
    return result


# ===================================
# ACTIONSDATA PARSING
# ===================================

def parse_actionsdata(path):
    with open(path, "r", encoding="utf-8") as fh:
        data = json.load(fh)

    enums_by_id = {e.get("identifier"): e for e in data.get("enums", [])}
    bundle_root = bundle_root_for(path)
    bundle = read_bundle_info(bundle_root) if bundle_root else {"bundleIdentifier": None, "name": None}
    app_root = top_level_app_root(bundle_root) if bundle_root else None
    app = read_bundle_info(app_root) if app_root and app_root != bundle_root else bundle
    is_extension = bool(bundle_root and bundle_root.endswith(".appex"))

    actions = []
    for intent_id, action in data.get("actions", {}).items():
        params = []
        for p in action.get("parameters", []):
            entry = {
                "key": p.get("name"),
                "title": p.get("title", {}).get("key"),
                "description": p.get("parameterDescription", {}).get("key"),
                "optional": p.get("isOptional"),
                "type": describe_type(p.get("valueType", {"unknown": {}}), enums_by_id),
            }
            params.append(entry)

        # Identifier shape confirmed against real shortcuts: "<app bundle id>.<intent id>". An intent that lives in an extension (Actions' Intents Extension, say) still carries the APP's id on the phone, so the extension's own id is only kept for reference.
        owning_bundle = bundle["bundleIdentifier"]
        app_bundle = app["bundleIdentifier"]
        actions.append({
            "actionIdentifier": (app_bundle + "." + intent_id) if app_bundle else None,
            "intentIdentifier": intent_id,
            "bundleIdentifier": owning_bundle,
            "appBundleIdentifier": app["bundleIdentifier"],
            "appName": app["name"],
            "isExtension": is_extension,
            "title": action.get("title", {}).get("key"),
            "description": action.get("descriptionMetadata", {}).get("descriptionText", {}).get("key"),
            "openAppWhenRun": action.get("openAppWhenRun"),
            "parameters": params,
        })
    return actions


# ===================================
# DEDUPE
# ===================================

# Several extensions (widgets especially) can declare the same intent as the main app, and now that all of them share the app's id they would collide. The main app's entry wins; between two extensions, the first one in path order stays.
def dedupe_actions(actions):
    kept = {}
    dropped = 0
    for a in actions:
        key = a["actionIdentifier"]
        if key is None:
            kept[id(a)] = a
            continue
        existing = kept.get(key)
        if existing is None:
            kept[key] = a
        elif existing["isExtension"] and not a["isExtension"]:
            kept[key] = a
            dropped += 1
        else:
            dropped += 1
    dev_log("dedupe", "collapsed duplicate identifiers", {"dropped": dropped, "kept": len(kept)})
    return list(kept.values())


# ===================================
# TOOLKIT DATABASE CROSS-CHECK
# ===================================

def open_toolkit(toolkit_dir):
    candidates = sorted(glob.glob(os.path.join(toolkit_dir, "Tools-prod.v*.sqlite")))
    if not candidates:
        raise SystemExit("No Tools-prod.v*.sqlite found in " + toolkit_dir)
    db_path = candidates[-1]
    conn = sqlite3.connect("file:" + db_path + "?mode=ro", uri=True)
    version = conn.execute("pragma user_version").fetchone()[0]
    if version != EXPECTED_TOOLKIT_VERSION:
        raise SystemExit("ToolKit schema is v" + str(version) + ", this script expects v" + str(EXPECTED_TOOLKIT_VERSION) + ". Refusing to guess.")
    return conn, db_path, version


def toolkit_param_keys(conn):
    # intent identifier -> one parameter-key set PER TOOL. Different apps can ship the
    # same intent name (e.g. PickColorIntent), so merging them into one set made
    # correct entries look like mismatches.
    per_tool = {}
    for tool_id, key in conn.execute("select toolId, key from Parameters"):
        per_tool.setdefault(tool_id, set()).add(key)
    tools = {}
    for ident, tool_id in conn.execute("select identifier, toolId from LinkActionIdentifiers"):
        tools.setdefault(ident, []).append(per_tool.get(tool_id, set()))
    return tools


def cross_check(actions, tools):
    stats = {"match": 0, "matchPlusSystemKeys": 0, "mismatch": 0, "notInToolKit": 0}
    mismatches = []
    for a in actions:
        candidates = tools.get(a["intentIdentifier"])
        if candidates is None:
            stats["notInToolKit"] += 1
            a["toolkitCheck"] = "absent"
            continue
        file_keys = set(p["key"] for p in a["parameters"])
        if any(file_keys == c for c in candidates):
            stats["match"] += 1
            a["toolkitCheck"] = "match"
        elif any(file_keys <= c and (c - file_keys) <= SYSTEM_KEYS for c in candidates):
            stats["matchPlusSystemKeys"] += 1
            a["toolkitCheck"] = "matchPlusSystemKeys"
        else:
            stats["mismatch"] += 1
            a["toolkitCheck"] = "mismatch"
            closest = min(candidates, key=lambda c: len(file_keys ^ c))
            mismatches.append({
                "action": a["actionIdentifier"],
                "onlyInFile": sorted(file_keys - closest),
                "onlyInToolKit": sorted(closest - file_keys),
            })
    return stats, mismatches


# ===================================
# MAIN
# ===================================

def main():
    parser = argparse.ArgumentParser(description="Build a third-party action catalog from App Intents metadata.")
    parser.add_argument("--apps", required=True, help="folder to scan, e.g. /Applications")
    parser.add_argument("--toolkit", help="ToolKit folder (enables the cross-check)")
    parser.add_argument("--out", required=True, help="catalog JSON to write")
    args = parser.parse_args()

    dev_log("start", "extractor " + VERSION)

    paths = []
    for root, dirs, files in os.walk(args.apps):
        if "extract.actionsdata" in files and root.endswith("Metadata.appintents"):
            paths.append(os.path.join(root, "extract.actionsdata"))
    dev_log("scan", "found metadata files", {"count": len(paths)})

    actions = []
    unreadable = []
    for path in sorted(paths):
        try:
            actions.extend(parse_actionsdata(path))
        except Exception as err:
            unreadable.append({"path": path, "error": str(err)})
            dev_log("parse", "failed to parse", {"path": path, "error": str(err)})

    actions = dedupe_actions(actions)

    check = None
    toolkit_info = None
    if args.toolkit:
        conn, db_path, version = open_toolkit(args.toolkit)
        stats, mismatches = cross_check(actions, toolkit_param_keys(conn))
        check = {"stats": stats, "mismatches": mismatches}
        toolkit_info = {"file": os.path.basename(db_path), "schemaVersion": version}
        dev_log("check", "cross-check complete", stats)

    catalog = {
        "catalogSchema": CATALOG_SCHEMA,
        "generator": "extract_action_catalog.py " + VERSION,
        "generatedAt": datetime.now(timezone.utc).isoformat(),
        "toolkit": toolkit_info,
        "crossCheck": check,
        "unreadable": unreadable,
        "actionCount": len(actions),
        "actions": actions,
    }
    with open(args.out, "w", encoding="utf-8") as fh:
        json.dump(catalog, fh, indent=1, ensure_ascii=False)
    dev_log("done", "wrote catalog", {"out": args.out, "actions": len(actions)})


if __name__ == "__main__":
    main()
