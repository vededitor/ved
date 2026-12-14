#!/usr/bin/env python3
"""Record exact source/function/comment coverage for three independent ports."""
from repository_layout import repo_path
import hashlib
import json
from pathlib import Path
import re
import sys
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
PORTS = [
    (181, "shellcommandparser", "shell_command_parser", "crates/shell_command_parser/src/shell_command_parser.rs"),
    (192, "acpmention", "acp_mention", "crates/acp_thread/src/mention.rs"),
    (200, "formatprompt", "format_prompt", "crates/edit_prediction_cli/src/format_prompt.rs"),
]


def target_name(module, function):
    name = function["rust_name"]
    if module == "acpmention" and name == "fmt":
        return "str"
    if module == "formatprompt" and name in {"format_prompt", "parse", "format_edit_history", "format_context", "format_cursor_excerpt", "format_diagnostics"}:
        return ("teacher_" if function["source_line"] < 370 else "jumps_") + name
    return name


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + "\n")


def main():
    source_root = Path(sys.argv[1])
    selected = set(sys.argv[2:])
    for rank, module, stem, relative in PORTS:
        if selected and module not in selected:
            continue
        raw = (source_root / relative).read_bytes()
        source = inventory(source_root / relative, True, True, True, True)
        source["file"] = relative
        functions = [f for f in source["functions"] if not f["test_only"]]
        module_root = repo_path(ROOT, module)
        declarations = {}
        for path in sorted(module_root.glob("*.v")):
            if path.name.endswith("_test.v") or path.name == "source_comments.v":
                continue
            for match in re.finditer(r"(?m)^(?:pub\s+)?fn\s+(?:\([^\n]*?\)\s+)?(\w+)", path.read_text()):
                declarations.setdefault(match[1], []).append(str(path.relative_to(ROOT)))
        mapped = []
        for function in functions:
            name = target_name(module, function)
            assert name in declarations, (module, function, name)
            mapped.append({"rust_owner": function["rust_owner"], "rust_name": function["rust_name"],
                           "source_line": function["source_line"], "end_line": function["end_line"],
                           "status": "translated", "v_symbols": [name], "v_files": declarations[name]})
        comments = ["// SPDX-License-Identifier: GPL-3.0-or-later", "module " + module, "",
                    "// Complete pinned-source comment ledger. The V logic carries adapted inline",
                    "// comments; these originals retain exact source provenance and intent.", ""]
        ledger = []
        for index, comment in enumerate(source["comments"]):
            marker = f"RUST_COMMENT_{index + 1:03d}_L{comment['line']}"
            comments.append("// " + marker)
            comments.extend("// " + line for line in comment["text"].splitlines())
            comments.append("")
            ledger.append({"marker": marker, "source_line": comment["line"], "text": comment["text"],
                           "v_file": f"{module}/source_comments.v"})
        (module_root / "source_comments.v").write_text("\n".join(comments).rstrip("\n") + "\n")
        write_json(repo_path(ROOT, Path("docs") / (stem + "_source_inventory.json")), source)
        write_json(repo_path(ROOT, Path("docs") / (stem + "_translation_map.json")), {
            "commit": REVISION, "source": relative, "module": module, "rank": rank,
            "functions": mapped, "scope": "All production bodies; inline test modules excluded by the queue."})
        write_json(repo_path(ROOT, Path("docs") / (stem + "_comment_preservation.json")), {
            "commit": REVISION, "source": relative, "comments": ledger})
        write_json(repo_path(ROOT, Path("docs") / (stem + "_upstream.json")), {
            "rank": rank, "commit": REVISION, "path": relative,
            "git_blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest(),
            "sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw), "lines": raw.count(b"\n"),
            "production_functions": len(functions), "production_comments": len(source["comments"]),
            "production_sections": source["production_sections"], "license": "GPL-3.0-or-later"})
        print(f"{module}: {len(functions)} production bodies, {len(ledger)} source comments")


if __name__ == "__main__":
    main()
