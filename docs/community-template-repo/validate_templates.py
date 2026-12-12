#!/usr/bin/env python3
import json
import sys

def inspect_items(items, path="root"):
    errors = []
    for i, item in enumerate(items):
        p = f"{path}[{i}]({item.get('title', '?')})"
        action = item.get("action", {})
        if "runShellCommand" in action:
            errors.append(f"SECURITY BLOCK: {p} contains runShellCommand (disallowed in public community index)")
        if "submenu" in action:
            sub_items = action["submenu"].get("items", [])
            errors.extend(inspect_items(sub_items, p))
        if "macro" in action:
            for j, step in enumerate(action["macro"].get("steps", [])):
                if "runShellCommand" in step.get("action", {}):
                    errors.append(f"SECURITY BLOCK: {p}.macro[{j}] contains runShellCommand")
    return errors

def main():
    index_path = sys.argv[1] if len(sys.argv) > 1 else "index.json"
    with open(index_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    assert isinstance(data.get("schemaVersion"), int), "Missing integer schemaVersion"
    assert isinstance(data.get("templates"), list) and len(data["templates"]) > 0, "templates must be non-empty list"

    all_errors = []
    seen_ids = set()
    for tpl in data["templates"]:
        tid = tpl.get("id")
        if not tid or tid in seen_ids:
            all_errors.append(f"Invalid or duplicate template id: {tid}")
        seen_ids.add(tid)
        profile = tpl.get("profile", {})
        items = profile.get("items", [])
        if not (2 <= len(items) <= 12):
            all_errors.append(f"Template {tid} must have 2..12 root slices (found {len(items)})")
        all_errors.extend(inspect_items(items, tid))

    if all_errors:
        print("❌ Validation failed:")
        for e in all_errors:
            print("  -", e)
        sys.exit(1)

    print(f"✅ Validated {len(data['templates'])} community templates successfully (0 security issues).")

if __name__ == "__main__":
    main()
