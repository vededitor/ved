#!/usr/bin/env python3
"""Reproduce rank 95 provenance, executable symbol map and complete comment ledger."""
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
SOURCE = 'crates/editor/src/selection.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '34cefd499825f265c93c0685cb0c680a7ab7ade25da40a6f8eb0aa101edea23d'
BLOB = '3b09dc6fec6e287b40e75b69854120f0429aea8c'
FREE = {'retain_add_selection_goals', 'reconcile_add_selection_groups',
        'resolve_add_selection_anchors', 'build_query'}
ADAPTED = [
    (4, 9, 'Editor.build_select_state', 'Record whether match selection began at a caret or from selected text.\nCaret-origin searches always use whole-word matching; selection-origin searches use the configured whole-word option.'),
    (47, 49, 'Editor.change_selections', 'Apply the supplied mutation immediately to e.selections.\nInside a transaction or with_selection_effects_deferred, apply the associated effects when the outer scope finishes.'),
    (60, 69, 'Editor.refresh_selection_anchors', 'Resolve anchors onto live buffer fragments. A deleted CRDT fragment can remain as a tombstone:\nits anchor may resolve to the visible offset while still ordering a later insertion on the wrong side of the cursor.\nRound-trip all selections through their offsets to create live-fragment anchors.\nReplace pending selection state as well, without emitting selection effects.'),
    (78, 81, 'Editor.with_selection_effects_deferred', 'Coalesce selection-change effects until the outer deferred scope finishes.\nIntermediate states must not enter history or spuriously update position-dependent popovers.'),
    (118, 120, 'Editor.is_range_selected', 'A caret at the beginning of a fold must not mark the fold as selected.\nOnly an intersecting non-empty selection satisfies this disjoint-selection check.'),
    (249, 249, 'Editor.split_selection_into_lines', 'When keep_selections is enabled, retain each line\'s selected range.'),
    (257, 257, 'Editor.split_selection_into_lines', 'Otherwise collapse each per-line selection to a caret at that line\'s end.'),
    (263, 264, 'Editor.split_selection_into_lines', 'Skip the final line when a multi-line selection ends at column zero.\nThis keeps line splitting consistent with other line-selection operations.'),
    (326, 326, 'Editor.select_all_matches', 'The native streaming matcher can fail only through I/O.\nThe portable in-memory matcher performs no I/O.'),
    (346, 351, 'Editor.select_all_matches', 'Append the initial directed range last. SelectionCollection.select_ranges assigns the newest ID\nto the last range, which becomes the primary cursor for scroll targeting.\nThis keeps editing focused on the original match rather than moving focus to the final match.'),
    (405, 405, 'Editor.select_previous', 'During backward iteration, the oldest selected match lies furthest forward in the buffer.'),
    (660, 660, 'Editor.select_larger_syntax_node', 'For string-content or inline nodes, first select the word at the current selection.'),
    (663, 663, 'Editor.select_larger_syntax_node', 'Do not repeat the word-expansion step when that word is already selected.'),
    (666, 666, 'Editor.select_larger_syntax_node', 'Use word expansion only when both selection endpoints belong to the same word.'),
    (706, 706, 'Editor.select_larger_syntax_node', 'If expansion changed nothing, do not add an entry to syntax-selection history.'),
    (709, 709, 'Editor.select_larger_syntax_node', 'Choose scrolling from the transformation of the last user-created selection.'),
    (993, 995, 'Editor.select_delimiters_impl', 'Skip any bracket pair already covered by the current selection.\nRepeated delimiter selection must expand outward to the next enclosing pair.'),
    (1039, 1039, 'Editor.move_to_enclosing_bracket', 'If the best pair is adjacent to the cursor and this pair is not, keep the current best pair.'),
    (1044, 1044, 'Editor.move_to_enclosing_bracket', 'Prefer shorter pairs unless the best candidate is outside the selection and this candidate is inside.'),
    (1427, 1430, 'Editor.end_selection', 'SelectionCollection.select resets selection granularity to character mode because all wholesale replacements use it.\nWhen extending a gesture, retain the granularity established by the original gesture instead of overwriting it with pending_mode.'),
    (1505, 1509, 'Editor.republish_active_selections', 'Request publication of the current selections to collaborators immediately when a project becomes shared.\nPer-change broadcasting is disabled while unshared; publishing now restores the peer cursor without waiting for another selection change.'),
    (1544, 1544, 'Editor.selections_did_change', 'Copy selected text to the platform primary-selection buffer when the host supports it.'),
    (1645, 1647, 'Editor.selections_did_change', 'Snippet choices may remain visible while the cursor is in whitespace.\nInvalidation regions handle dismissing choices after actions such as backspace.'),
    (1840, 1841, 'Editor.select_columns', 'Measure the columnar rectangle in x pixels, so rows containing multi-byte characters remain visually aligned.'),
    (1844, 1848, 'Editor.select_columns', 'Pointer drags past a line end encode extra columns measured in em widths.\nx_for_point clamps at the shaped line width; x_for_unclipped_point restores the overshoot in the same em unit\nso the rectangle follows the pointer beyond short lines.'),
    (2112, 2112, 'Editor.change_selections_with_history', 'Preserve buffer positions before unfolding; folded display coordinates would otherwise shift anchor-based jump targets.'),
    (2703, 2703, 'Editor.find_syntax_node_boundary', 'When moving to a node end, continue upward if the cursor is already at that end.'),
    (2705, 2705, 'Editor.find_syntax_node_boundary', 'When moving to a node start, continue upward if the cursor is already at that start.'),
    (2711, 2712, 'Editor.find_syntax_node_boundary', 'For string_content, walk to the largest parent whose kind remains string_content.\nThis reaches the string boundary in one motion instead of stepping through nested string-content nodes.'),
]

def insert_adapted_comments(found):
    paths = {found[symbol] for _, _, symbol, _ in ADAPTED}
    declaration = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)
    for file in paths:
        path = repo_path(ROOT, file)
        source = re.sub(r'^// selection\.rs adapted L\d+-L\d+\n.*?^// end selection\.rs adapted L\d+-L\d+\n', '', path.read_text(), flags=re.M|re.S)
        insertions = {}
        for match in declaration.finditer(source):
            receiver = match[1].split('[',1)[0].split()[-1].lstrip('&') if match[1] else match[2]
            symbol = (receiver+'.' if receiver else '')+match[3]
            blocks = []
            for start, end, owner, comment in ADAPTED:
                if owner == symbol:
                    marker = f'selection.rs adapted L{start}-L{end}'
                    blocks.append('// '+marker+'\n'+'\n'.join('// '+line for line in comment.splitlines())+'\n// end '+marker+'\n')
            if blocks:
                insertions[match.start()] = ''.join(blocks)
        for position, block in sorted(insertions.items(), reverse=True):
            source = source[:position] + block + source[position:]
        path.write_text(source)

def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'editor_selection_{suffix}.json'))).write_text(
        json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'wrong pinned selection.rs'
    assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest() == BLOB
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 67 and len(inv['comments']) == 73
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2822}]
    write('source_inventory', inv)
    found = declarations('editorselection')
    insert_adapted_comments(found)
    def symbols(function):
        name = function['rust_name']
        if function['source_line'] == 589:
            return ['update_enclosing_selection']
        return [(('' if name in FREE else 'Editor.') + name)]
    def target(names):
        assert all(name in found for name in names), names
        return {'v_symbols': names, 'v_files': sorted({found[name] for name in names})}
    def body_at(line):
        owners = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']]
        if owners:
            return min(owners, key=lambda f: f['end_line'] - f['source_line'])
        return next((f for f in inv['functions'] if f['source_line'] >= line), inv['functions'][0])
    functions = []
    for f in inv['functions']:
        item = {key: f[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
        item.update(status='translated', **target(symbols(f)))
        functions.append(item)
    ledger = 'editorselection/source_comments.v'
    text = ['// SPDX-License-Identifier: GPL-3.0-or-later',
            '// Original selection.rs production comments, indexed beside the V implementation map.',
            'module editorselection', '']
    comments = []
    for index, c in enumerate(inv['comments'], 1):
        marker = f"selection.rs:L{c['line']}:C{index:03d}"
        text += ['// '+marker] + ['// '+line for line in c['text'].splitlines()] + ['']
        group = next(g for g in ADAPTED if g[0] <= c['line'] <= g[1])
        adapted_marker = f'selection.rs adapted L{group[0]}-L{group[1]}'
        comments.append({'source_line':c['line'], 'text':c['text'], 'marker':marker,
                         'v_file':ledger, 'v_files':[ledger],
                         'implementation_symbols':[group[2]],
                         'translated_v_file':found[group[2]],
                         'translated_marker':adapted_marker,
                         'translated_comment':group[3]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(text))
    write('comment_preservation', {'source':SOURCE, 'comments':comments})
    source = raw.decode()
    masked, _ = mask_rust(source)
    macros = []
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:m.start()].count('\n') + 1
        macros.append({'source_line':line, 'rust_name':m[1]+'!', 'status':'translated',
                       **target(symbols(body_at(line)))})
    closures = []
    for line, start, end in closure_sites(masked):
        owner = body_at(line)
        ownership = ('The one-invocation mutation callback borrows the mutable collection and returns '
                     'its generic result. Snapshot/Host remain borrowed; loop replacements borrow inputs '
                     'and create owned results. Replacement closures own independent selection payloads. '
                     'Shared immutable history uses sync.arc.Arc.')
        names = symbols(owner)
        if owner['rust_name'] == 'sync_selections':
            names += ['Editor.receive_sync_change', 'Editor.send_sync_change', 'SyncSubscription.clone']
            ownership = ('Joined native callbacks retain reference-counted SubscriptionState; final Drop '
                         'calls the supplied unsubscribe adapter. Event handlers borrow the editor and '
                         'move/clone owned selection payloads; peer IDs preserve Entity identity.')
        if 1710 <= line <= 1729:
            ownership = ('The persistence request owns resolved selection records, editor/workspace IDs '
                         'and a generation. The executor owns the timer/database future. A new generation '
                         'cancels the replaced task; no borrowed snapshot escapes.')
        closures.append({'source_line':line, 'source_parameters':source[start:end],
                         'status':'translated', 'ownership':ownership, **target(names)})
    async_blocks = []
    for m in re.finditer(r'\basync\s+(?:move\s+)?\{', masked):
        line = masked[:m.start()].count('\n') + 1
        async_blocks.append({'source_line':line, 'status':'translated',
            'ownership':'The pending request owns resolved selection records and IDs. The native '
                        'executor supplies the serialization throttle and database future; generation '
                        'checks cancel replaced tasks and completion reports contextual errors.',
            **target(['Editor.selections_did_change','Editor.persistence_request_is_current','Editor.finish_persistence'])})
    write('translation_map', {'source':SOURCE, 'commit':COMMIT, 'module':'editorselection',
        'functions':functions, 'macros':macros, 'closures':closures, 'derives':[],
        'async_blocks':async_blocks,
        'ownership_adaptations': {
            'values':'Inferred owned Editor/Snapshot aggregates; read-only adapters borrow and mutation uses mut receivers. No borrowed carrier is returned publicly.',
            'FnOnce':'Generic callbacks execute exactly once with exclusive mutable collection borrows and return their generic result.',
            'Arc':'History and joined subscriptions use sync.arc; clones retain the same allocation and final Drop releases native subscriptions.',
            'columnar':'Scoped rank-93 calls borrow DisplaySnapshot and return owned answers, avoiding the compiler borrowed-carrier escape gap.',
            'native':'Typed pending Effect records carry owned GPUI/clipboard/collaboration/persistence requests. Host completion alone confirms external effects.'}})
    cargo_raw = (path.parents[1] / 'Cargo.toml').read_bytes()
    write('upstream', {'rank':95, 'repository':'https://github.com/zed-industries/zed',
        'commit':COMMIT, 'path':SOURCE, 'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob':BLOB, 'sha256':SHA, 'bytes':len(raw), 'lines':raw.count(b'\n'),
        'production_sections':inv['production_sections'], 'production_functions':len(functions),
        'production_comments':len(comments), 'production_macros':len(macros),
        'closures':len(closures), 'derives':0, 'separate_async_blocks':len(async_blocks),
        'excluded_inline_test_modules':[], 'license':'GPL-3.0-or-later',
        'license_source':'crates/editor/Cargo.toml',
        'cargo_git_blob':hashlib.sha1(b'blob '+str(len(cargo_raw)).encode()+b'\0'+cargo_raw).hexdigest(),
        'cargo_sha256':hashlib.sha256(cargo_raw).hexdigest()})
    assert check('editorselection','editor_selection_translation_map.json','editor_selection_source_inventory.json',67)
    print(f'Recorded 67 production functions, 73 comments, {len(macros)} macros, '
          f'{len(closures)} closures and {len(async_blocks)} async block(s).')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
