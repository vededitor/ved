#!/usr/bin/env python3
"""Committed physical LOC, lexical line estimates, and primary-source coverage.

No LOC ratio measures feature readiness. Reads immutable Git blobs only; uses
the existing coverage ledger and explicitly documents every scope/filter.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import shlex
import subprocess

from audit_top400_coverage import Snapshot, inventory
from measure_source_coverage import read_rust_sources
from source_inventory import mask_rust

ROOT = Path(__file__).resolve().parents[1]
SOURCE_REVISION = '1ee5d079e0c70319134f3579db345be210b808bb'


def v_comment_spans(text):
    """Small lexical scanner: quotes/raw quotes/backticks, interpolation, nested comments."""
    spans = []
    stack = [('code', '', False, 0)]
    i = 0
    while i < len(text):
        kind, quote, raw, depth = stack[-1]
        if kind == 'string':
            if not raw and text[i] == '\\':
                i += 2
            elif text[i] == quote:
                stack.pop(); i += 1
            elif not raw and quote != '`' and text.startswith('${', i):
                stack.append(('interpolation', '', False, 1)); i += 2
            else:
                i += 1
            continue
        start = i
        if text.startswith('//', i):
            end = text.find('\n', i)
            i = len(text) if end < 0 else end
            spans.append((start, i)); continue
        if text.startswith('/*', i):
            nested = 1; i += 2
            while i < len(text) and nested:
                if text.startswith('/*', i): nested += 1; i += 2
                elif text.startswith('*/', i): nested -= 1; i += 2
                else: i += 1
            spans.append((start, i)); continue
        if text[i] in "'\"`":
            # Ownership lifetime names are identifiers, not unterminated strings.
            lifetime = text[i] == "'" and re.match(r"'[A-Za-z_][A-Za-z_0-9]*(?=[\s,\]])", text[i:])
            previous = ''
            if lifetime:
                cursor = i - 1
                while cursor >= 0 and text[cursor].isspace(): cursor -= 1
                previous = text[cursor] if cursor >= 0 else ''
            if lifetime and (previous == '&' or (previous in ['[', ','] and re.match(r"\s*(?:\]|,\s*')", text[i+len(lifetime[0]):]))):
                i += len(lifetime[0]); continue
            raw = i > 0 and text[i-1] == 'r' and (i < 2 or not (text[i-2].isalnum() or text[i-2] == '_'))
            stack.append(('string', text[i], raw, 0)); i += 1; continue
        if kind == 'interpolation':
            if text[i] == '{': stack[-1] = (kind, quote, raw, depth + 1)
            elif text[i] == '}':
                if depth == 1: stack.pop()
                else: stack[-1] = (kind, quote, raw, depth - 1)
        i += 1
    return spans


def lexical_lines(data, language):
    text = data.decode('utf-8').replace('\r\n', '\n').replace('\r', '\n')
    if language == 'rust':
        _, comments = mask_rust(text)
        spans = [(item['start'], item['end']) for item in comments]
    else:
        spans = v_comment_spans(text)
    stripped = list(text)
    for start, end in spans:
        for i in range(start, end):
            if stripped[i] != '\n': stripped[i] = ' '
    original_lines = text.split('\n'); clean_lines = ''.join(stripped).split('\n')
    if not text or text.endswith('\n'):
        original_lines.pop(); clean_lines.pop()
    result = {'files': 1, 'physical_lines': len(data.splitlines()), 'bytes': len(data),
              'code_lines': 0, 'comment_only_lines': 0, 'blank_lines': 0}
    for original, clean in zip(original_lines, clean_lines):
        key = 'blank_lines' if not original.strip() else 'code_lines' if clean.strip() else 'comment_only_lines'
        result[key] += 1
    if sum(result[k] for k in ('code_lines', 'comment_only_lines', 'blank_lines')) != result['physical_lines']:
        raise RuntimeError('Physical/lexical line partition mismatch')
    return result


def category(path):
    item = Path(path)
    if item.name.endswith('_test.v') or set(item.parts) & {'tests', 'test'}: return 'tests'
    if path.startswith('examples/'): return 'examples'
    if item.name == 'comments.v' or item.name.endswith('_comments.v'): return 'comment_archives'
    if set(item.parts) & {'docs', 'scripts', 'tools', 'build', 'fixtures', 'fixture'}: return 'tooling_support'
    return 'production_and_adapters'


def sum_counts(rows):
    keys = ('files', 'physical_lines', 'bytes', 'code_lines', 'comment_only_lines', 'blank_lines')
    return {key: sum(row[key] for row in rows) for key in keys}


def read_blobs(root, entries):
    with subprocess.Popen(['git', '-C', str(root), 'cat-file', '--batch'], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE) as process:
        for path, sha in entries:
            process.stdin.write(sha.encode() + b'\n'); process.stdin.flush()
            header = process.stdout.readline().split()
            if len(header) != 3 or header[0].decode() != sha or header[1] != b'blob':
                raise RuntimeError('Missing blob: ' + path)
            size = int(header[2]); data = process.stdout.read(size)
            if len(data) != size or process.stdout.read(1) != b'\n': raise RuntimeError('Truncated blob')
            if hashlib.sha1(b'blob ' + str(size).encode() + b'\0' + data).hexdigest() != sha:
                raise RuntimeError('Blob hash mismatch: ' + path)
            yield path, data
        process.stdin.close()
        if process.wait() != 0: raise RuntimeError('git cat-file failed')


def share(rows, covered):
    selected = [row for row in rows if row['path'] in covered]
    lines = sum(row['lines'] for row in rows)
    selected_lines = sum(row['lines'] for row in selected)
    scope = sum(row['production_lines'] for row in rows)
    selected_scope = sum(row['production_lines'] for row in selected)
    return {'covered_files': len(selected), 'total_files': len(rows),
            'file_percent': round(100 * len(selected) / len(rows), 6) if rows else 0,
            'covered_full_rust_lines': selected_lines, 'total_full_rust_lines': lines,
            'full_rust_line_percent': round(100 * selected_lines / lines, 6) if lines else 0,
            'covered_recognized_production_lines': selected_scope, 'total_recognized_production_lines': scope,
            'recognized_production_line_percent': round(100 * selected_scope / scope, 6) if scope else 0}


def measure(source_root, revision):
    snapshot = Snapshot(revision)
    try:
        audited = inventory(snapshot)
        source_rows, tree_hash, unique_blobs = read_rust_sources(source_root, SOURCE_REVISION)
        source_by_path = {row['path']: row for row in source_rows}
        covered = {row['source_path'] for row in audited['covered_sources']}
        outside = [row for row in audited['excluded_primary_candidates'] if row['reason'] == 'Primary source is outside the pinned top400']
        # A new outside-top400 map requires explicit evidence review; never
        # silently discard it or add its lines to published primary coverage.
        if outside:
            raise RuntimeError('Outside-top400 primary maps require evidence review: ' + ', '.join(r['record'] for r in outside))
        ranking = sorted(audited['covered_sources'] + audited['uncovered_sources'], key=lambda row: row['rank'])
        scopes = {}
        for name, first, last in [('top400', 1, 400), ('ranks1_to300', 1, 300), ('ranks301_to400', 301, 400)]:
            rows = [row for row in ranking if first <= row['rank'] <= last]
            for row in rows:
                actual = source_by_path[row['source_path']]
                if actual['sha'] != row['source_blob'] or actual['lines'] != row['source_lines']:
                    raise RuntimeError('Ranking/source mismatch: ' + row['source_path'])
            scopes[name] = share([source_by_path[row['source_path']] for row in rows], covered)
            scopes[name]['remaining_ranks'] = [row['rank'] for row in rows if row['source_path'] not in covered]
        source_lexical = {}
        for path, data in read_blobs(source_root, [(row['path'], row['sha']) for row in source_rows]):
            source_lexical[path] = lexical_lines(data, 'rust')
        groups = {}
        for path in sorted(snapshot.entries):
            if path.endswith('.v'):
                groups.setdefault(category(path), []).append(lexical_lines(snapshot.read(path), 'v'))
        target_groups = {name: sum_counts(rows) for name, rows in groups.items()}
        eligible = [row for row in source_rows if row['eligible']]
        generated = [row for row in eligible if set(Path(row['path']).parts) & {'generated', 'gen', 'target'} or Path(row['path']).name.endswith(('_generated.rs', '.generated.rs'))]
        generated_paths = {row['path'] for row in generated}
        filtered = [row for row in eligible if row['path'] not in generated_paths]
        helpers = ['measure_translation_progress.py', 'audit_top400_coverage.py', 'measure_source_coverage.py', 'rank_rust_sources.py', 'source_inventory.py']
        return {
            'status': 'measured_committed_primary_source_inventory',
            'source_commit': SOURCE_REVISION, 'target_commit': snapshot.revision, 'target_tree': snapshot.tree,
            'source': {
                'all_tracked_rust': sum_counts(list(source_lexical.values())),
                'production_path_filter_approximation': sum_counts([source_lexical[row['path']] for row in filtered]),
                'recognized_inline_test_excluded_lines_after_path_filter': sum(row['production_lines'] for row in filtered),
                'excluded_test_fixture_support_paths': [row['path'] for row in source_rows if not row['eligible']],
                'excluded_generated_paths': sorted(generated_paths),
            },
            'target': {'all_tracked_v': sum_counts(list(target_groups.values())), 'categories': target_groups,
                       'ownership_fixture_text_files': sum(path.endswith('.v.txt') for path in snapshot.entries)},
            'primary_source_coverage': {
                'top400': scopes,
                'direct_primary_maps_outside_top400': {'candidate_records': 0, 'accepted_unique_source_paths': 0},
                'whole_project': share(source_rows, covered),
                'production_path_filter_approximation': share(filtered, covered),
                'covered_source_paths': sorted(covered),
            },
            'definitions': {
                'physical_lines': 'len(committed Git blob bytes.splitlines()); comments, blanks and inline tests included; each tracked path counted separately.',
                'lexical_lines': 'Estimates partition physical lines into blank (original line.strip empty), code (nonwhitespace remains after removing comment spans), or comment-only. Mixed code/comment lines count as code. Strings, including multiline string content, count as code. No AST or conditional compilation is evaluated.',
                'rust_lexical_method': 'Existing source_inventory.mask_rust comment spans, including nested block comments and string/character/raw-string skipping. Only comments are removed for this metric; string tokens are retained.',
                'v_lexical_method': 'Small scanner in this script handles //, nested /* */, quoted/raw-quoted/backtick strings, escapes, ${} interpolation, and apostrophe lifetimes. It is a lexical estimate, not a compiler tokenizer.',
                'rust_path_filter': 'rank_rust_sources.excluded(): case-insensitive components test/tests/fixture/fixtures/test_data/test-data; stems test/tests/test_support, prefixes test_/tests_, suffixes _test/_tests/_test_support. Additionally exclude case-sensitive components generated/gen/target and filenames ending _generated.rs or .generated.rs.',
                'recognized_production_lines': 'measure_source_coverage.recognized_module_scope removes recognized inline modules guarded by cfg(test), cfg(feature = "test-support"), cfg(any(test, feature = "test-support")), or cfg(all(test,...)). Counts normalized LF characters. Standalone test-only items and unrecognized cfg forms remain; approximate production scope.',
                'target_categories': 'Precedence: *_test.v or directory test/tests => tests; examples/ => examples; comments.v or *_comments.v => comment_archives; any docs/scripts/tools/build/fixtures/fixture component => tooling_support; other tracked .v => production_and_adapters.',
                'primary_coverage': 'Unique pinned Rust paths with accepted committed primary function maps, completion evidence, and committed V production code under audit_top400_coverage. Auxiliary maps and reservations excluded. Direct maps outside top400 reported separately (none in this snapshot).',
                'full_rust_line_percent': 'Full-file Rust lines belonging to covered primary paths divided by all Rust lines in that scope; includes inline tests that translations may exclude.',
            },
            'validation': {'git_blob_hashes_verified': True, 'all400_ranking_blobs_and_lines_verified': True,
                           'source_tree_listing_sha256': tree_hash, 'unique_rust_blobs': unique_blobs,
                           'script_sha256': {name: hashlib.sha256((ROOT / 'scripts' / name).read_bytes()).hexdigest() for name in helpers}},
            'limitations': [
                'No metric here measures a running editor, native integration, implemented dependencies, functional readiness, or verified translation correctness.',
                'V/Rust LOC ratios are deliberately not used as completion percentages. V production/adapter candidates include supporting translations and compileable placeholders.',
                'Primary-map coverage excludes uncommitted work and can undercount auxiliary translations or code without accepted provenance. Historical map correctness is not rerun.',
                'Generated content without an exact matching path is retained. Path-filtered and recognized-inline-test scopes are labeled production approximations, not exact compiler-selected production.',
                'Lexical code/comment/blank counts are estimates from the documented scanners; physical lines and committed blob identities are exact.',
            ],
        }
    finally:
        snapshot.close()


def markdown(report, title, output_path, markdown_path):
    lines = ['# ' + title, '',
             f"Rust: `{report['source_commit']}`. V: `{report['target_commit']}`.", '',
             '## Source volume', '',
             '| Scope | Files | Physical lines | Code estimate | Comment-only estimate | Blank estimate |',
             '|---|---:|---:|---:|---:|---:|']
    rows = [('All tracked Rust', report['source']['all_tracked_rust']),
            ('Rust after test/fixture/support/generated path filter', report['source']['production_path_filter_approximation']),
            ('All tracked V', report['target']['all_tracked_v'])]
    rows.extend(('V: ' + name.replace('_', ' '), row) for name, row in report['target']['categories'].items())
    for name, row in rows:
        lines.append(f"| {name} | {row['files']:,} | {row['physical_lines']:,} | {row['code_lines']:,} | {row['comment_only_lines']:,} | {row['blank_lines']:,} |")
    lines += ['', 'Physical counts are exact committed Git-blob line counts. Code/comment/blank partitions are lexical estimates: blank original lines remain blank, nonblank lines containing any non-comment text count as code, and remaining lines count as comment-only. Mixed code/comment lines count as code; strings remain code. The JSON documents the scanners and exact category rules.', '',
              f"Ownership fixtures stored as `.v.txt` are excluded from `.v` totals: {report['target']['ownership_fixture_text_files']:,} tracked files.", '',
              '## Published primary-source coverage', '',
              '| Scope | Covered Rust files | File share | Full-file Rust line share | Inline-test-excluded line share |',
              '|---|---:|---:|---:|---:|']
    scopes = list(report['primary_source_coverage']['top400'].items())
    scopes.append(('whole_project', report['primary_source_coverage']['whole_project']))
    scopes.append(('production_path_filter_approximation', report['primary_source_coverage']['production_path_filter_approximation']))
    for name, row in scopes:
        lines.append(f"| {name.replace('_', ' ')} | {row['covered_files']} / {row['total_files']} | {row['file_percent']:.2f}% | {row['covered_full_rust_lines']:,} / {row['total_full_rust_lines']:,} ({row['full_rust_line_percent']:.2f}%) | {row['recognized_production_line_percent']:.2f}% |")
    remaining = report['primary_source_coverage']['top400']['ranks301_to400']['remaining_ranks']
    lines += ['', f"After the explicit Rust path filter and removal of recognized inline test modules, the approximate production scope has {report['source']['recognized_inline_test_excluded_lines_after_path_filter']:,} physical lines. The code/comment estimates above retain inline tests because they describe full files.", '',
              '**Direct primary maps outside top400:** zero in the accepted metadata schemas at this commit. Auxiliary translations do not establish additional completed primary-source paths.', '',
              f"**Remaining ranks 301–400:** {', '.join(map(str, remaining))} ({len(remaining)} files).", '',
              '## Scope and interpretation', '',
              'The primary ledger requires pinned source identity, production function mappings, completion evidence, and committed V production code. Duplicate maps count once; pending work and reservations are excluded. Whole-project shares apply those same accepted source paths to the complete upstream Rust tree.', '',
              'Full-file line weighting includes inline tests that production translations commonly exclude. The separate inline-test metric removes only modules recognized by the existing scope scanner. Standalone test-only items, unrecognized cfg forms, and test branches can remain. The path filter and scanner are explicit approximations of production scope, not a compiler configuration.', '',
              f"The exact generated-path filter matches {len(report['source']['excluded_generated_paths'])} files; generated content without one of those path patterns remains counted.", '',
              'V production/adapters include supporting translations and compileable placeholders. Comment archives are separated by the filename rule `comments.v` / `*_comments.v`. V line count divided by Rust line count is not presented as completion. These metrics do not establish functional editor readiness or revalidate historical translations.', '',
              '## Reproduce', '', '```sh',
              'python3 scripts/measure_translation_progress.py ../zed-source \\',
              f"  --target-revision {report['target_commit']} \\",
              f"  --title {shlex.quote(title)} \\",
              f"  --output {shlex.quote(str(output_path))} \\",
              f"  --markdown {shlex.quote(str(markdown_path))}", '```', '']
    return '\n'.join(lines)


def scanner_controls():
    rust = lexical_lines(b'// comment\nlet s = r#"// literal"#;\n/* a\n /* nested */\n*/\n\n', 'rust')
    assert (rust['code_lines'], rust['comment_only_lines'], rust['blank_lines']) == (1, 4, 1)
    v = lexical_lines(b'''// heading
value := r'// literal /* string */'
other := 'before ${call("quoted // text")} after' // end
fn borrow(x &'a string) &'a string { return x } // end

''', 'v')
    assert (v['code_lines'], v['comment_only_lines'], v['blank_lines']) == (3, 1, 1)
    multiline = lexical_lines(b"value := 'line\n// literal\nend'\n// comment\n", 'v')
    assert (multiline['code_lines'], multiline['comment_only_lines']) == (3, 1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--target-revision', required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--markdown', type=Path)
    parser.add_argument('--title', default='Translation progress before after-300 batch eight')
    args = parser.parse_args()
    scanner_controls()
    result = measure(args.source, args.target_revision)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2, ensure_ascii=False) + '\n')
    if args.markdown:
        args.markdown.parent.mkdir(parents=True, exist_ok=True)
        args.markdown.write_text(markdown(result, args.title, args.output, args.markdown))
    print(json.dumps({'source_commit': result['source_commit'], 'target_commit': result['target_commit'],
                      'rust': result['source']['all_tracked_rust'], 'v': result['target']['all_tracked_v'],
                      'top400_covered': result['primary_source_coverage']['top400']['top400']['covered_files'],
                      'after300_covered': result['primary_source_coverage']['top400']['ranks301_to400']['covered_files'],
                      'output': str(args.output)}, indent=2))


if __name__ == '__main__':
    main()
