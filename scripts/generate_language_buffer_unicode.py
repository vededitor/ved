#!/usr/bin/env python3
"""Generate Rust-compatible character properties from the pinned Rust tables.

Usage: python3 scripts/generate_language_buffer_unicode.py /path/to/unicode_data.rs
The source is Rust 1.100.0's library/core/src/unicode/unicode_data.rs.
Its skip-list lookup is evaluated independently; V uses binary-searched ranges.
"""
from pathlib import Path
import bisect
import hashlib
import json
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
SOURCE_URL = "https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/unicode/unicode_data.rs"
TOOLCHAIN_URL = "https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/rust-toolchain.toml"


def skip_lookup(source, module):
    body = re.search(r"pub mod " + module + r" \{(.*?)\n\}", source, re.S)[1]
    runs = [(int(a), int(b)) for a, b in re.findall(
        r"ShortOffsetRunHeader::new\((\d+), (\d+)\)", body)]
    raw = re.search(r"static OFFSETS: \[u8; (\d+)\] = \[(.*?)\];", body, re.S)
    offsets = [int(value) for value in re.findall(r"\d+", raw[2])]
    assert len(offsets) == int(raw[1])
    prefixes = [value for _, value in runs]

    def lookup(codepoint):
        index = bisect.bisect_right(prefixes, codepoint)
        offset_index = runs[index][0]
        stop = runs[index + 1][0] if index + 1 < len(runs) else len(offsets)
        previous = prefixes[index - 1] if index else 0
        total = codepoint - previous
        prefix_sum = 0
        for _ in range(stop - offset_index - 1):
            prefix_sum += offsets[offset_index]
            if prefix_sum > total:
                break
            offset_index += 1
        return offset_index % 2 == 1
    return lookup


def whitespace_lookup(source):
    body = re.search(r"pub mod white_space \{(.*?)\n\}", source, re.S)[1]
    raw = re.search(r"static WHITESPACE_MAP: \[u8; 256\] = \[(.*?)\];", body, re.S)[1]
    values = [int(value) for value in re.findall(r"\d+", raw)]
    assert len(values) == 256

    def lookup(codepoint):
        if codepoint < 128:
            return 9 <= codepoint <= 13 or codepoint == 32
        page = codepoint >> 8
        if page == 0:
            return bool(values[codepoint & 255] & 1)
        if page == 22:
            return codepoint == 0x1680
        if page == 32:
            return bool(values[codepoint & 255] & 2)
        if page == 48:
            return codepoint == 0x3000
        return False
    return lookup


def lowercase_map(source):
    body = source.split("static LOWERCASE_LUT:", 1)[1].split("static UPPERCASE_LUT:", 1)[0]
    planes = body.split("L2Lut {")[1:]
    assert len(planes) == 2
    result = {value: (value + 32,) for value in range(65, 91)}
    pattern = r"Range::(singleton|step_by_1|step_by_2)\((0x[0-9a-f]+)(?:\.\.=(0x[0-9a-f]+))?\), (-?\d+)"
    for plane, data in enumerate(planes):
        for kind, start, end, delta in re.findall(pattern, data):
            begin = int(start, 16)
            last = int(end, 16) if end else begin
            for low in range(begin, last + 1, 2 if kind == "step_by_2" else 1):
                key = (plane << 16) | low
                result[key] = ((plane << 16) | ((low + int(delta)) & 0xffff),)
        multis = re.search(r"multis:\s*&\[(.*?)\],", data, re.S)[1]
        for key, values in re.findall(r"\((0x[0-9a-f]+), \[(.*?)\]\)", multis):
            outputs = [int(value, 16) for value in re.findall(r"0x[0-9a-f]+", values)]
            # Zero is the iterator's terminator; lowercase's only expansion is
            # in plane zero. Reject an unexpected format rather than approximating it.
            assert plane == 0
            result[int(key, 16)] = tuple(value for value in outputs if value)
        exceptions = re.search(r"exceptions:\s*&\[(.*?)\],", data, re.S)[1]
        assert not re.sub(r"//[^\n]*", "", exceptions).strip()
    assert len(result) == 1482 + 26
    assert result[0x130] == (0x69, 0x307)
    return result


def main():
    source_path = Path(sys.argv[1])
    raw = source_path.read_bytes()
    source = raw.decode()
    version = tuple(int(value) for value in re.search(
        r"UNICODE_VERSION:.*?= \((\d+), (\d+), (\d+)\)", source).groups())
    assert version == (18, 0, 0), version
    alphabetic = skip_lookup(source, "alphabetic")
    number = skip_lookup(source, "n")
    whitespace = whitespace_lookup(source)
    lower = lowercase_map(source)
    ranges = []
    start = None
    alphabetic_count = numeric_count = word_count = whitespace_count = 0
    digest = 2166136261
    bits = bytearray()
    for value in range(0x110000):
        alpha = (65 <= value <= 90 or 97 <= value <= 122) if value < 128 else alphabetic(value)
        numeric = (48 <= value <= 57) if value < 128 else number(value)
        word = alpha or numeric
        space = whitespace(value)
        alphabetic_count += alpha
        numeric_count += numeric
        word_count += word
        whitespace_count += space
        flags = int(word) | (int(space) << 1)
        digest = ((digest ^ flags) * 16777619) & 0xffffffff
        bits.append(flags)
        if word and start is None:
            start = value
        if not word and start is not None:
            ranges.append((start, value))
            start = None
    if start is not None:
        ranges.append((start, 0x110000))
    assert alphabetic_count == 160202 + 52
    assert numeric_count == 2237 + 10
    assert whitespace_count == 25
    lines = [
        "// SPDX-License-Identifier: GPL-3.0-or-later",
        "// Generated Unicode properties from the Rust toolchain pinned by Zed.",
        "// Source: " + SOURCE_URL,
        "// Rust source license: LICENSES/rust_unicode_LICENSE-MIT.txt.",
        "// Unicode version: 18.0.0; see scripts/generate_language_buffer_unicode.py.",
        "// Property data are derived from Rust's Alphabetic and N tables.",
        "module languagebuffer",
        "",
        "const rust_alphanumeric_ranges = [",
    ]
    for index, (begin, end) in enumerate(ranges):
        first = f"u32(0x{begin:x})" if index == 0 else f"0x{begin:x}"
        lines.append(f"\t{first}, 0x{end:x},")
    lines.extend([
        "]",
        "",
        "// Match Rust char::is_alphanumeric, including Alphabetic combining marks.",
        "pub fn rust_is_alphanumeric(c rune) bool {",
        "\tif c < 0 || c > rune(0x10ffff) {",
        "\t\treturn false",
        "\t}",
        "\tvalue := u32(c)",
        "\tmut low := 0",
        "\tmut high := rust_alphanumeric_ranges.len / 2",
        "\tfor low < high {",
        "\t\tmiddle := low + (high - low) / 2",
        "\t\tif value < rust_alphanumeric_ranges[middle * 2] {",
        "\t\t\thigh = middle",
        "\t\t} else if value >= rust_alphanumeric_ranges[middle * 2 + 1] {",
        "\t\t\tlow = middle + 1",
        "\t\t} else {",
        "\t\t\treturn true",
        "\t\t}",
        "\t}",
        "\treturn false",
        "}",
    ])
    pairs = sorted((key, values[0]) for key, values in lower.items() if len(values) == 1)
    lines.extend(["", "const rust_lowercase_pairs = ["])
    for index, (key, value) in enumerate(pairs):
        first = f"u32(0x{key:x})" if index == 0 else f"0x{key:x}"
        lines.append(f"\t{first}, 0x{value:x},")
    lines.extend([
        "]", "",
        "// Rust char::to_lowercase is context-free and can expand one character.",
        "pub fn rust_lowercase(c rune) string {",
        "\tassert c >= 0 && c <= rune(0x10ffff) && (c < rune(0xd800) || c > rune(0xdfff))",
    ])
    for key, values in sorted(lower.items()):
        if len(values) > 1:
            expression = " + ".join(f"rune(0x{value:x}).str()" for value in values)
            lines.extend([f"\tif c == rune(0x{key:x}) {{", f"\t\treturn {expression}", "\t}"])
    lines.extend([
        "\tvalue := u32(c)",
        "\tmut low := 0",
        "\tmut high := rust_lowercase_pairs.len / 2",
        "\tfor low < high {",
        "\t\tmiddle := low + (high - low) / 2",
        "\t\tkey := rust_lowercase_pairs[middle * 2]",
        "\t\tif value < key {",
        "\t\t\thigh = middle",
        "\t\t} else if value > key {",
        "\t\t\tlow = middle + 1",
        "\t\t} else {",
        "\t\t\treturn rune(rust_lowercase_pairs[middle * 2 + 1]).str()",
        "\t\t}",
        "\t}",
        "\treturn c.str()",
        "}",
    ])
    lowercase_digest = 2166136261
    lowercase_sha = hashlib.sha256()
    for value in range(0x110000):
        if 0xd800 <= value <= 0xdfff:
            continue
        encoded = "".join(chr(c) for c in lower.get(value, (value,))).encode() + b"\xff"
        lowercase_sha.update(encoded)
        for byte in encoded:
            lowercase_digest = ((lowercase_digest ^ byte) * 16777619) & 0xffffffff
    (ROOT / 'modules/language/languagebuffer/unicode_properties.v').write_text("\n".join(lines) + "\n")
    record = {
        "rust_toolchain": "1.100.0",
        "zed_toolchain_source": TOOLCHAIN_URL,
        "source_url": SOURCE_URL,
        "source_sha256": hashlib.sha256(raw).hexdigest(),
        "source_license_file": "LICENSES/rust_unicode_LICENSE-MIT.txt",
        "unicode_version": list(version),
        "alphabetic_codepoints": alphabetic_count,
        "numeric_codepoints": numeric_count,
        "alphanumeric_codepoints": word_count,
        "whitespace_codepoints": whitespace_count,
        "alphanumeric_ranges": len(ranges),
        "exhaustive_codepoints": 0x110000,
        "classification_fnv1a32": digest,
        "classification_sha256": hashlib.sha256(bits).hexdigest(),
        "lowercase_changed_codepoints": len(lower),
        "lowercase_expansions": sum(len(values) > 1 for values in lower.values()),
        "lowercase_scalar_count": 0x110000 - 0x800,
        "lowercase_fnv1a32": lowercase_digest,
        "lowercase_sha256": lowercase_sha.hexdigest(),
        "generator": "scripts/generate_language_buffer_unicode.py",
        "generated_file": "languagebuffer/unicode_properties.v",
        "reference_algorithm": "Rust skip-list/cascading property lookup and two-level lowercase delta/expansion tables",
        "v_algorithm": "binary search of merged alphanumeric ranges and lowercase pairs; exact whitespace predicate and lowercase expansion",
    }
    (ROOT / 'translations/reports/language_buffer_unicode.json').write_text(json.dumps(record, indent=2) + "\n")
    print(json.dumps(record, indent=2))


if __name__ == "__main__":
    main()
