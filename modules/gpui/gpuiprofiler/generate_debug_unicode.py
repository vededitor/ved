#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Generate exact Rust 1.100.0 string-Debug escape properties.

Usage: python3 gpuiprofiler/generate_debug_unicode.py unicode_data.rs methods.rs
The inputs are library/core/src/unicode/unicode_data.rs and char/methods.rs from
https://github.com/rust-lang/rust/tree/1.100.0 . Rust license is preserved at
LICENSES/rust_unicode_LICENSE-MIT.txt. Uses the independently evaluated skip-list reader
already maintained in scripts/generate_language_buffer_unicode.py.
"""
from pathlib import Path
import hashlib
import importlib.util
import json
import sys

ROOT = next(parent for parent in Path(__file__).resolve().parents if (parent / "v.mod").is_file())


def main():
    data_path, methods_path = map(Path, sys.argv[1:])
    source, methods = data_path.read_text(), methods_path.read_text()
    spec = importlib.util.spec_from_file_location(
        'rust_unicode_reader', ROOT / 'scripts/generate_language_buffer_unicode.py')
    reader = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(reader)
    assert 'UNICODE_VERSION: (u8, u8, u8) = (18, 0, 0)' in source
    assert 'self.is_grapheme_extender()' in methods
    assert 'self.is_default_ignorable()' in methods
    assert "'\\x20'..='\\x7E' | '\\u{FF9E}' | '\\u{FF9F}'" in methods
    extend = reader.skip_lookup(source, 'grapheme_extend')
    ignored = reader.skip_lookup(source, 'default_ignorable_code_point')
    format_control = reader.skip_lookup(source, 'cf')
    unassigned_low = reader.skip_lookup(source, 'cn_planes_0_3')
    whitespace = reader.whitespace_lookup(source)

    def should_escape(value):
        if 0x20 <= value <= 0x7e or value in (0xff9e, 0xff9f):
            return False
        control = value < 32 or 127 <= value <= 159
        private = (0xe000 <= value <= 0xf8ff or 0xf0000 <= value <= 0xffffd
                   or 0x100000 <= value <= 0x10fffd)
        if value <= 0x377:
            assigned = True
        elif value <= 0x3fffd:
            assigned = not unassigned_low(value)
        else:
            assigned = (value == 0xe0001 or 0xe0020 <= value <= 0xe007f
                        or 0xe0100 <= value <= 0xe01ef or 0xf0000 <= value <= 0xffffd
                        or 0x100000 <= value <= 0x10fffd)
        return (control or private or whitespace(value) or
                (value >= 0x300 and extend(value)) or
                (value > 0xac and (ignored(value) or format_control(value))) or not assigned)

    ranges, first, digest, count = [], None, 2166136261, 0
    for value in range(0x110000):
        escaped = should_escape(value)
        count += escaped
        digest = ((digest ^ int(escaped)) * 16777619) & 0xffffffff
        if escaped and first is None:
            first = value
        if not escaped and first is not None:
            ranges.append((first, value))
            first = None
    if first is not None:
        ranges.append((first, 0x110000))
    lines = [
        '// SPDX-License-Identifier: MIT',
        '// Generated from Rust 1.100.0 / Unicode 18.0.0.',
        '// Primary sources: core/src/char/methods.rs and unicode/unicode_data.rs.',
        '// Rust license: LICENSES/rust_unicode_LICENSE-MIT.txt.',
        '// Regenerate with gpuiprofiler/generate_debug_unicode.py.',
        'module gpuiprofiler', '', 'const rust_debug_escape_ranges = [',
    ]
    for index, (start, end) in enumerate(ranges):
        prefix = f'u32(0x{start:x})' if index == 0 else f'0x{start:x}'
        lines.append(f'\t{prefix}, 0x{end:x},')
    lines.extend([
        ']', '', 'fn rust_debug_needs_escape(value u32) bool {',
        '\tmut low := 0', '\tmut high := rust_debug_escape_ranges.len / 2',
        '\tfor low < high {', '\t\tmiddle := low + (high - low) / 2',
        '\t\tif value < rust_debug_escape_ranges[middle * 2] {',
        '\t\t\thigh = middle',
        '\t\t} else if value >= rust_debug_escape_ranges[middle * 2 + 1] {',
        '\t\t\tlow = middle + 1', '\t\t} else {', '\t\t\treturn true',
        '\t\t}', '\t}', '\treturn false', '}',
    ])
    (Path(__file__).resolve().with_name('debug_unicode.v')).write_text('\n'.join(lines) + '\n')
    provenance = {
        'rust_tag': '1.100.0', 'unicode_version': '18.0.0',
        'unicode_data_sha256': hashlib.sha256(data_path.read_bytes()).hexdigest(),
        'char_methods_sha256': hashlib.sha256(methods_path.read_bytes()).hexdigest(),
        'unicode_data_url': 'https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/unicode/unicode_data.rs',
        'char_methods_url': 'https://github.com/rust-lang/rust/blob/1.100.0/library/core/src/char/methods.rs',
        'codepoints_evaluated': 0x110000, 'escaped_codepoints': count,
        'ranges': len(ranges), 'fnv1a32': digest,
    }
    (Path(__file__).resolve().with_name('debug_unicode_provenance.json')).write_text(json.dumps(provenance, indent=2) + '\n')
    print(json.dumps(provenance, indent=2))


if __name__ == '__main__':
    main()
