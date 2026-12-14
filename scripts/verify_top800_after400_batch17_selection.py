#!/usr/bin/env python3
"""Prove the after-400 selection was absent from the immutable starting tree.

This performs no compilation and does not modify any historical manifest. Source
identity follows audit_top400_coverage.py; every examined file is a Git blob from
selection_baseline, independently of current working-tree completion statuses.
"""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
from audit_top400_coverage import (
    PENDING, SOURCE_REVISION, Snapshot, function_entries, inventory, source_identity,
)

ROOT = Path(__file__).resolve().parents[1]
BASELINE = '3fc51903b2dc47a606f465675a130c2911b7cf82'
SELECTION = 'docs/top800_after400_batch17_selection.json'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':')).encode()


def prove():
    if not __debug__:
        raise RuntimeError('Selection proof requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    selected = json.loads((repo_path(ROOT, SELECTION)).read_text())
    assert selected['selection_baseline'] == BASELINE
    assert selected['source_revision'] == SOURCE_REVISION
    assert selected['requested_source_count'] == len(selected['modules']) == 20
    assert selected['skipped_ranks'] == [1, 400]
    assert not set(row['rank'] for row in selected['modules']) & set(selected['excluded_ranks'])
    assert selected['minimum_rank'] == 401 and selected['maximum_rank'] == 800
    identity = dict(source_revision=selected['source_revision'], selection_baseline=BASELINE,
                    skipped_ranks=[1, 400], requested_source_count=20,
                    modules=[{key: row[key] for key in ['rank', 'module', 'source_path', 'source_blob']}
                             for row in selected['modules']])
    for key in ['rank', 'module', 'source_path']:
        assert len({row[key] for row in identity['modules']}) == 20, ('duplicate selection', key)
    sources = {row['source_path'] for row in identity['modules']}
    snapshot = Snapshot(BASELINE)
    try:
        # The established inventory independently validates ranking provenance,
        # source identities and completed/pending records in committed metadata.
        historical = inventory(snapshot, ranking_limit=800)
        ranking = snapshot.read('top800.txt')
        assert ranking == (ROOT / 'translations/rankings/top800.txt').read_bytes(), 'ranking changed since selection'
        ranked = {int(rank): path for rank, path in re.findall(
            r'^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$', ranking.decode(), re.M)}
        provenance = snapshot.json('docs/top800_ranking.json')
        details = {row['rank']: row for row in provenance['entries']}
        metadata = sorted(path for path in snapshot.entries
                          if path.startswith('docs/') and path.endswith('.json'))
        manifests = [path for path in metadata
                     if path.endswith(('/source_manifest.json', '_selection.json'))]
        map_files = [path for path in metadata
                     if path.endswith(('_translation.json', '_translation_map.json'))
                     or path == 'docs/translation_map.json']
        candidates = []
        for path in map_files:
            data = snapshot.json(path)
            if isinstance(data, dict):
                candidates.append((path, '', data))
        manifest_records, reservations = [], []
        for path in manifests:
            data = snapshot.json(path)
            for index, row in enumerate(data.get('modules', [])):
                if not isinstance(row, dict):
                    continue
                pointer = f'/modules/{index}'
                source = source_identity(row)
                record = dict(file=path, json_pointer=pointer, source_path=source,
                              status=row.get('status', 'unspecified'))
                manifest_records.append(record)
                if row.get('status') in PENDING:
                    reservations.append(record)
                if isinstance(row.get('targets'), list) and row['targets']:
                    candidates.append((path, pointer, row))
        primary_records = [dict(file=path, json_pointer=pointer,
                                source_path=source_identity(row),
                                production_function_entries=len(function_entries(row)))
                           for path, pointer, row in candidates
                           if source_identity(row) is not None]
        matching_maps = [row for row in primary_records if row['source_path'] in sources]
        matching_manifests = [row for row in manifest_records if row['source_path'] in sources]
        matching_reservations = [row for row in reservations if row['source_path'] in sources]
        completed = [row for row in historical['covered_sources'] if row['source_path'] in sources]
        assert not matching_maps, ('existing primary source-map identity', matching_maps)
        assert not matching_manifests, ('existing manifest source claim', matching_manifests)
        assert not matching_reservations, ('existing reservation', matching_reservations)
        assert not completed, ('existing completed translation', completed)
        checked = []
        for row in identity['modules']:
            assert 401 <= row['rank'] <= 800
            assert ranked[row['rank']] == row['source_path']
            assert details[row['rank']]['source_blob'] == row['source_blob']
            assert re.fullmatch(r'[a-zA-Z_][a-zA-Z_0-9]*', row['module'])
            existing = sorted(path for path in snapshot.entries if path.startswith(row['module'] + '/'))
            assert not existing, (row['module'], 'module directory existed', existing)
            checked.append(dict(row, primary_map_identity_absent=True,
                                manifest_claim_absent=True, reservation_absent=True,
                                module_directory_absent=True, existing_module_file_count=0))
        metadata_identity = {path: snapshot.entries[path]['blob'] for path in metadata}
        return dict(
            status='passed', execution_model='read_only_immutable_git_selection_proof',
            source_revision=SOURCE_REVISION, selection_file=SELECTION,
            selection_identity=identity, selection_identity_sha256=digest(canonical(identity)),
            inspected_repository=dict(revision=snapshot.revision, tree=snapshot.tree,
                read_basis='Committed Git tree and individually hash-verified blobs; current working-tree completion metadata does not establish historical eligibility.'),
            checked_file_counts=dict(
                baseline_git_blobs=len(snapshot.entries),
                metadata_json_files=len(metadata),
                primary_map_files=len(map_files),
                primary_map_candidate_records=len(candidates),
                primary_source_identity_records=len(primary_records),
                manifest_files=len(manifests),
                manifest_module_records=len(manifest_records),
                reservation_records=len(reservations),
                selected_module_directories=len(checked)),
            checked_metadata_path_blob_map_sha256=digest(canonical(metadata_identity)),
            ranking=historical['ranking'],
            matches=dict(primary_maps=matching_maps, manifest_claims=matching_manifests,
                         reservations=matching_reservations, completed_translations=completed),
            modules=checked,
            proof_input_fingerprints={
                'scripts/verify_top800_after400_batch17_selection.py': digest(Path(__file__).read_bytes()),
                'scripts/audit_top400_coverage.py': digest((ROOT / 'scripts/audit_top400_coverage.py').read_bytes()),
                'top800.txt': digest(ranking),
            },
            scope='Proves all 20 selected rank-401–800 source identities had no primary maps, manifest claims or reservations, and their selected module directories were absent, at the named starting commit. It does not rerun translation or native validation gates.',
        )
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path,
                        default=ROOT / 'translations/validation/top800_after400_batch17_selection_proof.json')
    args = parser.parse_args()
    result = prove()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in
                     ['status', 'inspected_repository', 'checked_file_counts', 'matches']}, indent=2))
