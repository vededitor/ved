#!/usr/bin/env python3
"""Extract exact grapheme data from unicode-segmentation 1.13.3.

Usage: python3 agentconfigoptions/unicode_data/generate.py SOURCE_DIRECTORY
SOURCE_DIRECTORY contains src_tables.rs, src_grapheme.rs,
tests_testdata_mod.rs and LICENSE-MIT fetched from the recorded release commit.
This generator does not fetch sources or change the compiler.
"""
from __future__ import annotations

import ast
import hashlib
import json
from pathlib import Path
import re
import sys

COMMIT = "66a032fd8d667bc47ac5b640b151dff3f5356d07"
BASE = f"https://github.com/unicode-rs/unicode-segmentation/blob/{COMMIT}/"
EXPECTED = {
    "src_tables.rs": ("src/tables.rs", "efa2a41560dba3a41ecd4bd4efa752f0f3be73cf"),
    "src_grapheme.rs": ("src/grapheme.rs", "c006eb9b8b95db8fed2c364e0a6d3dcf2766a770"),
    "tests_testdata_mod.rs": ("tests/testdata/mod.rs", "fc736b7d7b34f1e2458bd5dafa6100405bd48592"),
    "LICENSE-MIT": ("LICENSE-MIT", "e69282e381bc07152cc7598f21f3162e4bbb1f22"),
    "COPYRIGHT": ("COPYRIGHT", "b286ec16abbb02662707e5217a8c568bf7de56b6"),
}
CATEGORIES = {
    "GC_Any": "any", "GC_CR": "cr", "GC_Control": "control",
    "GC_Extend": "extend", "GC_Extended_Pictographic": "extended_pictographic",
    "GC_InCB_Consonant": "incb_consonant", "GC_L": "l", "GC_LF": "lf",
    "GC_LV": "lv", "GC_LVT": "lvt", "GC_Prepend": "prepend",
    "GC_Regional_Indicator": "regional_indicator", "GC_SpacingMark": "spacing_mark",
    "GC_T": "t", "GC_V": "v", "GC_ZWJ": "zwj",
}


def read_verified(directory: Path) -> tuple[dict[str, str], dict]:
    sources, records = {}, {}
    for name, (path, expected) in EXPECTED.items():
        data = (directory / name).read_bytes()
        # GitHub's text transport may add a trailing LF. Verify the actual Git blob.
        for _ in range(3):
            actual = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
            if actual == expected:
                break
            assert data.endswith(b"\n"), name
            data = data[:-1]
        assert actual == expected, (name, actual, expected)
        sources[name] = data.decode()
        records[path] = {"url": BASE + path, "git_blob": actual,
                         "sha256": hashlib.sha256(data).hexdigest()}
    return sources, records


def table_body(source: str, name: str) -> str:
    return source.split(f"const {name}:", 1)[1].split("= &[", 1)[1].split("];", 1)[0]


def extract_cases(source: str, name: str) -> list:
    body = source.split(f"pub const {name}:", 1)[1].split("= &[", 1)[1].split("];", 1)[0]
    body = body.replace("&[", "[")
    body = re.sub(r"\\u\{([0-9a-fA-F]+)\}", lambda m: "\\U" + f"{int(m[1], 16):08x}", body)
    return ast.literal_eval("[" + body + "]")


def main() -> None:
    directory = Path(sys.argv[1])
    output = Path(__file__).resolve().parent
    sources, records = read_verified(directory)
    tables = sources["src_tables.rs"]
    assert "UNICODE_VERSION: (u64, u64, u64) = (17, 0, 0)" in tables
    char = r"'\\u\{([0-9a-fA-F]+)\}'"
    rows = [(int(a, 16), int(b, 16), CATEGORIES[category]) for a, b, category in
            re.findall(r"\(" + char + r",\s*" + char + r",\s*(GC_\w+)\)",
                       table_body(tables, "grapheme_cat_table"))]
    extends = [(int(a, 16), int(b, 16)) for a, b in
               re.findall(r"\(" + char + r",\s*" + char + r"\)",
                          table_body(tables, "InCB_Extend_table"))]
    linker_body = tables.split("pub fn is_incb_linker", 1)[1].split("\n}", 1)[0]
    linkers = [int(value, 16) for value in re.findall(r"\\u\{([0-9a-fA-F]+)\}", linker_body)]
    assert len(rows) == 1618 and len(linkers) == 20
    for ranges in (rows, extends):
        assert all(a <= b for a, b, *_ in ranges)
        assert all(ranges[i-1][1] < ranges[i][0] for i in range(1, len(ranges)))

    lines = ["// SPDX-License-Identifier: MIT", "// Copyright 2012-2018 The Rust Project Developers.",
             "// Generated from unicode-segmentation 1.13.3; Unicode 17.0.0.",
             f"// Source commit: {COMMIT}",
             "// Exact source hashes, generator and license: unicode_data/.",
             "module agentconfigoptions", "", "enum GraphemeCategory {",
             *[f"\t{category}" for category in CATEGORIES.values()], "}", "",
             "struct GraphemeRange implements Copy {", "\tstart u32", "\tend u32",
             "\tcategory GraphemeCategory", "}", "", "const grapheme_category_ranges = ["]
    lines += [f"\tGraphemeRange{{0x{a:x}, 0x{b:x}, .{category}}}," for a, b, category in rows]
    lines += ["]", "", "const grapheme_incb_extend_ranges = ["]
    lines += [f"\t{'u32(' if i == 0 else ''}0x{a:x}{')' if i == 0 else ''}, 0x{b:x},"
              for i, (a, b) in enumerate(extends)]
    lines += ["]", "", "fn grapheme_incb_linker(character rune) bool {",
              "\treturn character in [" + ", ".join(f"rune(0x{value:x})" for value in linkers) + "]",
              "}", "", "fn grapheme_incb_extend(character rune) bool {",
              "\tif character < 0 { return false }", "\tvalue := u32(character)",
              "\tmut low := 0", "\tmut high := grapheme_incb_extend_ranges.len / 2",
              "\tfor low < high {", "\t\tmiddle := low + (high - low) / 2",
              "\t\tif value < grapheme_incb_extend_ranges[middle * 2] { high = middle }",
              "\t\telse if value > grapheme_incb_extend_ranges[middle * 2 + 1] { low = middle + 1 }",
              "\t\telse { return true }", "\t}", "\treturn false", "}", "",
              "fn grapheme_category(character rune) GraphemeCategory {",
              "\tif character < 0 { return .any }", "\tvalue := u32(character)",
              "\tmut low := 0", "\tmut high := grapheme_category_ranges.len",
              "\tfor low < high {", "\t\tmiddle := low + (high - low) / 2",
              "\t\trange := grapheme_category_ranges[middle]",
              "\t\tif value < range.start { high = middle }",
              "\t\telse if value > range.end { low = middle + 1 }",
              "\t\telse { return range.category }", "\t}", "\treturn .any", "}", ""]
    (output.parent / "grapheme_tables.v").write_text("\n".join(lines))

    same = extract_cases(sources["tests_testdata_mod.rs"], "TEST_SAME")
    different = extract_cases(sources["tests_testdata_mod.rs"], "TEST_DIFF")
    cases = [(text, clusters) for text, clusters in same]
    cases += [(text, extended) for text, extended, _legacy in different]
    encoded_cases = []
    for text, clusters in cases:
        assert "".join(clusters) == text
        end, endings = 0, []
        for cluster in clusters:
            end += len(cluster.encode())
            endings.append(str(end))
        encoded_cases.append(" ".join(f"{ord(ch):x}" for ch in text) + "|" + " ".join(endings))
    (output / "grapheme_cases.txt").write_text("\n".join(encoded_cases) + "\n")
    (output / "LICENSE-MIT").write_text(sources["LICENSE-MIT"])
    (output / "COPYRIGHT").write_text(sources["COPYRIGHT"])
    provenance = {
        "crate": "unicode-segmentation", "crate_version": "1.13.3", "unicode_version": "17.0.0",
        "crate_checksum_from_zed_cargo_lock": "c6f5d3c3b1bf09027a88a6bc961fc00497d651009560b5463668dc81b0fa87a8",
        "source_commit": COMMIT, "release_commit_url": BASE.replace("/blob/", "/commit/").rstrip("/"),
        "release_tag_note": "The upstream annotated tag is named v1.13.13; its message is v1.13.3 and it targets the Publish 1.13.3 commit.",
        "sources": records, "grapheme_category_ranges": len(rows), "incb_extend_ranges": len(extends),
        "incb_linkers": len(linkers), "extended_grapheme_test_cases": len(cases),
        "reference_test_url": "https://www.unicode.org/Public/17.0.0/ucd/auxiliary/GraphemeBreakTest.txt",
        "generator": "agentconfigoptions/unicode_data/generate.py",
        "generated_files": ["agentconfigoptions/grapheme_tables.v", "agentconfigoptions/unicode_data/grapheme_cases.txt"],
    }
    (output / "provenance.json").write_text(json.dumps(provenance, indent=2) + "\n")
    print(json.dumps({"category_ranges": len(rows), "incb_extend_ranges": len(extends),
                      "incb_linkers": len(linkers), "extended_vectors": len(cases)}))


if __name__ == "__main__":
    main()
