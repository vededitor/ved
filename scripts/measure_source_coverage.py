#!/usr/bin/env python3
"""Measure top-100/top-200 Rust source shares at a pinned Zed Git revision.

Full-file counts are exact. The inline-test-module-excluded counts reproduce
source_inventory's span rules and are only an approximation of production code.
Neither metric measures editor functionality or verifies existing translations.
Git blobs must be available locally; the checkout itself may be sparse.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import subprocess

from rank_rust_sources import excluded
from source_inventory import mask_rust


TEST_CFG = r'#\[cfg\((?:test|feature = "test-support"|any\(test, feature = "test-support"\)|all\(test,[^\]]*\))\)\](?:\s*#\[[^\n]*\])*\s*$'
MODULE = re.compile(r'^\s*(?:pub(?:\([^)]*\))?\s+)?mod\s+\w+\s*\{', re.M)


def recognized_module_scope(data):
    # Match Path.read_text() newline handling in source_inventory.inventory().
    original = data.decode('utf-8').replace('\r\n', '\n').replace('\r', '\n')
    code, _comments = mask_rust(original)
    stack = []
    pairs = {}
    for position, character in enumerate(code):
        if character == '{':
            stack.append(position)
        elif character == '}':
            if not stack:
                raise ValueError('source_inventory masking produced an unmatched closing brace')
            pairs[stack.pop()] = position
    if stack:
        raise ValueError('source_inventory masking produced unmatched opening braces')
    test_modules = []
    for match in MODULE.finditer(code):
        prefix_start = max(0, match.start() - 200)
        guard = re.search(TEST_CFG, original[prefix_start:match.start()])
        if guard:
            opening = code.index('{', match.start())
            end = pairs[opening] + 1
            if end < len(original) and original[end] == '\n':
                end += 1
            test_modules.append((prefix_start + guard.start(), end))
    spans = []
    cursor = 0
    for begin, end in sorted(test_modules):
        if begin > cursor:
            spans.append((cursor, begin))
        cursor = max(cursor, end)
    if cursor < len(original):
        spans.append((cursor, len(original)))
    return {
        'production_bytes': sum(len(original[a:b].encode()) for a, b in spans),
        'production_lines': sum(original[a:b].count('\n') for a, b in spans),
        'has_excluded_inline_tests': bool(test_modules),
        'normalized_newlines': original.encode() != data,
    }


def read_rust_sources(root, revision):
    tree = subprocess.check_output(
        ['git', '-C', str(root), 'ls-tree', '-r', '-z', '--full-tree', revision]
    )
    sources = []
    for entry in tree.split(b'\0'):
        if not entry:
            continue
        metadata, raw_path = entry.split(b'\t', 1)
        mode, kind, object_id = metadata.split()
        path = raw_path.decode('utf-8')
        if kind == b'blob' and path.endswith('.rs'):
            sources.append({'path': path, 'mode': mode.decode(), 'sha': object_id.decode()})
    measurements = {}
    environment = dict(os.environ, GIT_NO_LAZY_FETCH='1')
    with subprocess.Popen(
        ['git', '-C', str(root), 'cat-file', '--batch'],
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, env=environment,
    ) as objects:
        try:
            for source in sources:
                object_id = source['sha']
                if object_id in measurements:
                    continue
                objects.stdin.write(object_id.encode() + b'\n')
                objects.stdin.flush()
                header = objects.stdout.readline().split()
                if len(header) != 3 or header[1] != b'blob':
                    raise RuntimeError(
                        f"Cannot read pinned Rust blob {object_id} ({source['path']}). "
                        'Fetch the Rust blobs into the source repository before rerunning; '
                        'automatic per-blob lazy fetching is disabled.'
                    )
                size = int(header[2])
                data = objects.stdout.read(size)
                if len(data) != size or objects.stdout.read(1) != b'\n':
                    raise RuntimeError(f"Incomplete Rust blob: {source['path']}")
                algorithm = 'sha1' if len(object_id) == 40 else 'sha256'
                actual_id = hashlib.new(
                    algorithm, b'blob ' + str(size).encode() + b'\0' + data
                ).hexdigest()
                if actual_id != object_id or header[0].decode() != object_id:
                    raise RuntimeError(f"Git blob hash mismatch: {source['path']}")
                try:
                    scope = recognized_module_scope(data)
                except (ValueError, UnicodeError) as error:
                    raise RuntimeError(f"Cannot inventory {source['path']}: {error}") from error
                measurements[object_id] = {
                    'bytes': size, 'lines': len(data.splitlines()),
                    'newlines': data.count(b'\n'),
                    'sha256': hashlib.sha256(data).hexdigest(), **scope,
                }
        finally:
            objects.stdin.close()
        if objects.wait() != 0:
            raise RuntimeError('git cat-file failed')
    rows = [
        {**source, **measurements[source['sha']], 'eligible': not excluded(source['path'])}
        for source in sources
    ]
    return rows, hashlib.sha256(tree).hexdigest(), len(measurements)


def full_totals(rows):
    return {'files': len(rows), **{
        key: sum(row[key] for row in rows) for key in ('bytes', 'lines', 'newlines')
    }}


def scope_totals(rows):
    return {
        'files': len(rows),
        'full_bytes': sum(row['bytes'] for row in rows),
        'full_lines': sum(row['lines'] for row in rows),
        'production_bytes': sum(row['production_bytes'] for row in rows),
        'production_lines': sum(row['production_lines'] for row in rows),
        'excluded_inline_test_bytes': sum(row['bytes'] - row['production_bytes'] for row in rows),
        'excluded_inline_test_lines': sum(row['lines'] - row['production_lines'] for row in rows),
        'files_with_excluded_inline_tests': sum(row['has_excluded_inline_tests'] for row in rows),
    }


def percentages(groups, metrics):
    return {
        selected: {
            denominator: {
                metric: (100 * groups[selected][metric] / groups[denominator][metric]
                         if groups[denominator][metric] else None)
                for metric in metrics
            }
            for denominator in ('all_tracked_rust', 'ranking_eligible_rust')
        }
        for selected in ('top100', 'top200')
    }


def measure(root, revision):
    commit = subprocess.check_output(
        ['git', '-C', str(root), 'rev-parse', '--verify', '--end-of-options',
         revision + '^{commit}'], text=True,
    ).strip()
    rows, tree_hash, unique_blobs = read_rust_sources(root, commit)
    ranked = sorted((row for row in rows if row['eligible']),
                    key=lambda row: (-row['bytes'], row['path']))
    for rank, row in enumerate(ranked, 1):
        row['rank'] = rank
    groups = {
        'all_tracked_rust': rows,
        'ranking_eligible_rust': ranked,
        'excluded_by_ranking': [row for row in rows if not row['eligible']],
        'top100': ranked[:100], 'top200': ranked[:200],
        'ranks101_to200': ranked[100:200],
    }
    full = {name: full_totals(group) for name, group in groups.items()}
    scope = {name: scope_totals(group) for name, group in groups.items()
             if name != 'excluded_by_ranking'}
    scripts = Path(__file__).resolve().parent
    candidate_keys = ('rank', 'path', 'mode', 'sha', 'bytes', 'lines', 'newlines', 'sha256', 'eligible')
    candidates = {
        f'rank{rank}': {key: ranked[rank - 1][key] for key in candidate_keys}
        if len(ranked) >= rank else None
        for rank in (101, 200)
    }
    return {
        'pinned_commit': commit,
        'definitions': {
            'bytes': 'Git blob byte length, counted separately for each tracked path.',
            'lines': 'len(blob_bytes.splitlines()); includes comments and blank lines.',
            'eligible': 'Uses rank_rust_sources.excluded(): excludes dedicated test/test-support filenames, test directories, and fixtures; inline tests and other eligible tools/benchmarks remain.',
            'ranking': 'Descending full-file byte length; ascending path breaks ties.',
            'production_scope': 'Recognized inline test modules excluded in place, matching source_inventory with include_production_suffix=True and classify_nested_test_cfg=True. Exact scanner-defined counts, approximate production code.',
        },
        'full_file': {
            'groups': full, 'percentages': percentages(full, ('files', 'bytes', 'lines')),
            **candidates,
        },
        'inline_test_module_scope': {
            'approximate_production_code': True,
            'groups': scope,
            'percentages': percentages(scope, ('production_bytes', 'production_lines')),
        },
        'validation': {
            'tracked_rust_paths': len(rows), 'unique_rust_blobs': unique_blobs,
            'git_blob_hashes_verified': True, 'git_tree_sha256': tree_hash,
            'newline_normalization_files': [row['path'] for row in rows if row['normalized_newlines']],
            'line_count_differs_from_newlines': [row['path'] for row in rows if row['lines'] != row['newlines']],
        },
        'script_sha256': {
            name: hashlib.sha256((scripts / name).read_bytes()).hexdigest()
            for name in ('measure_source_coverage.py', 'rank_rust_sources.py', 'source_inventory.py')
        },
        'caveats': [
            'Source size is not editor functionality, completed native integration, placeholder completion, or independently verified translation correctness.',
            'Full-file shares include inline tests. All tracked Rust also includes dedicated tests, fixtures, tools, and other non-editor application code.',
            'The recognized-module scope retains standalone test-only functions/impls, test-only items and branches, and cfg layouts the existing scanner does not recognize.',
            'For example, the current inventory rules do not recognize a cfg(test) module when a multiline item attribute follows its cfg guard.',
            'The inventory normalizes newlines as Path.read_text() does. When newline_normalization_files is nonempty, the scope byte differences also include that normalization.',
            'Existing per-file translation records are not revalidated by this measurement.',
        ],
    }


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='Local pinned Zed Git repository; sparse checkouts work.')
    parser.add_argument('--revision', default='HEAD', help='Git revision to measure (default: HEAD).')
    parser.add_argument('--output', type=Path, help='Write JSON to this file instead of stdout.')
    args = parser.parse_args()
    try:
        result = measure(args.source, args.revision)
        rendered = json.dumps(result, indent=2, ensure_ascii=False) + '\n'
        if args.output:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(rendered)
        else:
            print(rendered, end='')
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, f'{parser.prog}: {error}\n')
