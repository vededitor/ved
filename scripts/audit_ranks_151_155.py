#!/usr/bin/env python3
"""Audit pinned source identity, production scope, mapped declarations and every source comment."""
from repository_layout import repo_path
import hashlib
import json
from pathlib import Path
import re
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / 'translations/reports/ranks_151_155/source_manifest.json'
BUILD = ROOT / "build/ranks_151_155/source_audit"

def main():
    manifest = json.loads(MANIFEST.read_text())
    BUILD.mkdir(parents=True, exist_ok=True)
    results = []
    for spec in manifest["modules"]:
        assert spec["rank"] >= manifest["first_allowed_rank"] == 151
        module = repo_path(ROOT, spec["module"])
        if not module.is_dir():
            continue
        url = f"https://raw.githubusercontent.com/zed-industries/zed/{manifest['source_revision']}/{spec['path']}"
        raw = urllib.request.urlopen(url, timeout=60).read()
        blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
        assert blob == spec["blob"], (spec["module"], blob)
        (BUILD / (spec["module"] + ".rs")).write_bytes(raw)
        prefix = "\n".join(raw.decode().splitlines()[:spec["last"]])
        declared = re.findall(r"(?m)^\s*(?:pub(?:\([^)]*\))?\s+)?(?:async\s+)?fn\s+(\w+)", prefix)
        declared = [name for name in declared if name not in spec["exclude_functions"]]
        assert len(declared) == spec["functions"], (spec["module"], declared)
        production = "\n".join(path.read_text() for path in sorted(module.glob("*.v")) if not path.name.endswith("_test.v"))
        # This exact pinned prefix has only line comments. The source identities
        # and expected counts prevent treating a changed lexical layout as valid.
        comments = [line.split("//", 1)[1].lstrip("/!").strip()
                    for line in prefix.splitlines() if "//" in line]
        assert len(comments) == spec["comments"], (spec["module"], len(comments))
        for text in comments:
            assert text in production, (spec["module"], "missing comment", text)
        for target in spec["targets"]:
            code = (repo_path(ROOT, target["file"])).read_text()
            for symbol in target["symbols"]:
                pattern = r"\bfn\s*(?:\([^)]*\)\s*)?" + re.escape(symbol) + r"(?:\[|\s*\()"
                assert re.search(pattern, code), (target["file"], symbol)
        if spec["module"] == "macosseatbelt":
            original = re.findall(r'r#"(.*?)"#', prefix, flags=re.S)
            translated = re.findall(r"const (?:base_profile|profile_\d+) = '((?:\\.|[^'])*)'", production, flags=re.S)
            translated = [re.sub(r"\\([\\'$])", lambda m: m[1], value) for value in translated]
            assert original == translated, "Seatbelt policy text or embedded comments changed"
        results.append({"rank": spec["rank"], "module": spec["module"], "blob": blob,
                        "function_bodies": len(declared), "comment_lines": len(comments),
                        "mapped_entries": len(spec["targets"]), "passed": True})
    (BUILD / "results.json").write_text(json.dumps(results, indent=2) + "\n")
    print(json.dumps({"source_audit": results}, indent=2))

if __name__ == "__main__":
    main()
