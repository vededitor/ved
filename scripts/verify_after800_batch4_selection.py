#!/usr/bin/env python3
"""Recheck the twenty printed ranks against the immutable pre-translation tree."""
from __future__ import annotations
import hashlib
import json
from pathlib import Path
import re

from audit_top400_coverage import Snapshot, is_production_path
from verify_after800_batch2_selection import claim_inventory

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_RANKS = [*range(862, 876), *range(877, 883)]
BASELINE = 'aa69ab6ba1d75d9302b4ed242261098178544a74'


def main():
    selection = json.loads((ROOT / 'translations/reports/after800_batch4_selection.json').read_text())
    assert selection['selection_baseline'] == BASELINE
    assert selection['requested_source_count'] == selection['selected_source_count'] == 20
    assert [r['rank'] for r in selection['modules']] == EXPECTED_RANKS
    snapshot = Snapshot(BASELINE)
    try:
        ranking = snapshot.read('top1000.txt')
        assert (ROOT / 'translations/rankings/top1000.txt').read_bytes() == ranking
        provenance = snapshot.json('docs/top1000_ranking.json')
        assert selection['source_revision'] == provenance['source_revision']
        assert hashlib.sha256(ranking).hexdigest() == provenance['ranking_sha256']
        parsed = [(int(n), int(size), int(lines), path) for n, size, lines, path in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', ranking.decode(), re.M)]
        assert [r[0] for r in parsed] == list(range(1, 1001))
        claims, inspected, ignored = claim_inventory(snapshot)
        production = {p: snapshot.read(p) for p in snapshot.entries if is_production_path(p)}
        available = []
        checked = []
        excluded = []
        for n, size, lines, source in parsed:
            if not 862 <= n <= 882:
                continue
            full = [p for p, raw in production.items() if source.encode() in raw]
            if source in claims or full:
                excluded.append(dict(rank=n, source_path=source, claims=claims.get(source, []), production_references=full))
                continue
            available.append(n)
        assert available == EXPECTED_RANKS
        assert [r['rank'] for r in excluded] == [876]
        basename_reasons = {
            868: 'Matches are in gpui_web dispatcher code, not the Linux dispatcher.',
            869: 'Matches identify language, language-model and prediction registry sources.',
            870: 'Matches identify other provider/generic completion sources.',
            872: 'Matches identify GPUI core/web window sources and core ElementId dependencies, not the example.',
            874: 'The existing themepreview module explicitly identifies crates/workspace/src/theme_preview.rs.',
        }
        entries = {r['rank']: r for r in provenance['entries']}
        for row in selection['modules']:
            n, source, module = row['rank'], row['source_path'], row['module']
            expected = entries[n]
            assert (source, row['source_blob'], row['source_bytes'], row['source_lines']) == (
                expected['source_path'], expected['source_blob'], expected['bytes'], expected['lines'])
            assert source not in claims
            assert not any(p.startswith(module + '/') for p in snapshot.entries)
            assert not any(source.encode() in raw for raw in production.values())
            basename = [p for p, raw in production.items() if Path(source).name.encode() in raw]
            assert not basename or n in basename_reasons
            checked.append(dict(rank=n, module=module, source_path=source, source_blob=row['source_blob'],
                translation_or_reservation_absent=True, full_source_reference_absent=True,
                module_directory_absent=True,
                reviewed_basename_references=[dict(file=p, git_blob=snapshot.entries[p]['blob']) for p in basename],
                basename_review=basename_reasons.get(n)))
        report = dict(status='passed', selection_baseline=snapshot.revision,
            baseline_tree=snapshot.tree, source_revision=selection['source_revision'],
            ranking_sha256=hashlib.sha256(ranking).hexdigest(), selected_ranks=EXPECTED_RANKS,
            claim_metadata_files=len(inspected), ignored_nonclaim_metadata_files=len(ignored),
            production_v_files=len(production), modules=checked, excluded=excluded,
            scope='Eligibility in the immutable baseline, pinned ranking identity, and reviewed basename references. Source bytes/functions/comments are independently checked by validate_after800_batch4.py.')
        (ROOT / 'translations/validation/after800_batch4_selection_proof.json').write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps({k: report[k] for k in ['status', 'selection_baseline', 'selected_ranks', 'claim_metadata_files', 'production_v_files']}, indent=2))
    finally:
        snapshot.close()


if __name__ == '__main__':
    main()
