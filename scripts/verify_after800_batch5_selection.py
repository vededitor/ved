#!/usr/bin/env python3
"""Prove the twenty printed selections against their immutable baseline."""
import hashlib
import json
from pathlib import Path
import re

from audit_top400_coverage import Snapshot, is_production_path
from verify_after800_batch2_selection import claim_inventory

ROOT = Path(__file__).resolve().parents[1]
BASELINE = 'd82eff46af2f3ba70b94cc3646ca6f8249a713b7'
EXPECTED = [883, 885, 887, 888, 889, 890, 891, 892, 893, 894,
            895, 897, 898, 900, 901, 902, 903, 904, 905, 906]


def main():
    selection = json.loads((ROOT / 'translations/reports/after800_batch5_selection.json').read_text())
    assert selection['selection_baseline'] == BASELINE
    assert selection['requested_source_count'] == selection['selected_source_count'] == 20
    assert [r['rank'] for r in selection['modules']] == EXPECTED
    snapshot = Snapshot(BASELINE)
    try:
        ranking = snapshot.read('top1000.txt')
        assert (ROOT / 'translations/rankings/top1000.txt').read_bytes() == ranking
        provenance = snapshot.json('docs/top1000_ranking.json')
        assert selection['source_revision'] == provenance['source_revision']
        assert hashlib.sha256(ranking).hexdigest() == provenance['ranking_sha256']
        ranked = [(int(n), source) for n, _, _, source in re.findall(
            r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)$', ranking.decode(), re.M)]
        assert [n for n, _ in ranked] == list(range(1, 1001))
        claims, inspected, ignored = claim_inventory(snapshot)
        production = {p: snapshot.read(p) for p in snapshot.entries if is_production_path(p)}
        # This sibling was already implemented without its full source path in
        # a source map. Verify its concrete catalog and matching entry points.
        partial = next(r for r in selection['excluded_ranks'] if r['rank'] == 899)
        evidence = partial['evidence'][0]
        raw = production[evidence['file']]
        assert snapshot.entries[evidence['file']]['blob'] == evidence['git_blob']
        assert all(name in raw for name in (b'fn syntax_catalog', b'fn syntax_by_name',
                                           b'fn find_best_token_color_match'))
        available, excluded = [], []
        for n, source in ranked:
            if not 883 <= n <= 906:
                continue
            full = [p for p, raw in production.items() if source.encode() in raw]
            if source in claims or full or n == 899:
                excluded.append(dict(rank=n, source_path=source, claims=claims.get(source, []),
                    production_references=full, reviewed_partial=partial if n == 899 else None))
            else:
                available.append(n)
        assert available == EXPECTED
        assert [r['rank'] for r in excluded] == [884, 886, 896, 899]
        details = {r['rank']: r for r in provenance['entries']}
        reviewed = {r['rank']: r for r in selection['reviewed_nonclaim_basename_mentions']}
        checked = []
        for row in selection['modules']:
            n, source, module = row['rank'], row['source_path'], row['module']
            expected = details[n]
            assert (source, row['source_blob'], row['source_bytes'], row['source_lines']) == (
                expected['source_path'], expected['source_blob'], expected['bytes'], expected['lines'])
            assert source not in claims
            assert not any(p.startswith(module + '/') for p in snapshot.entries)
            assert not any(source.encode() in raw for raw in production.values())
            basename = sorted(p for p, raw in production.items() if Path(source).name.encode() in raw)
            decision = reviewed.get(n)
            if basename:
                assert decision and decision['source_path'] == source and decision['reason']
                assert basename == sorted(r['file'] for r in decision['evidence'])
                for item in decision['evidence']:
                    assert snapshot.entries[item['file']]['blob'] == item['git_blob']
            else:
                assert decision is None
            checked.append(dict(rank=n, module=module, source_path=source,
                source_blob=row['source_blob'], translation_or_reservation_absent=True,
                full_source_reference_absent=True, module_directory_absent=True,
                reviewed_basename_references=decision))
        for review in selection['additional_module_reviews']:
            assert snapshot.entries[review['evidence_file']]['blob'] == review['git_blob']
        assert snapshot.json('docs/xaisubscribed_translation.json')['source_path'] == \
            'crates/x_ai_subscribed/src/x_ai_subscribed.rs'
        report = dict(status='passed', selection_baseline=snapshot.revision,
            baseline_tree=snapshot.tree, source_revision=selection['source_revision'],
            ranking_sha256=hashlib.sha256(ranking).hexdigest(), selected_ranks=EXPECTED,
            claim_metadata_files=len(inspected), ignored_nonclaim_metadata_files=len(ignored),
            production_v_files=len(production), modules=checked, excluded=excluded,
            additional_module_reviews=selection['additional_module_reviews'],
            scope='Eligibility in the immutable baseline, pinned ranking identity, reviewed partial implementations and basename references. Source bytes/functions/comments are checked independently by validate_after800_batch5.py.')
        (ROOT / 'translations/validation/after800_batch5_selection_proof.json').write_text(json.dumps(report, indent=2) + '\n')
        print(json.dumps({k: report[k] for k in ['status', 'selection_baseline', 'selected_ranks',
                                              'claim_metadata_files', 'production_v_files']}, indent=2))
    finally:
        snapshot.close()


if __name__ == '__main__':
    main()
