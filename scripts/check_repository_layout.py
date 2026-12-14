#!/usr/bin/env python3
"""Check the tracked repository structure and V imports."""

import re
import subprocess
import sys
from pathlib import Path

from repository_layout import ROOT, read_layout

ROOT_DIRECTORIES = {
    ".github", "LICENSES", "assets", "cmd", "docs", "examples", "modules",
    "packaging", "scripts", "tests", "tooling", "translations",
}
IMPORT = re.compile(rb"(?m)^[ \t]*import[ \t]+([\w.]+)\b")
V_SOURCE = (".v", ".v.txt", ".vv")


def main():
    paths = subprocess.check_output(
        ["git", "-C", str(ROOT), "ls-files", "-z", "--cached", "--others", "--exclude-standard"]
    ).decode().split("\0")
    files = {name for name in paths if name and (ROOT / name).is_file()}
    directories = {name.partition("/")[0] for name in files if "/" in name}
    layout = read_layout()
    errors = []
    extra = directories - ROOT_DIRECTORIES
    if extra:
        errors.append(f"unexpected root directories: {', '.join(sorted(extra))}")

    for field in ("modules", "directories", "files"):
        records = layout[field]
        if len(set(records.values())) != len(records):
            errors.append(f"duplicate destinations in {field}")
        for previous, current in records.items():
            path = ROOT / current
            valid = path.is_file() if field == "files" else path.is_dir()
            if not valid:
                errors.append(f"missing relocation destination for {previous}: {current}")

    stale_imports = layout["modules"].keys()
    for name in sorted(files):
        if not name.endswith(V_SOURCE) or name.startswith("translations/"):
            continue
        if Path(name).parts[0] not in {"cmd", "examples", "modules", "tests", "tooling"}:
            errors.append(f"V source outside its designated tree: {name}")
        for match in IMPORT.finditer((ROOT / name).read_bytes()):
            imported = match[1].decode()
            if imported in stale_imports:
                errors.append(f"{name}: flat repository import {imported}")
            elif imported.startswith(("modules.", "tooling.")):
                directory = ROOT.joinpath(*imported.split("."))
                if not directory.is_dir():
                    errors.append(f"{name}: repository import has no directory: {imported}")

    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"{len(directories)} tracked root directories and {len(layout['modules'])} relocated V modules")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
