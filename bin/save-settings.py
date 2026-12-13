#!/usr/bin/env python3
import json
import os
import sys
import tempfile

SHELL_JSON = os.path.expanduser("~/.config/omarchy/shell.json")
PLUGIN_ID = "victorarocha.super-backslash"


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: save-settings.py <json>", file=sys.stderr)
        return 1

    try:
        incoming = json.loads(sys.argv[1])
        if not isinstance(incoming, dict):
            raise ValueError("Settings payload must be a JSON object")
    except Exception as exc:
        print(f"Invalid settings JSON: {exc}", file=sys.stderr)
        return 1

    try:
        with open(SHELL_JSON, "r", encoding="utf-8") as f:
            data = json.load(f)
    except FileNotFoundError:
        data = {"version": 1, "plugins": []}

    plugins = data.setdefault("plugins", [])
    if not isinstance(plugins, list):
        plugins = []
        data["plugins"] = plugins

    entry = None
    for item in plugins:
        if isinstance(item, dict) and item.get("id") == PLUGIN_ID:
            entry = item
            break

    if entry is None:
        entry = {"id": PLUGIN_ID}
        plugins.append(entry)

    for key in (
        "translateFrom",
        "translateTo",
        "translateFromLanguages",
        "translateToLanguages",
        "translateProvider",
        "translateApiKey",
        "googleTranslateApiKey",
        "deeplApiKey",
        "ittPrompt",
    ):
        if key in incoming:
            entry[key] = incoming[key]

    parent = os.path.dirname(SHELL_JSON)
    os.makedirs(parent, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(dir=parent, prefix="shell.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
            f.write("\n")
        os.replace(tmp_path, SHELL_JSON)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
