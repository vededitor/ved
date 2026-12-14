#!/usr/bin/env python3
"""Verify that this batch selects only unclaimed sources after rank 600.

The baseline is an immutable Git commit. Current worktree statuses cannot make
an old translation disappear or turn another batch's reservation into new work.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path

from audit_top400_coverage import Snapshot, inventory, source_identity

ROOT = Path(__file__).resolve().parents[1]
SELECTION = 'docs/after600_batch2_selection.json'


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def prove():
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions.')
    manifest = json.loads((repo_path(ROOT, SELECTION)).read_text())
    assert manifest['skipped_ranks'] == [1, 600]
    assert manifest['minimum_rank'] == 601 and manifest['maximum_rank'] == 800
    assert manifest['requested_source_count'] == 20
    selected = manifest['modules']
    assert len(selected) == manifest['selected_source_count']
    for key in ('rank', 'module', 'source_path'):
        assert len({row[key] for row in selected}) == len(selected)

    snapshot = Snapshot(manifest['selection_baseline'])
    try:
        coverage = inventory(snapshot, ranking_limit=800)
        assert coverage['source_revision'] == manifest['source_revision']
        assert snapshot.read('top800.txt') == (ROOT / 'translations/rankings/top800.txt').read_bytes()
        claims = {}
        metadata = []
        for path in sorted(snapshot.entries):
            if not path.startswith('docs/') or not path.endswith('.json'):
                continue
            primary = path.endswith(('_translation.json', '_translation_map.json')) or path == 'docs/translation_map.json'
            selection = path.endswith(('_selection.json', '/source_manifest.json'))
            if not primary and not selection:
                continue
            metadata.append(path)
            record = snapshot.json(path)
            if not isinstance(record, dict):
                continue
            records = [('', record)] if primary else []
            if selection:
                records.extend((f'/modules/{index}', row)
                               for index, row in enumerate(record.get('modules', []))
                               if isinstance(row, dict))
            for pointer, row in records:
                source = source_identity(row)
                if source is not None:
                    claims.setdefault(source, []).append(dict(
                        file=path, json_pointer=pointer, status=row.get('status', 'unspecified')))

        remaining = [row for row in coverage['uncovered_sources'] if 601 <= row['rank'] <= 800]
        eligible = [row for row in remaining if row['source_path'] not in claims]
        eligible_by_rank = {row['rank']: row for row in eligible}
        checked = []
        for row in selected:
            assert 601 <= row['rank'] <= 800
            expected = eligible_by_rank[row['rank']]
            for key in ('source_path', 'source_blob', 'source_bytes', 'source_lines'):
                assert row[key] == expected[key], (row['module'], key)
            assert not any(path.startswith(row['module'] + '/') for path in snapshot.entries), row['module']
            checked.append(dict(rank=row['rank'], module=row['module'],
                                source_path=row['source_path'], source_blob=row['source_blob'],
                                existing_primary_map=False, existing_manifest_claim=False,
                                existing_module_directory=False))
        assert {row['rank'] for row in selected} == set(eligible_by_rank), 'All available in-scope sources must be selected.'
        covered = [row for row in coverage['covered_sources'] if 601 <= row['rank'] <= 800]
        excluded = [dict(row, claims=claims[row['source_path']])
                    for row in remaining if row['source_path'] in claims]
        identities = {path: snapshot.entries[path]['blob'] for path in metadata}
        return dict(
            status='passed', source_revision=manifest['source_revision'],
            selection_baseline=snapshot.revision, baseline_tree=snapshot.tree,
            selection_file=SELECTION, rank_range=[601, 800], skipped_ranks=[1, 600],
            requested_source_count=20, eligible_source_count=len(eligible),
            selected_source_count=len(checked), additional_sources_needed=20-len(checked),
            accepted_completed_source_count=len(covered),
            excluded_existing_claims=excluded, modules=checked,
            inspected_primary_and_manifest_files=len(metadata),
            inspected_metadata_identity_sha256=sha256(json.dumps(identities, sort_keys=True).encode()),
            ranking_sha256=sha256(snapshot.read('top800.txt')),
            limitations='This proves historical selection eligibility and source identities. It does not prove semantic equivalence or native-service integration.'
        )
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after600_batch2_selection_proof.json')
    args = parser.parse_args()
    result = prove()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in (
        'status', 'selection_baseline', 'eligible_source_count', 'additional_sources_needed')}, indent=2))
