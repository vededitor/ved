#!/usr/bin/env python3
"""Reproduce the extended ranking and prove the seventeen sources were unclaimed."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from audit_top400_coverage import Snapshot
from rank_rust_sources import rank

ROOT = Path(__file__).resolve().parents[1]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def references(value, pointer=''):
    if isinstance(value, str):
        if value.endswith('.rs') and value.startswith(('crates/', 'tooling/')):
            yield pointer, value
    elif isinstance(value, list):
        for index, item in enumerate(value):
            yield from references(item, f'{pointer}/{index}')
    elif isinstance(value, dict):
        for key, item in value.items():
            yield from references(item, pointer + '/' + key)


def prove(source_git):
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions.')
    manifest = json.loads((ROOT / 'translations/reports/after800_batch1_selection.json').read_text())
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 17
    assert manifest['request_total_source_count'] == 20
    assert manifest['previous_selected_source_count'] == 3
    assert manifest['skipped_ranks'] == [1, 800]
    baseline = Snapshot(manifest['selection_baseline'])
    try:
        data = (ROOT / 'translations/rankings/top1000.txt').read_bytes()
        prefix = baseline.read('top800.txt')
        assert data.startswith(prefix) and (ROOT / 'translations/rankings/top800.txt').read_bytes() == prefix
        provenance = json.loads((ROOT / 'translations/reports/top1000_ranking.json').read_text())
        assert provenance['source_revision'] == manifest['source_revision']
        assert provenance['ranking_sha256'] == digest(data)
        actual = rank(source_git, manifest['source_revision'])
        rows = [(int(n), int(size), int(lines), path) for n, size, lines, path in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', data.decode(), re.M)]
        assert len(rows) == 1000
        assert [(size, lines, path) for _, size, lines, path in rows] == actual[:1000]
        assert [n for n, _, _, _ in rows] == list(range(1, 1001))
        claims, metadata = {}, []
        for path in sorted(baseline.entries):
            if path.startswith('docs/') and path.endswith('.json'):
                metadata.append(path)
                for pointer, source in references(baseline.json(path)):
                    claims.setdefault(source, []).append(dict(file=path, json_pointer=pointer))
        # Some dependency ports cite only a sibling basename. Keep their
        # reviewed baseline evidence explicit so they cannot be counted again.
        for exclusion in manifest.get('additional_partial_exclusions', []):
            source = exclusion['source_path']
            assert exclusion['rank'] == 812 and source == 'crates/dev_container/src/features.rs'
            for path in exclusion['evidence_files']:
                raw = baseline.read(path)
                assert b'features.rs' in raw
                assert b'generate_merged_env' in raw or b'parse_oci_feature_ref' in raw
                claims.setdefault(source, []).append(dict(file=path,
                    evidence_sha256=digest(raw), reason=exclusion['reason']))
        available = [(n, size, lines, path) for n, size, lines, path in rows
                     if n > 800 and path not in claims]
        selected = manifest['modules']
        assert [row['rank'] for row in selected] == [n for n, _, _, _ in available[:17]]
        for key in ('rank', 'module', 'source_path'):
            assert len({row[key] for row in selected}) == 17, ('Duplicate selection', key)
        ranked = {n: (size, lines, path) for n, size, lines, path in rows}
        details = {row['rank']: row for row in provenance['entries']}
        checked = []
        for row in selected:
            assert ranked[row['rank']] == (row['source_bytes'], row['source_lines'], row['source_path'])
            expected = details[row['rank']]
            assert expected['source_path'] == row['source_path']
            assert expected['source_blob'] == row['source_blob']
            assert expected['bytes'] == row['source_bytes'] and expected['lines'] == row['source_lines']
            assert not any(path.startswith(row['module'] + '/') for path in baseline.entries)
            match = subprocess.run(['git', '-C', str(ROOT), 'grep', '-l', '-F',
                                    row['source_path'], baseline.revision, '--', '*.v', 'docs'],
                                   text=True, capture_output=True)
            assert match.returncode == 1, (row['module'], 'Existing source mention', match.stdout, match.stderr)
            pinned_blob = subprocess.check_output([
                'git', '-C', str(source_git), 'rev-parse', '--verify', '--end-of-options',
                manifest['source_revision'] + ':' + row['source_path']], text=True).strip()
            assert pinned_blob == row['source_blob'], (row['module'], 'Source path/blob binding differs')
            blob = subprocess.check_output(['git', '-C', str(source_git), 'cat-file', 'blob', row['source_blob']])
            assert hashlib.sha1(b'blob ' + str(len(blob)).encode() + b'\0' + blob).hexdigest() == row['source_blob']
            assert len(blob) == row['source_bytes'] and len(blob.splitlines()) == row['source_lines']
            checked.append(dict(rank=row['rank'], module=row['module'], source_path=row['source_path'],
                                source_blob=row['source_blob'], existing_source_claim=False,
                                source_path_binding_verified=True,
                                existing_v_or_document_mention=False, existing_module_directory=False))
        excluded = [dict(rank=n, source_path=path, evidence=claims[path])
                    for n, _, _, path in rows if 800 < n <= selected[-1]['rank'] and path in claims]
        return dict(status='passed', source_revision=manifest['source_revision'],
                    selection_baseline=baseline.revision, baseline_tree=baseline.tree,
                    requested_additional_sources=17, request_total=20,
                    scope_authorization=manifest['scope_authorization'],
                    first800_prefix_unchanged=True, eligible_rust_blob_count=len(actual),
                    reproduced_ranked_blob_count=1000, ranking_sha256=digest(data),
                    provenance_sha256=digest((ROOT / 'translations/reports/top1000_ranking.json').read_bytes()),
                    inspected_metadata_files=len(metadata), excluded_prior_partial_sources=excluded,
                    modules=checked)
    finally:
        baseline.close()


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-git', type=Path, default=ROOT / 'build/upstream-git')
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after800_batch1_selection_proof.json')
    args = parser.parse_args()
    result = prove(args.source_git.resolve())
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in (
        'status', 'requested_additional_sources', 'first800_prefix_unchanged', 'eligible_rust_blob_count')}, indent=2))
