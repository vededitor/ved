#!/usr/bin/env python3
"""Audit the first top400 ownership batch against every pinned production function and comment."""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re

from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
MODULES = {201: 'linuxsandbox', 202: 'predictioncli', 203: 'uiscrollbar', 204: 'acpconnection', 205: 'devcontainerclient', 206: 'vimsearch', 207: 'openairesponses', 208: 'threadworktreearchive', 209: 'commandpalette', 210: 'workspacedock'}


def standalone_test(lines: list[str], source_line: int) -> bool:
    # source_inventory excludes cfg(test) modules; also exclude standalone tests.
    # Only an actual immediately preceding test attribute qualifies here.
    index = source_line - 2
    while index >= 0 and not lines[index].strip():
        index -= 1
    while index >= 0 and lines[index].strip().startswith('#['):
        if lines[index].strip() == '#[test]':
            return True
        index -= 1
    return False


def audit(source_root: Path, chosen: set[str]) -> dict:
    ranked = {
        int(rank): path for rank, path in re.findall(
            r"^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$",
            (ROOT / 'translations/rankings/top400.txt').read_text(), re.M,
        )
    }
    results = []
    for rank, module in MODULES.items():
        if chosen and module not in chosen:
            continue
        spec = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
        assert spec["rank"] == rank and rank >= 150, module
        assert spec["source_path"] == ranked[rank], module
        assert spec["source_revision"] == REVISION, module
        source = source_root / spec["source_path"]
        raw = source.read_bytes()
        blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        assert blob == spec["source_blob"], (module, "source identity")
        actual = inventory(source, True, True, True, True)
        ranges = spec["production_ranges"]
        selected = {line for first, last in ranges for line in range(first, last + 1)}
        expected = {
            (fn["source_line"], fn["rust_name"])
            for fn in actual["functions"]
            if not fn["test_only"] and not standalone_test(raw.decode().splitlines(), fn["source_line"])
        }
        entries = spec["functions"]
        mapped = {(entry["source_line"], entry["rust"]) for entry in entries}
        assert len(mapped) == len(entries), (module, "duplicate mapping")
        assert mapped == expected, (module, "function coverage", expected - mapped, mapped - expected)
        for entry in entries:
            assert entry["source_line"] in selected, (module, "function omitted from ranges", entry)
            for target in [entry, *entry.get("additional_targets", [])]:
                assert not target["file"].endswith("_test.v"), (module, "test-only target")
                code = (repo_path(ROOT, target["file"])).read_text()
                for symbol in target["symbols"]:
                    pattern = r"\bfn\s+(?:\([^)]*\)\s*)?" + re.escape(symbol) + r"(?:\[|\s*\()"
                    assert re.search(pattern, code), (module, "missing V symbol", symbol)
        # source_inventory lexes Rust strings, raw strings, chars, and nested
        # block comments. A URL in a string is not a source comment.
        comments = {
            (c["line"], c["text"]) for c in actual["comments"] if c["line"] in selected
        }
        recorded = {(c["source_line"], c["text"]) for c in spec["comments"]}
        assert recorded == comments, (module, "comment ledger mismatch", comments - recorded, recorded - comments)
        corpus = "\n".join(
            p.read_text() for p in sorted((repo_path(ROOT, module)).glob("*.v"))
            if not p.name.endswith("_test.v")
        )
        for line, comment in comments:
            for text in comment.splitlines():
                assert text.strip() in corpus, (module, "missing translated comment", line, text)
        results.append({
            "rank": rank, "module": module, "source_path": spec["source_path"],
            "source_blob": blob, "production_functions": len(entries),
            "production_comment_tokens": len(comments),
            "production_comment_lines": sum(len(text.splitlines()) for _, text in comments),
            "passed": True,
        })
    assert results, "No modules selected"
    return {
        "source_revision": REVISION, "modules": results,
        "production_functions": sum(row["production_functions"] for row in results),
        "production_comment_tokens": sum(row["production_comment_tokens"] for row in results),
        "production_comment_lines": sum(row["production_comment_lines"] for row in results),
        "passed": True,
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_root", type=Path)
    parser.add_argument("--module", action="append", default=[])
    args = parser.parse_args()
    print(json.dumps(audit(args.source_root, set(args.module)), indent=2))
