#!/usr/bin/env python3
"""Verify that the twenty announced source files were unclaimed at selection."""
import hashlib
import json
from pathlib import Path
import re

from audit_top400_coverage import Snapshot, is_production_path
from verify_after800_batch2_selection import claim_inventory

ROOT = Path(__file__).resolve().parents[1]
BASELINE = '1ccb7a8961fa0173b6fbd2c1bd31fa5afa3b1eed'


def main():
    selection = json.loads((ROOT / 'translations/reports/after800_batch7_selection.json').read_text())
    assert selection['selection_baseline'] == BASELINE
    assert selection['requested_source_count'] == selection['selected_source_count'] == 20
    assert [row['rank'] for row in selection['modules']] == [927, 928, 929, *range(931, 948)]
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
        unrelated = {927: ['httpclientcore/client.v'], 929: ['gpuikeymap/adapters.v', 'gpuikeymap/keymap.v'], 932: ['cursoranimation/animation.v', 'editorelement/geometry_cursor.v', 'gpuianimation/animation.v', 'gpuianimationexample/animation.v'], 941: ['icontheme/data.v', 'settingspage/appearance_pages.v', 'themecontent/types.v'], 942: ['editoritems/types.v', 'uistickyitems/sticky_items.v'], 945: ['apcacontrast/color.v', 'editorelement/text_ranges.v', 'gpuicolor/color.v', 'terminalcore/helpers.v', 'themeschema/color.v', 'uichoicecard/types.v'], 947: ['zedapp/workspace_window.v']}
        reasons = {927: 'The reference names crates/http_client/src/http_client.rs, not the browser implementation.', 929: 'The references name GPUI keymap.rs, not the dated migrator keymap source.', 932: 'The references concern cursor_animation.rs and GPUI animation elements/examples, not UI animation styles.', 941: 'The references concern settings_content/theme.rs and theme/icon_theme.rs, not theme/theme.rs.', 942: 'The references concern editor/items.rs and ui/sticky_items.rs, not diagnostics/items.rs.', 945: 'The references concern GPUI and Alacritty color.rs sources, not UI color styles.', 947: 'The sole reference notes that upstream build.rs validates an icon; it does not implement the build script.'}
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
            selected_ranks=[927, 928, 929, *range(931, 948)], claim_metadata_files=len(inspected),
            ignored_nonclaim_metadata_files=len(ignored), production_v_files=len(production),
            modules=checked,
            scope='Immutable-baseline claim and source-reference audit; functions and comments are audited separately against pinned Rust blobs.')
        (ROOT / 'translations/validation/after800_batch7_selection_proof.json').write_text(json.dumps(report, indent=2) + '\n')
        print('Verified twenty unclaimed ranks 927–947 (excluding 930) at ' + BASELINE)
    finally:
        snapshot.close()


if __name__ == '__main__':
    main()
