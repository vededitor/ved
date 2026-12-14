#!/usr/bin/env python3
"""Verify that the twenty announced source files were unclaimed at selection."""
import hashlib
import json
from pathlib import Path
import re

from audit_top400_coverage import Snapshot, is_production_path
from verify_after800_batch2_selection import claim_inventory

ROOT = Path(__file__).resolve().parents[1]
BASELINE = '3ff7d02109f690df7980b3936aa716ed4fcdd65d'


def main():
    selection = json.loads((ROOT / 'translations/reports/after800_batch6_selection.json').read_text())
    assert selection['selection_baseline'] == BASELINE
    assert selection['requested_source_count'] == selection['selected_source_count'] == 20
    assert [row['rank'] for row in selection['modules']] == list(range(907, 927))
    snapshot = Snapshot(BASELINE)
    try:
        ranking = snapshot.read('top1000.txt')
        assert (ROOT / 'translations/rankings/top1000.txt').read_bytes() == ranking
        provenance = snapshot.json('docs/top1000_ranking.json')
        assert selection['source_revision'] == provenance['source_revision']
        assert hashlib.sha256(ranking).hexdigest() == provenance['ranking_sha256']
        ranked = {int(n): source for n, _, _, source in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', ranking.decode(), re.M)}
        details = {row['rank']: row for row in provenance['entries']}
        claims, inspected, ignored = claim_inventory(snapshot)
        production = {p: snapshot.read(p) for p in snapshot.entries if is_production_path(p)}
        unrelated = {
            910: ['splitcommit/types.v'],
            913: ['devcontainer/types.v', 'devcontainerjson/types.v', 'settingsjson/types.v'],
        }
        reasons = {
            910: 'The reference names crates/edit_prediction_cli/src/split_commit.rs, a different ranked source.',
            913: 'The references name devcontainer_json.rs and settings_json.rs, not repl/outputs/json.rs.',
        }
        checked = []
        for row in selection['modules']:
            rank, source, module = row['rank'], row['source_path'], row['module']
            expected = details[rank]
            assert source == ranked[rank] == expected['source_path']
            assert (row['source_blob'], row['source_bytes'], row['source_lines']) == (
                expected['source_blob'], expected['bytes'], expected['lines'])
            assert source not in claims, (rank, claims.get(source))
            assert not any(source.encode() in raw for raw in production.values()), rank
            assert not any(path.startswith(module + '/') for path in snapshot.entries), module
            basename = sorted(path for path, raw in production.items()
                              if Path(source).name.encode() in raw)
            assert basename == unrelated.get(rank, []), (rank, basename)
            checked.append(dict(rank=rank, module=module, source_path=source,
                source_blob=row['source_blob'], translation_or_reservation_absent=True,
                full_source_reference_absent=True, module_directory_absent=True,
                reviewed_basename_references=[dict(file=path,
                    git_blob=snapshot.entries[path]['blob']) for path in basename],
                basename_review=reasons.get(rank)))
        report = dict(status='passed', selection_baseline=snapshot.revision,
            baseline_tree=snapshot.tree, source_revision=selection['source_revision'],
            ranking_sha256=hashlib.sha256(ranking).hexdigest(),
            selected_ranks=list(range(907, 927)), claim_metadata_files=len(inspected),
            ignored_nonclaim_metadata_files=len(ignored), production_v_files=len(production),
            modules=checked,
            scope='Immutable-baseline claim and source-reference audit; functions and comments are audited separately against pinned Rust blobs.')
        (ROOT / 'translations/validation/after800_batch6_selection_proof.json').write_text(json.dumps(report, indent=2) + '\n')
        print('Verified twenty unclaimed ranks 907–926 at ' + BASELINE)
    finally:
        snapshot.close()


if __name__ == '__main__':
    main()
