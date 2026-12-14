#!/usr/bin/env python3
"""Audit the ten selected, pinned source identities and function/comment maps."""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
MODULES = {
    156: "hangdetector", 159: "bracketcolorization", 167: "copilotmodel",
    177: "mermaid", 184: "chatcompletion", 186: "lspbutton",
    190: "worktreeservice", 197: "projectsettings", 198: "pendingkeystrokes",
    200: "promptformat",
}


def audit(source_root: Path) -> list[dict]:
    ranked = {
        int(rank): path
        for rank, path in re.findall(
            r"^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$",
            (ROOT / 'translations/rankings/top200.txt').read_text(), re.M,
        )
    }
    results = []
    for rank, module in MODULES.items():
        assert rank > 150
        spec = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
        assert spec.get("rank", spec.get("top200_rank")) == rank, module
        path = spec.get("source_path", spec.get("path"))
        assert path == ranked[rank], (module, path)
        assert spec.get("source_revision", spec.get("source_commit")) == REVISION, module
        raw = (source_root / path).read_bytes()
        blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        assert blob == spec.get("source_blob", spec.get("blob")), (module, "source changed")
        lines = raw.decode().splitlines()
        ranges = spec.get("production_ranges")
        if ranges is None:
            scope = spec["production_scope"]
            ranges = [[scope["first_line"], scope["last_line"]]]
        selected = {i for first, last in ranges for i in range(first, last + 1)}
        targets = spec.get("targets", spec.get("functions"))
        assert isinstance(targets, list) and targets, module
        mapped_lines = set()
        for target in targets:
            line = target.get("source_line", target.get("rust_line"))
            rust = target.get("rust", target.get("rust_function"))
            assert line in selected, (module, "function outside production scope", line)
            assert re.search(r"\bfn\s+" + re.escape(rust) + r"\b", lines[line - 1]), (module, line, rust)
            assert line not in mapped_lines, (module, "duplicate function mapping", line)
            mapped_lines.add(line)
            for destination in [target, *target.get("additional_targets", [])]:
                filename = destination.get("file", destination.get("implementation"))
                symbols = destination.get("symbols", [destination.get("v_symbol", "").split(".")[-1]])
                code = (repo_path(ROOT, filename)).read_text()
                for symbol in symbols:
                    assert re.search(r"\bfn\s*(?:\([^)]*\)\s*)?" + re.escape(symbol) + r"(?:\[|\s*\()", code), (filename, symbol)
        declared = {
            i for i in selected
            if re.match(r"\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?(?:unsafe\s+)?fn\s+\w+", lines[i - 1])
        }
        for line in declared - mapped_lines:
            # A guarded source-local test helper can sit before the trailing
            # test module. Exclude it only when its cfg attribute is visible.
            prefix = "\n".join(lines[max(0, line - 5):line - 1])
            assert "#[cfg(" in prefix and ("test" in prefix or "test-support" in prefix), (module, "unmapped production function", line)
        production = "\n".join(
            p.read_text() for p in sorted((repo_path(ROOT, module)).glob("*.v"))
            if not p.name.endswith("_test.v")
        )
        comment_spec = spec.get("comments")
        if isinstance(comment_spec, list):
            comment_lines = {c.get("source_line", c.get("line")) for c in comment_spec}
            source_comments = {i for i in selected if "//" in lines[i - 1]}
            assert comment_lines == source_comments, (module, "incomplete comment map", sorted(source_comments - comment_lines))
            for comment in comment_spec:
                line = comment.get("source_line", comment.get("line"))
                text = comment["text"]
                assert line in selected, (module, "comment outside production scope", line)
                assert text.strip() in lines[line - 1], (module, "source comment differs", line)
                assert text.strip() in production, (module, "missing comment", line, text)
            comment_count = len(comment_spec)
        else:
            # These maps carry a count and a source_comments.v ledger. Audit
            # comment content from the pinned source, including inline comments.
            comments = []
            for line in sorted(selected):
                source = lines[line - 1]
                if "//" in source:
                    text = source.split("//", 1)[1].lstrip("/!").strip()
                    comments.append(text)
                    assert text in production, (module, "missing comment", line, text)
            comment_count = len(comments)
            assert comment_count == comment_spec, (module, "comment count", comment_count, comment_spec)
        results.append({"rank": rank, "module": module, "source_path": path,
                        "source_blob": blob, "production_functions": len(targets),
                        "production_comment_lines": comment_count, "passed": True})
    return results


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_root", type=Path, help="checkout containing the pinned Rust files")
    args = parser.parse_args()
    results = audit(args.source_root)
    output = {"source_revision": REVISION, "modules": results,
              "production_functions": sum(x["production_functions"] for x in results),
              "production_comment_lines": sum(x["production_comment_lines"] for x in results)}
    print(json.dumps(output, indent=2))


if __name__ == "__main__":
    main()
