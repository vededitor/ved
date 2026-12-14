# SPDX-License-Identifier: GPL-3.0-or-later
"""TOML adapter embedded by setup.v. Requires Python 3.11 or newer."""
import json
import re
import sys
import tomllib
from pathlib import Path


def revision(doc):
    patch = doc.get("patch", {}).get("crates-io")
    if not isinstance(patch, dict):
        sys.exit("workspace Cargo.toml has no [patch.crates-io] section")
    if "webrtc-sys" not in patch:
        sys.exit("[patch.crates-io] is missing webrtc-sys")
    dep = patch["webrtc-sys"]
    if not isinstance(dep, dict):
        sys.exit("webrtc-sys patch entry is not a table")
    if not isinstance(dep.get("git"), str):
        sys.exit("webrtc-sys patch is missing a git source")
    if not isinstance(dep.get("rev"), str):
        sys.exit("webrtc-sys patch is missing a `rev`")
    return dep["rev"]


def set_env(source, doc, key, value):
    env = doc.setdefault("env", {})
    if not isinstance(env, dict) or re.search(r"(?m)^\s*env\s*=\s*\{", source):
        sys.exit("`env` entry is not a table")
    encoded = json.dumps(value, ensure_ascii=False)
    lines = source.splitlines(keepends=True)
    newline = "\r\n" if "\r\n" in source else "\n"
    section = None
    for i, line in enumerate(lines):
        if line.lstrip().startswith("["):
            if section is not None:
                break
            if re.fullmatch(r"""\s*\[\s*(?:env|"env"|'env')\s*\]\s*(?:#.*)?\s*""", line):
                section = i
        elif section is not None:
            left, sep, right = line.partition("=")
            if sep and left.strip().strip("\"'") == key:
                # Preserve comments, including when the old string contains '#'.
                suffix = ""
                for j, char in enumerate(right):
                    if char == "#":
                        try:
                            tomllib.loads(line[:len(left) + 1 + j])
                        except tomllib.TOMLDecodeError:
                            continue
                        suffix = " " + right[j:].rstrip("\r\n")
                        break
                lines[i] = left + "= " + encoded + suffix + newline
                break
    if key not in env:
        if section is None:
            source = source.rstrip("\r\n") + (newline * 2 if source else "")
            lines = [source + "[env]" + newline]
            section = 0
        if not lines[section].endswith("\n"):
            lines[section] += newline
        lines.insert(section + 1, f"{key} = {encoded}{newline}")
    updated = "".join(lines)
    env[key] = value
    if tomllib.loads(updated) != doc:
        sys.exit("cannot preserve this Cargo TOML layout")
    return updated


path = Path(sys.argv[1])
try:
    source = path.read_bytes().decode() if path.exists() or len(sys.argv) == 2 else ""
    document = tomllib.loads(source)
    if len(sys.argv) == 2:
        print(revision(document))
    else:
        result = set_env(source, document, sys.argv[2], sys.argv[3])
        if result != source:
            path.write_bytes(result.encode())
except (ValueError, OSError) as error:
    sys.exit(f"{path}: {error}")
