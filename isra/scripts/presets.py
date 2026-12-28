#!/usr/bin/env python3
"""Helper for listing and atomically writing isra preset json files."""

import json
import os
import sys


def cmd_list(directory: str) -> None:
    os.makedirs(directory, exist_ok=True)
    out = []
    for name in os.listdir(directory):
        if not name.endswith(".json"):
            continue
        path = os.path.join(directory, name)
        if not os.path.isfile(path):
            continue
        try:
            mtime = os.stat(path).st_mtime
            with open(path, "r", encoding="utf-8") as f:
                raw = json.load(f)
        except Exception:
            continue
        wall = ""
        if isinstance(raw, dict) and raw.get("_presetVersion") == 2:
            meta = raw.get("meta")
            if isinstance(meta, dict):
                wall = meta.get("wallpaper") or ""
        out.append({
            "path": path,
            "name": name,
            "mtime": mtime,
            "raw": raw,
            "wallExists": bool(wall and os.path.exists(wall)),
        })
    out.sort(key=lambda item: item["mtime"], reverse=True)
    json.dump(out, sys.stdout)


def cmd_write(dest: str) -> None:
    data = json.loads(sys.stdin.readline())
    os.makedirs(os.path.dirname(dest) or ".", exist_ok=True)
    tmp = f"{dest}.tmp.{os.getpid()}"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.replace(tmp, dest)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(2)
    action, target = sys.argv[1], sys.argv[2]
    if action == "list":
        cmd_list(target)
    elif action == "write":
        cmd_write(target)
    else:
        sys.exit(2)
