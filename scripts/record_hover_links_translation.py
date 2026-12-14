#!/usr/bin/env python3
"""Reproduce rank-43 source, function/site and comment traceability records."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/hover_links.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '25680cc23535455f7bc194d5f83ae59a24bba569a61512c5582a893dc056f5ca'
BLOB = 'e8093153e984fe71dedf161831b69c4cfd4ce750'

SYMBOLS = {
    'eq': ['OpenDefinitionLocations.eq'],
    'as_text_range': ['RangeInEditor.as_text_range'],
    'point_within_range': ['RangeInEditor.point_within_range'],
    'document_link_target_to_hover_link': ['document_link_target_to_hover_link'],
    'anchor': ['TriggerPoint.anchor'],
    'exclude_link_to_position': ['exclude_link_to_position'],
    'update_hovered_link': ['Editor.update_hovered_link'],
    'hide_hovered_link': ['Editor.hide_hovered_link'],
    'handle_click_hovered_link': ['Editor.handle_click_hovered_link', 'ForegroundExecutor.poll_clicks', 'exclude_current_targets', 'keep_non_definition_links'],
    'open_definition_locations': ['Editor.open_definition_locations'],
    'scroll_hover': ['Editor.scroll_hover'],
    'reveal_clicked_links': ['Editor.reveal_clicked_links', 'ForegroundExecutor.dispatch_deferred_actions'],
    'open_clicked_links': ['Editor.open_clicked_links', 'ForegroundExecutor.poll_navigation'],
    'show_link_definition': ['show_link_definition', 'HoverTask.poll', 'HoverTask.after_document_links', 'HoverTask.start_definitions', 'Editor.complete_hover', 'Editor.poll_hover'],
    'find_url': ['find_url', 'find_url_in_snapshot'],
    'find_url_from_range': ['find_url_from_range'],
    'navigate_item_to_position': ['ResolvedFileTarget.navigate_item_to_position'],
    'find_file': ['find_file', 'FileSearch.next_attempt', 'FileSearch.poll'],
    'check_path': ['check_path'],
    'link_pattern_file_candidates': ['link_pattern_file_candidates'],
    'surrounding_filename': ['surrounding_filename'],
}

# Adapted source explanations are placed at the corresponding V decision.
GROUPS = [
    (103,105,'types.v','document_link_target_to_hover_link','pub struct HoverLink'),
    (109,112,'algorithms.v','document_link_target_to_hover_link','pub fn document_link_target_to_hover_link'),
    (162,163,'algorithms.v','exclude_link_to_position','pub fn exclude_link_to_position'),
    (277,280,'click.v','exclude_current_targets','snapshot := host.buffer_snapshot(buffer)'),
    (541,543,'hover.v','show_link_definition','state.last_trigger_point ='),
    (548,554,'hover.v','HoverTask.poll','if task.stage == .document_links'),
    (581,584,'hover.v','HoverTask.after_document_links','if target := task.detected_target'),
    (611,613,'hover.v','HoverTask.poll','// Definitions are also collected'),
    (651,651,'hover.v','Editor.complete_hover','// Replace existing highlights'),
    (662,665,'hover.v','Editor.complete_hover','// Keep even an unresolved'),
    (692,692,'hover.v','Editor.complete_hover','// Use the surrounding word'),
    (705,708,'hover.v','Editor.complete_hover','// Cache the highlighted word'),
    (747,750,'hover.v','Editor.complete_hover','// Keep the last trigger point'),
    (786,786,'algorithms.v','find_url_in_snapshot','// A truncated left token'),
    (801,802,'algorithms.v','find_url_in_snapshot','// If EOF ends the token'),
    (845,845,'algorithms.v','find_url_from_range','// Trim leading whitespace'),
    (853,853,'algorithms.v','find_url_from_range','// Trim trailing whitespace'),
    (890,890,'files.v','ResolvedFileTarget.navigate_item_to_position','pub fn (target &ResolvedFileTarget) navigate_item_to_position'),
    (947,947,'files.v','FileSearch.poll','// Only a successful candidate'),
    (955,959,'files.v','FileSearch.next_attempt','// Try raw, row/column-stripped'),
    (961,961,'files.v','FileSearch.next_attempt','if search.phase == .raw {'),
    (973,974,'files.v','FileSearch.next_attempt','// Parse once, only after'),
    (978,978,'files.v','FileSearch.next_attempt','if parsed.row != none {'),
    (992,992,'files.v','FileSearch.next_attempt','if search.phase == .raw_suffixes'),
    (1014,1014,'files.v','FileSearch.next_attempt','if search.phase == .stripped_suffixes'),
    (1041,1044,'algorithms.v','link_pattern_file_candidates','pub fn link_pattern_file_candidates'),
    (1049,1049,'algorithms.v','link_pattern_file_candidates','// Wrapper punctuation is ASCII'),
    (1058,1058,'algorithms.v','link_pattern_file_candidates','mut start := 0'),
    (1062,1062,'algorithms.v','link_pattern_file_candidates','for start < candidate.len'),
    (1071,1071,'algorithms.v','link_pattern_file_candidates','for end > 0 && (*candidate)'),
    (1080,1080,'algorithms.v','link_pattern_file_candidates','// Add the most trimmed'),
    (1085,1086,'algorithms.v','link_pattern_file_candidates','// This is the exact first-match'),
    (1091,1091,'algorithms.v','link_pattern_file_candidates','// The regex candidate is deduplicated'),
    (1098,1098,'algorithms.v','link_pattern_file_candidates','// The raw token is always'),
    (1121,1121,'algorithms.v','surrounding_filename','// Remove the escape before'),
    (1133,1137,'algorithms.v','surrounding_filename','// Quotes delimit a region'),
    (1158,1158,'algorithms.v','surrounding_filename','// A backslash followed'),
    (1172,1172,'algorithms.v','surrounding_filename','// The next quote closes'),
    (1177,1177,'algorithms.v','surrounding_filename','// Skip an opening quote encountered'),
]


def blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def write(stem, value):
    (repo_path(ROOT, Path("docs") / (f'hover_links_{stem}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def adapted_comments(comments):
    indexed = {c['line']: c['text'] for c in comments}
    result = {}
    for filename in sorted({group[2] for group in GROUPS}):
        path = ROOT / 'modules/editor/hoverlinks' / filename
        text = re.sub(r'^[ \t]*// hover_links\.rs adapted L\d+-L\d+\n.*?^[ \t]*// end hover_links\.rs adapted\n', '', path.read_text(), flags=re.M | re.S)
        for start, end, _, symbol, anchor in [g for g in GROUPS if g[2] == filename]:
            original = [indexed[line] for line in range(start, end + 1) if line in indexed]
            comment = '\n'.join(re.sub(r'^///? ?', '', line) for line in original)
            comment = comment.replace('`HoverLink`', '`HoverLink`').replace('cx', 'the host context')
            lines = text.splitlines(keepends=True)
            normalize = lambda s: re.sub(r'\s+', '', s)
            target = next((i for i, line in enumerate(lines) if normalize(anchor) in normalize(line)), None)
            assert target is not None, (filename, anchor)
            indent = re.match(r'[ \t]*', lines[target])[0]
            marker = f'hover_links.rs adapted L{start}-L{end}'
            block = '\n'.join(indent + ('// ' + line).rstrip() for line in [marker, *comment.splitlines(), 'end hover_links.rs adapted']) + '\n'
            lines.insert(target, block)
            text = ''.join(lines)
            for line in range(start, end + 1):
                if line in indexed:
                    result[line] = {'implementation_symbols': [symbol], 'translated_v_file': str(path.relative_to(ROOT)), 'translated_marker': marker, 'translated_comment': comment}
        path.write_text(text)
    assert set(result) == set(indexed), (set(indexed) - set(result))
    return result


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA and blob(raw) == BLOB
    assert len(raw) == 191501 and raw.count(b'\n') == 4928
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1199}]
    assert len(inv['functions']) == 21 and len(inv['comments']) == 84
    write('source_inventory', inv)
    adapted = adapted_comments(inv['comments'])
    declared = declarations('hoverlinks')

    def targets(names):
        assert all(name in declared for name in names), names
        return {'v_symbols': names, 'v_files': sorted({declared[name] for name in names})}

    def enclosing(line):
        found = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']]
        return min(found, key=lambda f: f['end_line'] - f['source_line']) if found else inv['functions'][0]

    functions = [{**{k: f[k] for k in ('rust_owner', 'rust_name', 'source_line', 'end_line')}, 'status': 'translated', **targets(SYMBOLS[f['rust_name']])} for f in inv['functions']]
    production = ''.join(raw.decode().splitlines(keepends=True)[:1199])
    masked, _ = mask_rust(production)
    ownership = ('Read-only closure inputs are borrowed. Owned link strings, arrays and snapshots move into uniquely owned continuations; '
                 'native entity clones share sync.arc allocation identity and WeakEntity does not keep the value alive. '
                 'TaskLease cancels pending native work on Drop. The native executor resumes poll_hover, poll_clicks, '
                 'dispatch_deferred_actions and poll_navigation; selected-file branching stays in V.')
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **targets(SYMBOLS[enclosing(line)['rust_name']])})
    closures = [{'source_line': line, 'source_parameters': production[start:end], 'status': 'translated', 'ownership': ownership,
                 **targets(SYMBOLS[enclosing(line)['rust_name']])} for line, start, end in closure_sites(masked)]
    async_blocks = []
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked):
        line = masked[:match.start()].count('\n') + 1
        async_blocks.append({'source_line': line, 'status': 'translated', 'ownership': ownership, **targets(SYMBOLS[enclosing(line)['rust_name']])})
    derives = []
    for match in re.finditer(r'#\[derive\([^]]*\)\]', masked):
        line = masked[:match.start()].count('\n') + 1
        derives.append({'source_line': line, 'status': 'translated', 'v_files': ['hoverlinks/types.v', 'hoverlinks/native.v'],
                        'adaptation': 'Copyable anchors/ranges are V scalar aggregates. IClone copies owned string/array payloads and invokes real Arc entity clones. OpenDefinitionLocations clones its Arc allocation and compares pointer identity. Action no_json/no_register remains an explicit externally dispatched typed action; V structural display replaces Debug.'})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'hoverlinks', 'functions': functions,
        'macros': macros, 'closures': closures, 'async_blocks': async_blocks, 'derives': derives,
        'ownership_adaptations': {'mode': 'V -ownership without compiler patches or checker bypasses',
            'values': 'Strings, location arrays, snapshots and continuations are owners; scalar anchors/ranges remain Copy.',
            'borrows': 'Read APIs use &; mutable state machines use mut. TriggerPoint.anchor returns a scalar Copy Anchor snapshot, avoiding the measured compiler gap for borrowed scalar-field references. The Rust caller only reads the anchor.',
            'shared': 'Entity and OpenDefinitionLocations use sync.arc. WeakEntity uses arc.Weak and upgrade does not revive a dead allocation.',
            'tasks': 'Unique TaskLease owners release exactly once, cancelling unfinished work. Completed tasks are explicitly and idempotently closed.',
            'external': 'GPUI/CRDT/linkify/URI/PathWithPosition/project/sibling-navigation primitives are typed failing placeholders; selected source control flow is implemented here.'}})
    ledger = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original production comments retained verbatim.', 'module hoverlinks', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"hover_links.rs:L{comment['line']}:C{index:03d}"
        ledger += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': 'hoverlinks/source_comments.v', 'v_files': ['hoverlinks/source_comments.v'], **adapted[comment['line']]})
    (ROOT / 'modules/editor/hoverlinks/source_comments.v').write_text('\n'.join(ledger))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    cargo = path.parents[1] / 'Cargo.toml'
    cargo_raw = cargo.read_bytes()
    assert blob(cargo_raw) == '4aeb91daea2fa983ff38c281d55885e783920ff9'
    assert b'license = "GPL-3.0-or-later"' in cargo_raw
    write('upstream', {'rank': 43, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}', 'git_blob': BLOB,
        'sha256': SHA, 'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': 21, 'interface_declarations': 0, 'production_comments': 84,
        'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives), 'separate_async_blocks': len(async_blocks),
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/editor/Cargo.toml', 'license_source_git_blob': blob(cargo_raw),
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'test_helpers_excluded': 0})
    assert check('hoverlinks', 'hover_links_translation_map.json', 'hover_links_source_inventory.json', 21)
    print(f'hoverlinks: 21 functions, 84 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks recorded')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
