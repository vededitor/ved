#!/usr/bin/env python3
"""Generate the devcontainer's exact Rust 1.100.0 Unicode support.

Input is library/core/src/unicode/unicode_data.rs from rust-lang/rust tag 1.100.0.
Only Python's standard library is required. This is a build-time reproducer;
the generated V module has no Python, Rust, network, or Unicode-file dependency.
"""

import argparse
import ast
import hashlib
import json
from pathlib import Path
import re

SOURCE_SHA256 = "9692ec169af342bf65627e1140be0e06475c9bd9e2f02828cbdbae161a08c3fe"
SOURCE_URL = "https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/unicode/unicode_data.rs"
MAX_SCALAR = 0x10FFFF


def module_body(source, name):
    return source.split("pub mod " + name + " {", 1)[1].split("\n#[rustfmt::skip]", 1)[0]


def array_literal(body, name):
    match = re.search(r"\b" + name + r"\s*:[^=]+=\s*(\[.*?\]);", body, re.S)
    if match is None:
        raise ValueError("Missing Rust array " + name)
    literal = re.sub(r"//[^\n]*", "", match.group(1))
    return ast.literal_eval(literal)


def skip_ranges(source, name):
    """Decode the boundary runs used by Rust's skip_search without unsafe reads."""
    body = module_body(source, name)
    headers = [(int(a), int(b)) for a, b in
               re.findall(r"ShortOffsetRunHeader::new\((\d+), (\d+)\)", body)]
    offsets = array_literal(body, "OFFSETS")
    boundaries = []
    previous_sum = 0
    for index, (offset_index, prefix_sum) in enumerate(headers):
        next_index = headers[index + 1][0] if index + 1 < len(headers) else len(offsets)
        running = previous_sum
        for offset in offsets[offset_index:next_index - 1]:
            running += offset
            boundaries.append(running)
        # The last offset in a run is the large gap encoded in the header.
        boundaries.append(prefix_sum)
        previous_sum = prefix_sum
    if len(boundaries) != len(offsets) or boundaries != sorted(boundaries):
        raise ValueError("Invalid Rust skip-table boundaries for " + name)
    return [(start, min(end - 1, MAX_SCALAR))
            for start, end in zip(boundaries[0::2], boundaries[1::2])
            if start <= MAX_SCALAR]


def expand_ranges(ranges):
    return {point for start, end in ranges for point in range(start, end + 1)}


def bitset_points(source, name):
    """Decode bitset_search's canonical words, inversion, shifts, and rotation."""
    body = module_body(source, name)
    chunks = array_literal(body, "BITSET_CHUNKS_MAP")
    indices = array_literal(body, "BITSET_INDEX_CHUNKS")
    canonical = array_literal(body, "BITSET_CANONICAL")
    mappings = array_literal(body, "BITSET_MAPPING")
    width = len(indices[0])
    mask = (1 << 64) - 1
    result = set()
    for chunk_number, chunk_index in enumerate(chunks):
        for piece, word_index in enumerate(indices[chunk_index]):
            if word_index < len(canonical):
                word = canonical[word_index]
            else:
                original_index, mapping = mappings[word_index - len(canonical)]
                word = canonical[original_index]
                if mapping & 64:
                    word = (~word) & mask
                quantity = mapping & 63
                if mapping & 128:
                    word >>= quantity
                elif quantity:
                    word = ((word << quantity) | (word >> (64 - quantity))) & mask
            base = (chunk_number * width + piece) * 64
            for bit in range(64):
                point = base + bit
                # Both source lookup functions have this non-ASCII guard.
                if point >= 0xAA and (word >> bit) & 1:
                    result.add(point)
    return result


def pack_ranges(points):
    result = []
    for point in sorted(points):
        if result and result[-1][1] + 1 == point:
            result[-1] = (result[-1][0], point)
        else:
            result.append((point, point))
    return result


def rust_character(text):
    if text.startswith(r"\u{") and text.endswith("}"):
        return int(text[3:-1], 16)
    if text == r"\0":
        return 0
    if len(text) == 1:
        return ord(text)
    raise ValueError("Unsupported Rust character literal " + repr(text))


def case_tables(source, name):
    body = source.split("static " + name + "_LUT: L1Lut =", 1)[1].split("\n    };", 1)[0]
    planes = re.findall(
        r"L2Lut\s*\{\s*singles:\s*&\[(.*?)\],\s*"
        r"multis:\s*&\[(.*?)\],\s*exceptions:\s*&\[(.*?)\],\s*\}",
        body, re.S)
    if len(planes) != 2:
        raise ValueError("Expected two Rust case-table planes")
    singles, multis = [], []
    for plane, (single_text, multi_text, exception_text) in enumerate(planes):
        for kind, a, b, delta in re.findall(
                r"Range::(singleton|step_by_1|step_by_2)\((0x[0-9a-f]+)"
                r"(?:\.\.=(0x[0-9a-f]+))?\), (-?\d+)", single_text):
            start, end = int(a, 16), int(b or a, 16)
            singles.append(((plane << 16) | start, (plane << 16) | end,
                            2 if kind == "step_by_2" else 1, int(delta)))
        for point, a, b, c in re.findall(
                r"\((0x[0-9a-f]+), \[(0x[0-9a-f]+), (0x[0-9a-f]+), (0x[0-9a-f]+)\]\)",
                multi_text):
            multis.append(((plane << 16) | int(point, 16),
                           *[(plane << 16) | int(item, 16) for item in (a, b, c)]))
        for point, chars in re.findall(r"\((0x[0-9a-f]+), \[(.*?)\]\)", exception_text):
            characters = re.findall(r"'([^']*)'", chars)
            if len(characters) != 3:
                raise ValueError("Invalid Rust case-table exception")
            multis.append(((plane << 16) | int(point, 16),
                           *[rust_character(character) for character in characters]))
    # The source's conversion methods handle ASCII before consulting their LUT.
    if name == "LOWERCASE":
        singles.insert(0, (0x41, 0x5A, 1, 32))
    else:
        singles.insert(0, (0x61, 0x7A, 1, -32))
    return sorted(singles), sorted(multis)


V_IMPLEMENTATION = r'''// SPDX-License-Identifier: GPL-3.0-or-later AND MIT
// Generated by scripts/generate_devcontainer_unicode.py.
// Unicode 18.0.0, matching Rust 1.100.0. See docs/devcontainer_unicode.json.
// Rust table/casing portions: Copyright (c) The Rust Project Contributors.
// Their MIT notice is retained in docs/licenses/rust_unicode_MIT.txt.
module devcontainer

import strings

pub const rust_unicode_version = '18.0.0'

fn unicode_in_ranges(character rune, bounds &[]u32) bool {
    if character < 0 || u32(character) > 0x10ffff { return false }
    value := u32(character)
    mut left := 0
    mut right := bounds.len / 2
    for left < right {
        middle := left + (right - left) / 2
        if value < bounds[middle * 2] {
            right = middle
        } else if value > bounds[middle * 2 + 1] {
            left = middle + 1
        } else { return true }
    }
    return false
}

// Rust char::is_alphanumeric is Unicode Alphabetic union category N.
// Alphabetic includes Other_Alphabetic marks, not only the letter categories.
pub fn is_unicode_alphanumeric(character rune) bool {
    return unicode_in_ranges(character, &unicode_alphanumeric_ranges)
}

fn unicode_is_cased(character rune) bool {
    return unicode_in_ranges(character, &unicode_cased_ranges)
}

fn unicode_is_case_ignorable(character rune) bool {
    return unicode_in_ranges(character, &unicode_case_ignorable_ranges)
}

fn unicode_case_mapping(character rune, singles &[]int, multis &[]int) [3]rune {
    value := int(character)
    mut left := 0
    mut right := singles.len / 4
    for left < right {
        middle := left + (right - left) / 2
        offset := middle * 4
        if value < singles[offset] {
            right = middle
        } else if value > singles[offset + 1] {
            left = middle + 1
        } else {
            if (value - singles[offset]) % singles[offset + 2] == 0 {
                // Rust uses u16::wrapping_add_signed within the input plane.
                low := u32((value & 0xffff) + singles[offset + 3]) & 0xffff
                mapped := rune((u32(value) & 0xffff0000) | low)
                return [mapped, rune(0), rune(0)]!
            }
            break
        }
    }
    left = 0
    right = multis.len / 4
    for left < right {
        middle := left + (right - left) / 2
        offset := middle * 4
        if value < multis[offset] {
            right = middle
        } else if value > multis[offset] {
            left = middle + 1
        } else {
            return [rune(multis[offset + 1]), rune(multis[offset + 2]),
                rune(multis[offset + 3])]!
        }
    }
    return [character, rune(0), rune(0)]!
}

fn unicode_sigma_is_final(characters &[]rune, index int) bool {
    // The contextual, language-independent SpecialCasing rule is Final_Sigma.
    // Ignore Case_Ignorable on each side before examining the first character.
    mut before := index - 1
    for before >= 0 && unicode_is_case_ignorable(characters[before]) { before-- }
    if before < 0 || !unicode_is_cased(characters[before]) { return false }
    mut after := index + 1
    for after < characters.len && unicode_is_case_ignorable(characters[after]) { after++ }
    return after >= characters.len || !unicode_is_cased(characters[after])
}

// Matches Rust str::to_lowercase, including expansions and final Greek sigma.
pub fn unicode_lowercase(value string) string {
    characters := value.runes()
    mut result := strings.new_builder(value.len)
    for index, character in characters {
        if character == 0x03a3 {
            result.write_rune(if unicode_sigma_is_final(&characters, index) {
                rune(0x03c2)
            } else { rune(0x03c3) })
            continue
        }
        mapped := unicode_case_mapping(character, &unicode_lower_singles, &unicode_lower_multis)
        result.write_rune(mapped[0])
        if mapped[1] != 0 { result.write_rune(mapped[1]) }
        if mapped[2] != 0 { result.write_rune(mapped[2]) }
    }
    return result.str()
}

// Matches Rust str::to_uppercase; expansions such as sharp-s to SS are retained.
pub fn unicode_uppercase(value string) string {
    mut result := strings.new_builder(value.len)
    for character in value.runes() {
        mapped := unicode_case_mapping(character, &unicode_upper_singles, &unicode_upper_multis)
        result.write_rune(mapped[0])
        if mapped[1] != 0 { result.write_rune(mapped[1]) }
        if mapped[2] != 0 { result.write_rune(mapped[2]) }
    }
    return result.str()
}

// Converts a string to a safe environment variable name.
//
// Mirrors the CLI's getSafeId in containerFeatures.ts: replace characters other
// than alphanumerics or underscore with _, collapse leading ASCII digits/underscores
// to one _, then apply the requested case conversion.
pub fn safe_id_lower(input string) string {
    return unicode_lowercase(get_safe_id(input))
}

pub fn safe_id_upper(input string) string {
    return unicode_uppercase(get_safe_id(input))
}

fn get_safe_id(input string) string {
    mut replaced := []rune{}
    for character in input.runes() {
        replaced << if is_unicode_alphanumeric(character) || character == `_` {
            character
        } else { rune(`_`) }
    }
    mut offset := 0
    for offset < replaced.len && ((replaced[offset] >= `0` && replaced[offset] <= `9`)
        || replaced[offset] == `_`) { offset++ }
    mut result := strings.new_builder(input.len)
    if offset > 0 { result.write_rune(`_`) }
    for character in replaced[offset..] { result.write_rune(character) }
    return result.str()
}
'''


def v_table(name, records, kind):
    lines = ["\nconst " + name + " = ["]
    for index, record in enumerate(records):
        fields = []
        for position, value in enumerate(record):
            encoded = str(value) if value < 0 or (len(record) == 4 and position >= 2 and kind == "single") else hex(value)
            if index == 0 and position == 0:
                encoded = ("u32" if kind == "range" else "int") + "(" + encoded + ")"
            fields.append(encoded)
        lines.append("    " + ", ".join(fields) + ",")
    lines.append("]\n")
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("rust_unicode_source", type=Path)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[1])
    args = parser.parse_args()
    data = args.rust_unicode_source.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if digest != SOURCE_SHA256:
        raise ValueError("The input is not the pinned Rust Unicode source: " + digest)
    source = data.decode("utf-8")
    if "UNICODE_VERSION: (u8, u8, u8) = (18, 0, 0);" not in source:
        raise ValueError("Unexpected Rust Unicode version")
    alphabetic = expand_ranges(skip_ranges(source, "alphabetic"))
    numeric = expand_ranges(skip_ranges(source, "n"))
    ignorable = expand_ranges(skip_ranges(source, "case_ignorable"))
    lower = bitset_points(source, "lowercase")
    upper = bitset_points(source, "uppercase")
    title = expand_ranges(skip_ranges(source, "lt"))
    counts = {"Alphabetic": len(alphabetic), "N": len(numeric),
              "Case_Ignorable": len(ignorable), "Lowercase": len(lower),
              "Uppercase": len(upper), "Lt": len(title)}
    expected = {"Alphabetic": 160202, "N": 2237, "Case_Ignorable": 2885,
                "Lowercase": 2714, "Uppercase": 2000, "Lt": 31}
    if counts != expected:
        raise ValueError("Decoded counts do not match the Rust table header: " + str(counts))
    ascii_letters = set(range(0x41, 0x5B)) | set(range(0x61, 0x7B))
    alphanumeric = pack_ranges(alphabetic | numeric | ascii_letters | set(range(0x30, 0x3A)))
    cased = pack_ranges(lower | upper | title | ascii_letters)
    case_ignorable = pack_ranges(ignorable | {ord(c) for c in "'.:^`"})
    lower_singles, lower_multis = case_tables(source, "LOWERCASE")
    upper_singles, upper_multis = case_tables(source, "UPPERCASE")
    output = V_IMPLEMENTATION
    for name, table, kind in [
            ("unicode_alphanumeric_ranges", alphanumeric, "range"),
            ("unicode_cased_ranges", cased, "range"),
            ("unicode_case_ignorable_ranges", case_ignorable, "range"),
            ("unicode_lower_singles", lower_singles, "single"),
            ("unicode_lower_multis", lower_multis, "multi"),
            ("unicode_upper_singles", upper_singles, "single"),
            ("unicode_upper_multis", upper_multis, "multi")]:
        output += v_table(name, table, kind)
    (args.repo / "devcontainer/unicode.v").write_text(output, encoding="utf-8")
    provenance = {
        "rust_version": "1.100.0", "unicode_version": "18.0.0",
        "source": SOURCE_URL, "source_sha256": SOURCE_SHA256,
        "source_utf8_bytes": len(data),
        "supporting_sources": [
            "https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/char/methods.rs",
            "https://github.com/rust-lang/rust/blob/1.100.0/library/alloc/src/str.rs",
            "https://github.com/rust-lang/rust/blob/1.100.0/LICENSE-MIT"],
        "source_table_codepoint_counts_excluding_ascii": counts,
        "generated_interval_counts": {
            "alphanumeric": len(alphanumeric), "cased": len(cased),
            "case_ignorable": len(case_ignorable)},
        "generated_case_record_counts": {
            "lower_singles": len(lower_singles), "lower_multis": len(lower_multis),
            "upper_singles": len(upper_singles), "upper_multis": len(upper_multis)},
        "generator": "scripts/generate_devcontainer_unicode.py",
        "reproduce": [
            "Obtain the exact Rust source file at source; its UTF-8 SHA-256 must match source_sha256.",
            "python scripts/generate_devcontainer_unicode.py /path/to/unicode_data.rs",
            "v fmt -w devcontainer/unicode.v"],
        "semantics": [
            "Rust char::is_alphanumeric: Unicode Alphabetic union N, with ASCII fast-path characters included.",
            "Rust char::is_cased: Lowercase union Uppercase union Lt, including the ASCII letters.",
            "Rust char::is_case_ignorable: Case_Ignorable plus the five ASCII fast-path characters.",
            "Full, language-independent lower/uppercase mappings retain one-to-many expansions.",
            "Lowercase applies the contextual Final_Sigma rule using the original input's cased and case-ignorable properties.",
            "safe_id_lower/upper preserve crates/dev_container/src/lib.rs lines 67-97: replacement, leading ASCII digit/underscore collapse, then casing.",
            "The generated V code has no Rust, Python, network, or external Unicode-file runtime dependency."],
        "license": "docs/licenses/rust_unicode_MIT.txt"}
    (args.repo / "docs/devcontainer_unicode.json").write_text(
        json.dumps(provenance, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"unicode": "18.0.0", "source_sha256": digest,
                      "counts": counts, "v_bytes": len(output.encode("utf-8"))}))


if __name__ == "__main__":
    main()
