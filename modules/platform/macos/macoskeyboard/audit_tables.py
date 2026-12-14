#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Compare the translated keyboard tables with a supplied pinned Rust source."""
from pathlib import Path
import ast
import json
import re
import sys

source = Path(sys.argv[1]).read_text()
module = Path(__file__).resolve().parent

def sections(text, pattern):
    starts = list(re.finditer(pattern, text))
    for i, match in enumerate(starts):
        end = starts[i + 1].start() if i + 1 < len(starts) else len(text)
        yield match.group(1), text[match.end():end]

pair_pattern = r"\(\s*('(?:\\.|[^'\\])')\s*,\s*('(?:\\.|[^'\\])')\s*\)"
expected = {}
for name, body in sections(source, r'"(com\.apple\.keylayout\.[^"]+)"\s*=>\s*&\['):
    expected[name] = [(ord(ast.literal_eval(a)), ord(ast.literal_eval(b)))
                      for a, b in re.findall(pair_pattern, body)]
    assert len(expected[name]) == len({key for key, _ in expected[name]})

actual = {}
for name, body in sections((module / 'key_equivalents.v').read_text(),
                           r"'(com\.apple\.keylayout\.[^']+)'\s*\{"):
    actual[name] = [(int(a), int(b)) for a, b in re.findall(
        r'rune\((\d+)\)\s*:\s*rune\((\d+)\)', body)]
assert actual == expected, 'numeric V tables differ from the supplied Rust source'

fixture = {}
for line in (module / 'key_equivalents.tsv').read_text().splitlines():
    name, keys, values = line.split('\t')
    assert len(keys) == len(values)
    fixture[name] = [(ord(a), ord(b)) for a, b in zip(keys, values)]
assert fixture == expected, 'readable fixture differs from the supplied Rust source'
assert len(expected) == 59 and sum(map(len, expected.values())) == 1282
print(json.dumps({'passed': True, 'layouts': len(expected),
                  'pairs': sum(map(len, expected.values()))}))
