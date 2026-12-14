#!/usr/bin/env python3
"""Prove the next twenty ownership-port reservations at an immutable baseline.

Ranking, provenance, coverage, validation and selection-proof documents list
unselected sources too. They are deliberately not translation-claim inputs.
Actual translation maps, selected manifest rows, upstream source declarations,
and production V references are inspected separately. Basename-only references
require the explicit, reproducible manual decisions in the selection manifest.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

from audit_top400_coverage import Snapshot, is_production_path, source_identity
from rank_rust_sources import rank
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
SELECTION = 'docs/after800_batch2_selection.json'
SOURCE_REVISION = '1ee5d079e0c70319134f3579db345be210b808bb'
BASELINE = '997b8e550d0719aefa71d797efb23d84c657bf82'
INVENTORY_OPTIONS = dict(include_production_suffix=True, include_const_fns=True,
    classify_nested_test_cfg=True, include_qualified_fns=True,
    classify_test_attributes=True, classify_multiline_test_attributes=True)
NONCLAIM_STATUSES = {'excluded', 'unclaimed', 'available', 'not_selected', 'cancelled', 'released'}


def sha256(data):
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


def claim_inventory(snapshot):
    claims, inspected, ignored = {}, [], []
    for path in sorted(snapshot.entries):
        if not path.startswith('docs/') or not path.endswith('.json'):
            continue
        primary = path.endswith(('_translation.json', '_translation_map.json')) or path == 'docs/translation_map.json'
        selection = path.endswith(('_selection.json', '/source_manifest.json'))
        upstream = path.endswith('_upstream.json')
        if not (primary or selection or upstream):
            ignored.append(path)
            continue
        inspected.append(path)
        record = snapshot.json(path)
        assert isinstance(record, dict), path
        if primary or upstream:
            primary_source = source_identity(record)
            for pointer, source in references(record):
                if source == primary_source:
                    kind = 'primary_translation' if primary else 'upstream_source_declaration'
                else:
                    kind = 'supplemental_translation' if primary else 'supplemental_upstream_source'
                claims.setdefault(source, []).append(dict(file=path,
                    json_pointer=pointer, kind=kind, status=record.get('status', 'unspecified')))
        else:
            for index, row in enumerate(record.get('modules', [])):
                assert isinstance(row, dict), (path, index)
                source = source_identity(row)
                status = row.get('status', 'unspecified')
                if source and status not in NONCLAIM_STATUSES:
                    claims.setdefault(source, []).append(dict(file=path,
                        json_pointer=f'/modules/{index}', kind='selected_manifest_row', status=status))
    return claims, inspected, ignored


def prove(source_git):
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions.')
    manifest = json.loads((repo_path(ROOT, SELECTION)).read_text())
    assert manifest['selection_baseline'] == BASELINE
    assert manifest['source_revision'] == SOURCE_REVISION
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 20
    assert manifest['skipped_ranks'] == [1, 600]
    assert manifest['minimum_rank'] == 601 and manifest['maximum_rank'] == 1000
    assert manifest['source_inventory_options'] == INVENTORY_OPTIONS
    snapshot = Snapshot(BASELINE)
    try:
        ranking = snapshot.read('top1000.txt')
        assert (ROOT / 'translations/rankings/top1000.txt').read_bytes() == ranking
        assert (ROOT / 'translations/rankings/top800.txt').read_bytes() == snapshot.read('top800.txt')
        assert ranking.startswith(snapshot.read('top800.txt'))
        provenance_raw = snapshot.read('docs/top1000_ranking.json')
        assert (ROOT / 'translations/reports/top1000_ranking.json').read_bytes() == provenance_raw
        provenance = json.loads(provenance_raw)
        assert provenance['source_revision'] == SOURCE_REVISION
        assert provenance['ranking_sha256'] == sha256(ranking)
        ranked = [(int(n), int(size), int(lines), path) for n, size, lines, path in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', ranking.decode(), re.M)]
        assert [n for n, _, _, _ in ranked] == list(range(1, 1001))
        reproduced = rank(source_git, SOURCE_REVISION)
        assert [(size, lines, path) for _, size, lines, path in ranked] == reproduced[:1000]
        details = {row['rank']: row for row in provenance['entries']}
        rank_by_source = {path: n for n, _, _, path in ranked}
        claims, metadata, ignored_metadata = claim_inventory(snapshot)
        production = {path: snapshot.read(path) for path in sorted(snapshot.entries)
                      if is_production_path(path)}
        basename_mentions, full_mentions = {}, {}
        for n, _, _, source in ranked:
            if n <= 600:
                continue
            full = [path for path, raw in production.items() if source.encode() in raw]
            basename = [path for path, raw in production.items() if Path(source).name.encode() in raw]
            full_mentions[source] = full
            basename_mentions[source] = basename
            for path in full:
                claims.setdefault(source, []).append(dict(file=path,
                    kind='production_v_source_reference', evidence_sha256=sha256(production[path])))

        partials = []
        for row in manifest['additional_partial_exclusions']:
            source = row['source_path']
            assert rank_by_source[source] == row['rank']
            evidence = []
            for path in row['evidence_files']:
                assert path in basename_mentions[source], (source, path)
                raw = production[path]
                assert re.search(rb'(?m)^(?:pub\s+)?fn\s', raw), path
                evidence.append(dict(file=path, git_blob=snapshot.entries[path]['blob'], sha256=sha256(raw)))
            if row['rank'] == 812:
                assert source == 'crates/dev_container/src/features.rs'
                joined = b'\n'.join(production[path] for path in row['evidence_files'])
                assert b'generate_merged_env' in joined and b'parse_oci_feature_ref' in joined
            elif row['rank'] == 826:
                assert source == 'crates/git/src/git.rs'
                joined = b'\n'.join(production[path] for path in row['evidence_files'])
                assert all(name in joined for name in (b'fn oid_from_str', b'fn oid_from_bytes', b'fn oid_bytes'))
            else:
                raise AssertionError(('Unreviewed partial exclusion', row['rank']))
            claims.setdefault(source, []).append(dict(kind='reviewed_basename_partial_translation',
                reason=row['reason'], evidence=evidence))
            partials.append(dict(rank=row['rank'], source_path=source,
                                 reason=row['reason'], evidence=evidence))
        assert {row['rank'] for row in partials} == {812, 826}

        available = [(n, size, lines, path) for n, size, lines, path in ranked
                     if n > 600 and path not in claims]
        assert not any(n <= 800 for n, _, _, _ in available), 'An unclaimed source remains in the original range.'
        selected = manifest['modules']
        assert len(selected) == 20
        assert [row['rank'] for row in selected] == [n for n, _, _, _ in available[:20]]
        for key in ('rank', 'module', 'source_path'):
            assert len({row[key] for row in selected}) == 20, ('Duplicate selection', key)
        reviewed = {row['source_path']: row for row in manifest['reviewed_nonclaim_basename_mentions']}
        assert len(reviewed) == len(manifest['reviewed_nonclaim_basename_mentions'])
        assert set(reviewed) == {row['source_path'] for row in selected if basename_mentions[row['source_path']]}

        checked = []
        with tempfile.TemporaryDirectory(prefix='after800_batch2_inventory_', dir=ROOT / 'build') as temporary:
            for row in selected:
                n, source, module = row['rank'], row['source_path'], row['module']
                expected = details[n]
                for key, expected_key in (('source_path', 'source_path'), ('source_blob', 'source_blob'),
                                          ('source_bytes', 'bytes'), ('source_lines', 'lines')):
                    assert row[key] == expected[expected_key], (module, key)
                assert row['ranking_file'] == 'top1000.txt'
                assert row['translation_map'] == f'docs/{module}_translation.json'
                assert not any(path.startswith(module + '/') for path in snapshot.entries), module
                assert not full_mentions[source], (module, 'Unreviewed full source-path reference')
                nonclaim_evidence = []
                if source in reviewed:
                    decision = reviewed[source]
                    assert decision['rank'] == n
                    assert sorted(path for path in decision['evidence_files'] if path in production) == basename_mentions[source], (module, 'Basename evidence changed')
                    for path in decision['evidence_files']:
                        raw_evidence = snapshot.read(path)
                        assert Path(source).name.encode() in raw_evidence, (module, path)
                        nonclaim_evidence.append(dict(file=path, git_blob=snapshot.entries[path]['blob'],
                            sha256=sha256(raw_evidence), production_file=path in production))
                pinned = subprocess.check_output(['git', '-C', str(source_git), 'rev-parse', '--verify',
                    '--end-of-options', SOURCE_REVISION + ':' + source], text=True).strip()
                assert pinned == row['source_blob'], (module, 'Source path/blob binding changed')
                raw = subprocess.check_output(['git', '-C', str(source_git), 'cat-file', 'blob', pinned])
                assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == pinned
                assert len(raw) == row['source_bytes'] and len(raw.splitlines()) == row['source_lines']
                assert sha256(raw) == row['source_sha256']
                source_file = Path(temporary) / f'{n}.rs'
                source_file.write_bytes(raw)
                source_inventory = inventory(source_file, **INVENTORY_OPTIONS)
                functions = [function for function in source_inventory['functions'] if not function['test_only']]
                ranges = [[section['start_line'], section['end_line']]
                          for section in source_inventory['production_sections']]
                assert row['production_function_count'] == len(functions)
                assert row['production_comment_count'] == len(source_inventory['comments'])
                assert row['production_lines'] == source_inventory['production_lines']
                assert row['production_ranges'] == ranges
                # Query macros contain generated `$id` methods rather than
                # literal Rust function names; zero inventory functions do not
                # mean that this source has no production logic to translate.
                macro_names = re.findall(r'(?m)^macro_rules!\s+(\w+)', raw.decode())
                checked.append(dict(rank=n, module=module, source_path=source, source_blob=pinned,
                    source_sha256=sha256(raw), source_path_binding_verified=True,
                    existing_translation_or_manifest_claim=False, existing_module_directory=False,
                    full_production_v_path_references=[], reviewed_basename_references=nonclaim_evidence,
                    basename_review_reason=reviewed[source]['reason'] if source in reviewed else None,
                    production_function_count=len(functions), production_comment_count=len(source_inventory['comments']),
                    production_lines=source_inventory['production_lines'], production_ranges=ranges,
                    literal_function_inventory=functions, source_macro_definitions=macro_names,
                    production_comments_sha256=sha256(json.dumps(source_inventory['comments'], sort_keys=True).encode())))

        examined = [dict(rank=n, source_path=path, claims=claims[path])
                    for n, _, _, path in ranked if 600 < n <= selected[-1]['rank'] and path in claims]
        metadata_identity = {path: snapshot.entries[path]['blob'] for path in metadata}
        return dict(status='passed', source_revision=SOURCE_REVISION, selection_baseline=snapshot.revision,
            baseline_tree=snapshot.tree, selection_file=SELECTION, skipped_ranks=[1, 600],
            requested_source_count=20, selected_source_count=20,
            selected_ranks=[row['rank'] for row in selected], original_range_unclaimed_sources=[],
            original_range_claimed_or_reserved_count=sum(601 <= row['rank'] <= 800 for row in examined),
            first800_prefix_unchanged=True, eligible_rust_blob_count=len(reproduced),
            reproduced_ranked_blob_count=1000, ranking_sha256=sha256(ranking),
            ranking_provenance_sha256=sha256(provenance_raw),
            claim_policy='Only translation maps, selected manifest rows, upstream declarations, and reviewed production-code evidence create claims. Ranking/provenance/coverage/validation/proof documents do not.',
            inspected_claim_metadata_files=len(metadata), ignored_nonclaim_metadata_files=len(ignored_metadata),
            inspected_metadata_identity_sha256=sha256(json.dumps(metadata_identity, sort_keys=True).encode()),
            inspected_production_v_files=len(production), reviewed_partial_exclusions=partials,
            excluded_prior_sources=examined, source_inventory_options=INVENTORY_OPTIONS, modules=checked,
            limitations='Historical eligibility and exact source inventories do not establish completed translation, semantic equivalence, native integration, or absence of uncited code copies.')
    finally:
        snapshot.close()


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Selection verification requires Python assertions.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-git', type=Path, default=ROOT / 'build/upstream-git')
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after800_batch2_selection_proof.json')
    arguments = parser.parse_args()
    result = prove(arguments.source_git.resolve())
    arguments.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in ('status', 'selection_baseline',
        'selected_ranks', 'original_range_claimed_or_reserved_count', 'eligible_rust_blob_count')}, indent=2))
