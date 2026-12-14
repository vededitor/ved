#!/usr/bin/env python3
"""Audit the second ten-source batch after rank 150 against the pinned Rust."""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
import textwrap

from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
MODULES = {
    158: "copilotchat", 164: "threadsarchive", 169: "inlineprompt",
    171: "selectionscollection", 172: "pullexamples", 180: "noderuntime",
    183: "copilotclient", 188: "titlebar", 194: "nativeviews", 195: "cosmictext",
}


def audit(source_root: Path, chosen: set[str]) -> dict:
    ranked = {
        int(rank): path for rank, path in re.findall(
            r"^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$",
            (ROOT / 'translations/rankings/top200.txt').read_text(), re.M,
        )
    }
    results = []
    for rank, module in MODULES.items():
        if chosen and module not in chosen:
            continue
        spec = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
        assert spec["rank"] == rank and rank > 150, module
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
            for fn in actual["functions"] if not fn["test_only"]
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
        if module == "pullexamples":
            rust = raw.decode()
            assert len(spec["sql_statements"]) == 6
            for kind, sql_record in spec["sql_statements"].items():
                start = rust.index(f"pub async fn fetch_{kind}_examples_after")
                match = re.search(r'let statement = indoc! \{r#"(.*?)"#\};', rust[start:], re.S)
                expected_sql = textwrap.dedent(match[1]).lstrip("\n")
                actual_sql = (repo_path(ROOT, sql_record["file"])).read_text()
                assert actual_sql == expected_sql, (module, "SQL changed", kind)
                assert hashlib.sha256(actual_sql.encode()).hexdigest() == sql_record["sha256"]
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
