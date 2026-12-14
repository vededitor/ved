#!/usr/bin/env python3
"""Record rank 60's exact production inventory, comments, macros and adapters."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui/src/elements/list.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '39a64767bbf4b58761729dabd539461ffbda1fa600f0dc077c92aa98fa9e89ac'

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def symbols_for(item):
    name, owner = item['rust_name'], item['rust_owner']
    if owner == 'impl std::fmt::Debug for ListState': return ['state_debug']
    if owner == 'impl std::fmt::Debug for ListItem': return ['item_debug', 'pixel_debug']
    if owner == 'impl FollowState':
        return [{'is_following': 'follow_is_following', 'has_stopped_following': 'follow_has_stopped', 'start_following': 'follow_start', 'stop_following': 'follow_stop'}[name]]
    if owner == 'impl ListMeasuringBehavior': return ['reset_measuring']
    if owner == 'impl ListItem': return ['item_' + name]
    if owner == 'impl sum_tree::Item for ListItem': return ['item_summary']
    if owner == 'impl sum_tree::ContextLessSummary for ListItemSummary': return ['summary_zero' if name == 'zero' else 'add_summary']
    if owner.endswith(' for Count'): return ['count_' + name]
    if owner.endswith(' for Height'): return ['height_' + name]
    if owner == 'impl ListState' and name == 'new': return ['new_state', 'inner_splice']
    if owner == 'impl StateInner':
        mapped = {'max_scroll_offset': 'inner_max_scroll_offset', 'scroll': 'inner_scroll', 'logical_scroll_top': 'inner_logical_scroll_top', 'scroll_top': 'inner_scroll_top', 'set_offset_from_scrollbar': 'inner_set_offset_from_scrollbar'}
        name = mapped.get(name, name)
    if owner == 'impl Element for List' and name == 'id': name = 'element_id'
    extras = {
        'measure_all': ['mark_measure_all'],
        'remeasure_items_with_scroll_anchor': ['inner_remeasure'],
        'splice': ['inner_splice', 'adjust_anchor_for_splice'],
        'splice_focusable': ['splice_focusable_borrowed', 'adjust_anchor_for_splice'],
        'bounds_for_item': ['inner_bounds_for_item'],
        'layout_all_items': ['measure_item', 'measure_rendered_item', 'render_layout_item'],
        'layout_items': ['accept_forward_item', 'render_layout_item', 'measure_item', 'focused_item_index'],
        'prepaint_items': ['prepaint_items_transaction', 'measure_item'],
        'request_layout': ['request_inferred_layout', 'inferred_measurement', 'measure_layout'],
        'prepaint': ['unwrap_prepaint'],
        'paint': ['dispatch_listener', 'coalesce_scroll', 'pixel_delta'],
        'content_insets': ['length_pixels', 'absolute_pixels'],
        'scroll_by': ['tree_find_height_from'],
    }
    return [name] + extras.get(name, [])

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-60 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 75 and not any(f['test_only'] for f in inv['functions'])
    assert len(inv['comments']) == 184
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1747}]
    write('gpui_list_source_inventory.json', inv)
    found = declarations('gpuilist')
    functions = []
    for item in inv['functions']:
        symbols = symbols_for(item)
        for symbol in symbols: assert symbol in found, (item['source_line'], symbol)
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))
        functions.append(entry)
    comments = []
    lines = ['// SPDX-License-Identifier: Apache-2.0', '// Exact production comments from the pinned source; Rust doc-comment notation is preserved as V comments.', 'module gpuilist', '']
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"list.rs:L{comment['line']}:C{index:04d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'marker': marker, 'text': comment['text'], 'v_file': 'gpuilist/source_comments.v'})
    (ROOT / 'modules/gpui/gpuilist/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('gpui_list_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    production = ''.join(raw.decode().splitlines(keepends=True)[:1747])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        owner = min((f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']), key=lambda f: f['end_line'] - f['source_line'])
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', 'v_symbols': symbols_for(owner)})
    assert len(macros) == 7
    closures = []
    for match in re.finditer(r'(?<!\|)\|[^|;{}]*\|(?!\|)', masked):
        line = masked[:match.start()].count('\n') + 1
        if match[0] == '||' and not masked[:match.start()].rstrip().endswith('('): continue
        owners = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']]
        if not owners: continue
        owner = min(owners, key=lambda f: f['end_line'] - f['source_line'])
        closures.append({'source_line': line, 'source_function': owner['rust_name'], 'v_symbols': symbols_for(owner), 'lowering': 'Ordinary inline V branch/loop or named continuation in the listed complete function mapping.'})
    write('gpui_list_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'gpuilist',
        'scope': 'All production code in lines 1–1747: 75 function bodies, 184 comments, seven macros, and source closures. The trailing inline test module is excluded.',
        'production_function_bodies': 75, 'functions': functions, 'macros': macros, 'closures': closures,
        'ownership_adaptations': {
            'Rc<RefCell<StateInner>>': 'Explicitly cloned Arc-owned state with a dynamic reentry guard and synchronized mutable storage; the final Arc clears owning shared descendants.',
            'SumTree<ListItem>': 'Arc-owned immutable 12-way aggregate index and real left/right count/height seeks. Snapshots share ownership; updates rebuild owned entries rather than use upstream path-sharing.',
            'AnyElement / FocusHandle / Box callbacks': 'Consumed element/render/callback owners and explicitly cloned focus leases; final native release callbacks run exactly once.',
            'move scroll closure': 'MouseListener owns a strong ListState capture and mutable accumulated ScrollDelta; reverse bubble dispatch lets child handlers stop parent scrolling.',
            'optional owning values': 'Zero-or-one owning arrays, consuming ordinary helpers and explicit unused-branch consumption avoid measured pinned compiler cleanup defects.',
            'Styled::style': 'A synchronous mutable callback accesses the real StyleRefinement field without allowing an unsupported escaping mutable borrow.',
        },
    })
    supplemental = [
        ('crates/gpui/Cargo.toml', '415400b4738c51f34a23e2e93d84e8fee8707106', 'Apache-2.0 license'),
        ('crates/gpui/src/geometry.rs', '1ef6d6243d6b3d38785573d0175d3d6c5d4a30b0', 'f32 Pixels ordering, absolute and fractional lengths'),
        ('crates/gpui/src/style.rs', '323c79e004fef41ffce959ac67eee2600ab50d39', 'refinement and insets types'),
        ('crates/gpui/src/interactive.rs', 'cfb1410c78830fde3f501c303c72d3251a2ec0e9', 'ScrollDelta coalescing and pixel conversion'),
        ('crates/gpui/src/window.rs', '0ff98bb4a64b81af1c6e158e26e2fa7fa4defaf7', 'transaction rollback and autoscroll contracts'),
        ('crates/sum_tree/src/sum_tree.rs', '7c76016479c4fe7e9a516bce5f53a20a809b5dd6', '12-way summary aggregation and biased find semantics'),
        ('crates/sum_tree/src/cursor.rs', '06cbfd58746c29fa8b1d13f2a1ad34f50f99a005', 'forward seeking, zero-height boundaries and cursor movement'),
    ]
    write('gpui_list_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'rank': 60, 'rank_file': 'top 200.txt', 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 75, 'production_function_entries': 75, 'production_comments': 184, 'production_macro_invocations': 7,
        'excluded_test_helpers': 0, 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'Apache-2.0', 'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/gpui/Cargo.toml',
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg', '--include-qualified-fns'],
        'supplemental_sources': [{'path': p, 'blob_sha': sha, 'purpose': purpose, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{p}'} for p,sha,purpose in supplemental],
    })
    print(f'gpuilist: 75 production bodies, 184 comments, seven macros and {len(closures)} closure sites recorded')

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: record_gpui_list_translation.py PATH_TO_PINNED_list.rs')
    record(Path(sys.argv[1]))
