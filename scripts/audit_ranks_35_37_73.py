#!/usr/bin/env python3
"""Audit the three translations against the pinned Rust blobs and real V declarations."""
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
COMMIT = "1ee5d079e0c70319134f3579db345be210b808bb"
SOURCES = [
    (35, "zedterminal", "terminal", "crates/terminal/src/terminal.rs", "a2c7c3f84089bf1f53b5ad0dba661796d7431da3"),
    (37, "gpuidiv", "div", "crates/gpui/src/elements/div.rs", "754a975419427990e514dfdd4c53cf0b95bb6125"),
    (73, "textcore", "text", "crates/text/src/text.rs", "6718afdecb5266fcec91e42b74afff241d71e160"),
]

def read_json(path):
    return json.loads(path.read_text())

def fail(message):
    raise AssertionError(message)

def check_source(source_root, rank, module, stem, source, blob):
    raw = (source_root / source).read_bytes()
    actual_blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
    assert actual_blob == blob, (source, "pinned Git blob differs", actual_blob)
    actual = inventory(source_root / source, include_production_suffix=True,
                       include_const_fns=True, classify_nested_test_cfg=True,
                       include_qualified_fns=True)
    # This conditional selector is enabled exclusively for tests/test-support.
    # Its complementary production no-op remains part of the port.
    if rank == 37:
        for entry in actual["functions"]:
            if entry["source_line"] == 909:
                entry["test_only"] = True
    recorded = read_json(ROOT / "docs" / (stem + "_source_inventory.json"))
    mapping = read_json(ROOT / "docs" / (stem + "_translation_map.json"))
    fn_key = lambda entry: (entry["source_line"], entry["rust_name"])
    production = {fn_key(entry): entry for entry in actual["functions"] if not entry["test_only"]}
    excluded = {fn_key(entry) for entry in actual["functions"] if entry["test_only"]}
    assert len(production) == sum(not entry["test_only"] for entry in actual["functions"]), "duplicate source function key"
    recorded_keys = {fn_key(entry) for entry in recorded["functions"] if not entry.get("test_only", False)}
    assert recorded_keys == set(production), (module, "inventory differs from pinned source",
                                            sorted(set(production) - recorded_keys), sorted(recorded_keys - set(production)))
    mapped = {}
    for entry in mapping["functions"]:
        key = fn_key(entry)
        if key in excluded or entry.get("status", "").startswith("excluded"):
            assert key in excluded, (module, "production function marked excluded", key)
            continue
        assert key not in mapped, (module, "duplicate mapping", key)
        mapped[key] = entry
    assert set(mapped) == set(production), (module, "translation coverage differs",
                                           sorted(set(production) - set(mapped)), sorted(set(mapped) - set(production)))
    found = declarations(module)
    for key, entry in mapped.items():
        assert entry.get("v_symbols"), (module, "empty translation mapping", key)
        assert entry.get("v_files"), (module, "empty translation files", key)
        for symbol in entry["v_symbols"]:
            assert symbol in found, (module, "missing V symbol", key, symbol)
            assert found[symbol] in entry["v_files"], (module, "incorrect V target path", key, symbol, found[symbol])
        for file in entry["v_files"]:
            assert file.startswith(module + "/") and (ROOT / file).is_file(), (module, "invalid V path", key, file)
    source_comments = [(entry["line"], entry["text"]) for entry in actual["comments"]]
    recorded_comments = [(entry.get("line", entry.get("source_line")), entry["text"]) for entry in recorded["comments"]]
    assert source_comments == recorded_comments, (module, "source comments differ from pinned inventory",
                                                  len(source_comments), len(recorded_comments))
    preservation = read_json(ROOT / "docs" / (stem + "_comment_preservation.json"))
    comment_entries = preservation.get("comments", preservation.get("entries", []))
    retained = [(entry["source_line"], entry["text"]) for entry in comment_entries]
    assert retained == source_comments, (module, "comment mapping differs from source")
    for entry in comment_entries:
        files = entry.get("v_files") or [entry["v_file"]]
        block = "// " + entry["marker"] + "\n" + "\n".join("// " + line for line in entry["text"].splitlines())
        assert any(block in (ROOT / file).read_text() for file in files), (module, "missing comment", entry["source_line"])
    result = {"rank": rank, "module": module, "source": source, "source_commit": COMMIT,
              "git_blob": actual_blob, "source_sha256": hashlib.sha256(raw).hexdigest(),
              "production_function_bodies": sum(not entry.get("declaration_only", False) for entry in production.values()),
              "native_or_trait_declarations": sum(entry.get("declaration_only", False) for entry in production.values()),
              "excluded_test_helpers": len(excluded), "preserved_comments": len(source_comments),
              "mapped_symbols": len({symbol for entry in mapped.values() for symbol in entry["v_symbols"]}),
              "verified": True}
    print(json.dumps(result), flush=True)
    return result

def main():
    source_root = Path(sys.argv[1])
    selected = sys.argv[2] if len(sys.argv) > 2 else None
    results = [check_source(source_root, *entry) for entry in SOURCES if not selected or entry[1] == selected]
    assert results, "unknown module"
    destination = ROOT / "build/ranks_35_37_73"
    destination.mkdir(parents=True, exist_ok=True)
    (destination / ("source_audit_" + (selected or "all") + ".json")).write_text(json.dumps(results, indent=2) + "\n")

if __name__ == "__main__":
    main()
