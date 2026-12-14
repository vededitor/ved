#!/usr/bin/env python3
"""Prove the approved 20-source extension against an immutable Git baseline.

The established top1000 ranking is kept byte-for-byte. Its 1,000 source path/blob
bindings are checked against the pinned Rust tree; the selected 20 source bytes,
line counts, functions and comments are independently checked. This is not a new
ranking of every Rust blob. Translation claims, supplemental sources, reservations
and production references are examined separately from nonclaim audit metadata.
"""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from audit_top400_coverage import Snapshot, SOURCE_REVISION, is_production_path
from source_inventory import inventory
from verify_after800_batch2_selection import claim_inventory

ROOT = Path(__file__).resolve().parents[1]
BASELINE = '5af09d06037fa71c2a5473ef45d2d3ebc3d164bb'
SELECTION = 'docs/after800_batch3_selection.json'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':')).encode()


def prove(source_root, source_git):
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions')
    manifest = json.loads((repo_path(ROOT, SELECTION)).read_text())
    assert manifest['selection_baseline'] == BASELINE
    assert manifest['source_revision'] == SOURCE_REVISION
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 20
    assert manifest['skipped_ranks'] == [1, 400]
    assert manifest['minimum_rank'] == 401 and manifest['maximum_rank'] == 1000
    selected = manifest['modules']
    assert [row['rank'] for row in selected] == list(range(842, 862))
    for key in ('rank', 'module', 'source_path'):
        assert len({row[key] for row in selected}) == 20, ('duplicate selection', key)
    identity = dict(source_revision=SOURCE_REVISION, selection_baseline=BASELINE,
        skipped_ranks=[1, 400], requested_source_count=20,
        modules=[{key: row[key] for key in ('rank', 'module', 'source_path', 'source_blob')}
                 for row in selected])
    snapshot = Snapshot(BASELINE)
    try:
        ranking = snapshot.read('top1000.txt')
        prefix = snapshot.read('top800.txt')
        provenance_raw = snapshot.read('docs/top1000_ranking.json')
        for path, raw in [('top1000.txt', ranking), ('top800.txt', prefix),
                          ('docs/top1000_ranking.json', provenance_raw)]:
            assert (repo_path(ROOT, path)).read_bytes() == raw, (path, 'ranking changed')
        assert ranking.startswith(prefix)
        provenance = json.loads(provenance_raw)
        assert provenance['source_revision'] == SOURCE_REVISION
        assert provenance['ranking_sha256'] == digest(ranking)
        ranked = [(int(n), int(size), int(lines), path) for n, size, lines, path in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', ranking.decode(), re.M)]
        assert [n for n, _, _, _ in ranked] == list(range(1, 1001))
        details = {row['rank']: row for row in provenance['entries']}
        assert [(size, path) for _, size, _, path in ranked] == sorted(
            [(size, path) for _, size, _, path in ranked], key=lambda pair: (-pair[0], pair[1]))
        tree = subprocess.check_output(['git', '-C', str(source_git), 'ls-tree', '-r', '-z',
                                       '--full-tree', SOURCE_REVISION])
        pinned = {}
        for entry in tree.split(b'\0'):
            if entry:
                metadata, path = entry.split(b'\t', 1)
                _, kind, blob = metadata.split()
                if kind == b'blob':
                    pinned[path.decode()] = blob.decode()
        for n, size, lines, source in ranked:
            row = details[n]
            assert (source, size, lines) == (row['source_path'], row['bytes'], row['lines'])
            assert pinned[source] == row['source_blob']

        claims, metadata, ignored_metadata = claim_inventory(snapshot)
        production = {path: snapshot.read(path) for path in sorted(snapshot.entries)
                      if is_production_path(path)}
        all_v = {path: snapshot.read(path) for path in sorted(snapshot.entries) if path.endswith('.v')}
        # Include unmarked partial ports that cite a full Rust source path.
        for n, _, _, source in ranked:
            if not 400 < n <= 861 or source in claims:
                continue
            for path, raw in production.items():
                if source.encode() in raw:
                    claims.setdefault(source, []).append(dict(kind='production_v_source_reference',
                        file=path, git_blob=snapshot.entries[path]['blob'], sha256=digest(raw)))

        partials = []
        for row in manifest['additional_partial_exclusions']:
            assert row['rank'] in (812, 826)
            source = row['source_path']
            assert ranked[row['rank'] - 1][3] == source
            evidence = []
            for path in row['evidence_files']:
                raw = production[path]
                assert Path(source).name.encode() in raw
                evidence.append(dict(file=path, git_blob=snapshot.entries[path]['blob'], sha256=digest(raw)))
            joined = b'\n'.join(production[path] for path in row['evidence_files'])
            names = (b'generate_merged_env', b'parse_oci_feature_ref') if row['rank'] == 812 else (
                b'fn oid_from_str', b'fn oid_from_bytes', b'fn oid_bytes')
            assert all(name in joined for name in names)
            claims.setdefault(source, []).append(dict(kind='reviewed_basename_partial_translation',
                reason=row['reason'], evidence=evidence))
            partials.append(dict(row, evidence=evidence))
        assert {row['rank'] for row in partials} == {812, 826}
        available = [n for n, _, _, source in ranked if 400 < n <= 861 and source not in claims]
        assert available == [row['rank'] for row in selected], available

        checked = []
        for row in selected:
            source, module, n = row['source_path'], row['module'], row['rank']
            assert source not in claims, (source, claims.get(source))
            assert not any(path.startswith(module + '/') for path in snapshot.entries)
            assert not any(source.encode() in raw or Path(source).name.encode() in raw for raw in all_v.values())
            assert not any(source.encode() in snapshot.read(path) for path in metadata)
            assert row['translation_map'] == f'docs/{module}_translation.json'
            raw = (source_root / source).read_bytes()
            blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
            assert blob == row['source_blob'] == pinned[source] == details[n]['source_blob']
            assert digest(raw) == row['source_sha256']
            assert len(raw) == row['source_bytes'] == details[n]['bytes']
            assert len(raw.splitlines()) == row['source_lines'] == details[n]['lines']
            actual = inventory(source_root / source, **manifest['source_inventory_options'])
            functions = [function for function in actual['functions'] if not function['test_only']]
            assert row['production_function_count'] == len(functions)
            assert row['production_comment_count'] == len(actual['comments'])
            assert row['production_lines'] == actual['production_lines']
            assert row['production_ranges'] == [[section['start_line'], section['end_line']]
                                               for section in actual['production_sections']]
            checked.append(dict({key: row[key] for key in ('rank', 'module', 'source_path', 'source_blob')},
                primary_map_identity_absent=True, manifest_claim_absent=True, reservation_absent=True,
                supplemental_claim_absent=True, production_reference_absent=True,
                basename_reference_absent_in_all_v=True, module_directory_absent=True,
                existing_module_file_count=0, source_bytes_verified=True,
                production_functions=len(functions), production_comments=len(actual['comments']),
                production_lines=actual['production_lines']))
        inputs = ['scripts/verify_after800_batch3_selection.py', 'scripts/audit_top400_coverage.py',
                  'scripts/verify_after800_batch2_selection.py', 'scripts/source_inventory.py',
                  'top800.txt', 'top1000.txt', 'docs/top1000_ranking.json']
        return dict(status='passed', execution_model='read_only_immutable_git_selection_proof',
            source_revision=SOURCE_REVISION, selection_file=SELECTION,
            selection_identity=identity, selection_identity_sha256=digest(canonical(identity)),
            inspected_repository=dict(revision=snapshot.revision, tree=snapshot.tree,
                read_basis='Immutable committed tree and individually verified blobs; current completion statuses do not establish historical eligibility.'),
            checked_file_counts=dict(baseline_git_blobs=len(snapshot.entries),
                claim_metadata_files=len(metadata), ignored_nonclaim_metadata_files=len(ignored_metadata),
                production_v_files=len(production), all_v_files=len(all_v),
                pinned_ranking_source_bindings=1000, selected_source_blobs=20),
            checked_metadata_path_blob_map_sha256=digest(canonical({path:snapshot.entries[path]['blob'] for path in metadata})),
            ranking=dict(file='top1000.txt', sha256=digest(ranking), original_top800_sha256=digest(prefix),
                original_prefix_unchanged=True, source_path_blob_bindings_verified=1000,
                selected_bytes_and_lines_verified=20, freshly_reranked_all_sources=False),
            matches=dict(primary_maps=[], manifest_claims=[], reservations=[], completed_translations=[]),
            modules=checked, additional_partial_exclusions=partials,
            excluded_preceding_sources=[dict(rank=n, source_path=source, claims=claims[source])
                for n, _, _, source in ranked if 800 < n < 842],
            proof_input_fingerprints={path:digest((repo_path(ROOT, path)).read_bytes()) for path in inputs},
            scope='Proves ranks842–861 are the next twenty unclaimed sources after rank400 in the unchanged established ranking; existing primary/supplemental claims, reservations and known partial translations are excluded.')
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--source-git', type=Path, default=ROOT.parent / 'zed-source')
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after800_batch3_selection_proof.json')
    args = parser.parse_args()
    result = prove(args.source_root.resolve(), args.source_git.resolve())
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key:result[key] for key in ('status', 'inspected_repository', 'checked_file_counts', 'matches')}, indent=2))
