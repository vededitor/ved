#!/usr/bin/env python3
"""Rank Rust blobs at a Zed revision, omitting dedicated test/support files.

Reading Git objects keeps the ranking pinned and supports sparse checkouts.
"""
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


def rank(root, revision='HEAD'):
    tree = subprocess.check_output(
        ['git', '-C', str(root), 'ls-tree', '-r', '-z', '--full-tree', revision]
    )
    sources = []
    for entry in tree.split(b'\0'):
        if not entry:
            continue
        metadata, raw_name = entry.split(b'\t', 1)
        _, kind, object_id = metadata.split()
        name = raw_name.decode()
        if kind == b'blob' and name.endswith('.rs') and not excluded(name):
            sources.append((object_id, name))
    rows = []
    with subprocess.Popen(
        ['git', '-C', str(root), 'cat-file', '--batch'],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
    ) as objects:
        for object_id, name in sources:
            objects.stdin.write(object_id + b'\n')
            objects.stdin.flush()
            header = objects.stdout.readline().split()
            if len(header) != 3 or header[1] != b'blob':
                raise RuntimeError(f'Cannot read pinned Rust blob: {name}')
            size = int(header[2])
            data = objects.stdout.read(size)
            if len(data) != size or objects.stdout.read(1) != b'\n':
                raise RuntimeError(f'Incomplete pinned Rust blob: {name}')
            rows.append((len(data), len(data.splitlines()), name))
        objects.stdin.close()
        if objects.wait() != 0:
            raise RuntimeError('git cat-file failed')
    return sorted(rows, key=lambda row: (-row[0], row[2]))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--limit', type=int, default=200)
    parser.add_argument('--revision', default='HEAD',
                        help='Pinned Git revision to rank (default: HEAD).')
    args = parser.parse_args()
    if args.limit < 1:
        parser.error('--limit must be positive')
    revision = subprocess.check_output(
        ['git', '-C', str(args.source), 'rev-parse', '--verify',
         '--end-of-options', args.revision + '^{commit}'], text=True
    ).strip()
    print('Largest non-test Rust source files in https://github.com/zed-industries/zed')
    print('Source commit: ' + revision)
    print('Order: on-disk byte size descending; path ascending breaks ties.')
    print('Excluded: test/test-support filenames, test directories, and fixtures.')
    print('Inline test modules count toward file size but are excluded from translations.')
    print()
    print(f'{"Rank":>4}  {"Bytes":>10}  {"Lines":>7}  Path')
    for index, (size, lines, path) in enumerate(rank(args.source, revision)[:args.limit], 1):
        print(f'{index:4}  {size:10}  {lines:7}  {path}')
