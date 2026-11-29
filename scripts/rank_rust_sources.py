#!/usr/bin/env python3
"""Rank tracked Rust source files at the supplied Zed checkout, omitting test files."""
from pathlib import Path
import argparse
import subprocess


def excluded(path):
    item = Path(path)
    parts = {part.lower() for part in item.parts}
    stem = item.stem.lower()
    return bool(parts & {'test', 'tests', 'fixture', 'fixtures', 'test_data', 'test-data'}) or (
        stem in {'test', 'tests', 'test_support'}
        or stem.startswith(('test_', 'tests_'))
        or stem.endswith(('_test', '_tests', '_test_support'))
    )


def rank(root):
    names = subprocess.check_output(
        ['git', '-C', str(root), 'ls-files', '-z', '--', '*.rs']
    ).decode().split('\0')
    rows = []
    for name in names:
        if not name or excluded(name):
            continue
        data = (root / name).read_bytes()
        rows.append((len(data), len(data.splitlines()), name))
    return sorted(rows, key=lambda row: (-row[0], row[2]))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--limit', type=int, default=50)
    args = parser.parse_args()
    revision = subprocess.check_output(
        ['git', '-C', str(args.source), 'rev-parse', 'HEAD'], text=True
    ).strip()
    print('Largest non-test Rust source files in https://github.com/zed-industries/zed')
    print('Source commit: ' + revision)
    print('Order: on-disk byte size descending; path ascending breaks ties.')
    print('Excluded: test/test-support filenames, test directories, and fixtures.')
    print('Inline test modules count toward file size but are excluded from translations.')
    print()
    print(f'{"Rank":>4}  {"Bytes":>10}  {"Lines":>7}  Path')
    for index, (size, lines, path) in enumerate(rank(args.source)[:args.limit], 1):
        print(f'{index:4}  {size:10}  {lines:7}  {path}')
