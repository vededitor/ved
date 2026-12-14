#!/usr/bin/env python3
"""Reproduce rank-19 provenance, complete function coverage and exact comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/markdown/src/markdown.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '3ca628075c44450160c9528d5936948f63bab28bd3d9e42bb0530bfa42f2fc54'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def struct_fields(source, name):
    masked, _ = mask_rust(source)
    match = re.search(r'\bstruct\s+' + name + r'(?:\s*<[^>]*>)?\s*\{', masked)
    assert match, name
    begin = match.end()
    depth = 1
    end = begin
    while depth:
        if masked[end] == '{': depth += 1
        elif masked[end] == '}': depth -= 1
        end += 1
    result = []
    for field in re.finditer(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(\w+)\s*:', masked[begin:end-1], re.M):
        result.append(field[1])
    return result


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-19 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 213
    assert sum(not f['test_only'] for f in inv['functions']) == 210
    assert len(inv['comments']) == 176
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 5422}]
    write('markdown_source_inventory.json', inv)
    write('markdown_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE, 'rank': 19, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_function_entries': 210, 'excluded_test_helpers': 3, 'comments': 176,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_source': f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/crates/markdown/Cargo.toml',
        'adapter_schema_sources': [f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/crates/markdown/src/parser.rs', f'https://raw.githubusercontent.com/zed-industries/zed/{COMMIT}/crates/markdown/src/path_range.rs'],
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg'],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Modified V translation of Zed markdown; see docs/markdown_upstream.json.',
             'module markdownview', '',
             '// Exact original comments, including documentation and logic comments.',
             '// Adapted comments also accompany the corresponding executable V logic.', '']
    comments = []
    for index, item in enumerate(inv['comments'], 1):
        marker = f"markdown.rs:L{item['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in item['text'].splitlines()], ''])
        comments.append({'source_line': item['line'], 'text': item['text'], 'marker': marker,
                         'v_file': 'markdownview/source_comments.v'})
    (ROOT / 'modules/ui/markdownview/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('markdown_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})

    special = {
        ('impl Default for MarkdownStyle', 'default'): 'markdown_style_default',
        ('impl MarkdownStyle', 'themed'): 'markdown_style_themed',
        ('impl MarkdownStyle', 'themed_with_overrides'): 'markdown_style_themed_with_overrides',
        ('impl Default for MermaidViewState', 'default'): 'mermaid_view_state_default',
        ('impl MarkdownEscaper', 'new'): 'markdown_escaper_new',
        ('impl MarkdownElement', 'new'): 'markdown_element_new',
        ('impl MarkdownElementBuilder', 'new'): 'markdown_element_builder_new',
        ('impl DivStackEntry', 'new'): 'div_stack_entry_new',
        ('impl From<Div> for AnyDiv', 'from'): 'div_from',
        ('impl From<Stateful<Div>> for AnyDiv', 'from'): 'stateful_div_from',
        ('impl MarkdownInputHandler', 'new'): 'markdown_input_handler_new',
    }
    for name in ['new', 'new_deferred', 'new_with_options', 'new_text', 'escape']:
        special[('impl Markdown', name)] = 'markdown_' + name
    extra = {
        ('impl Markdown', 'new_with_options'): ['MarkdownRuntime.theme_changed'],
        ('impl Markdown', 'start_background_parse'): ['MarkdownRuntime.complete_parse',
            'MarkdownRuntime.progress_parse', 'MarkdownRuntime.complete_language',
            'MarkdownRuntime.finish_parse', 'MarkdownRuntime.fail_parse', 'decode_data_image'],
        ('impl Markdown', 'schedule_mermaid_rerasterize'): ['MarkdownRuntime.advance_time',
            'MarkdownRuntime.cancel_timer'],
        ('impl MarkdownElement', 'paint_mouse_listeners'): ['MouseListener.handle',
            'MarkdownRuntime.dispatch_mouse'],
        ('impl Element for MarkdownElement', 'request_layout'): ['MarkdownElementBuilder.append_external_content',
            'retain_frame_cells', 'retain_node_actions'],
        ('impl Element for MarkdownElement', 'paint'): ['MarkdownRuntime.dispatch_action'],
        ('free', 'render_copy_code_block_button'): ['MarkdownRuntime.invoke_element_action',
            'MarkdownRuntime.advance_time'],
        ('free', 'render_wrap_code_block_button'): ['MarkdownRuntime.invoke_element_action'],
    }
    found = declarations('markdownview')
    entries = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            key = (item['rust_owner'], item['rust_name'])
            symbol = special.get(key)
            if symbol is None:
                owner = item['rust_owner'].split(' for ')[-1].removeprefix('impl ')
                symbol = item['rust_name'] if owner == 'free' else owner + '.' + item['rust_name']
            symbols = [symbol, *extra.get(key, [])]
            for symbol in symbols:
                assert symbol in found, (key, symbol)
            entry.update(status='translated', v_symbols=symbols,
                         v_files=sorted({found[symbol] for symbol in symbols}))
        entries.append(entry)
    write('markdown_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'markdownview',
        'scope': 'All 210 production function bodies in lines 1-5422; three cfg(test/test-support) helpers and final inline test module excluded.',
        'functions': entries,
        'macros': [{'rust_name': 'actions!', 'source_line': 585,
                    'actions': ['Copy', 'CopyAsMarkdown'],
                    'v_symbols': ['MarkdownRuntime.dispatch_action', 'Markdown.copy', 'Markdown.copy_as_markdown']}],
        'ownership_adaptations': {
            'Entity/WeakEntity': 'Owned MarkdownRuntime holds canonical state. Retained elements, input handlers and action bindings own strong IDs; mouse handlers and timers check weak identities.',
            'Rc<Cell>/ScrollHandle': 'Canonical IDs back live image/visible-bounds cells and reference-counted scroll cells. Frames retain referenced scroll IDs and release native layouts and registrations together.',
            'Task/captures': 'Parse continuations and pending requests own exact snapshots. Completion/cancellation/failure deletes captured state; canceled IDs are lightweight tombstones. Replaced/elapsed timers are pruned.',
            'Arc snapshots': 'Parsed events, styles, immutable language descriptions, highlights and image bytes use explicit cloned IClone values.',
            'native callbacks': 'GPUI shaping, x_for_index, index_for_position, position_for_index, em metrics and sibling parser/HTML/Mermaid/selection operations are typed adapters with explicit completion or synchronous results.',
            'release': 'Final entity release removes source/events/images; frames release retained actions/scrolls and native layout; borrowed IDs never silently retain resources.',
        },
    })

    renames = {
        'Markdown': {'_mermaid_theme_subscription': 'mermaid_theme_subscription'},
        'ParsedMarkdown': {'source': 'source_text', 'events': 'event_stream', 'root_block_starts': 'root_starts'},
        'MarkdownElement': {'style': 'markdown_style', 'code_block_renderer': 'renderer',
            'input_focus_handle': 'input_focus', 'on_url_click': 'url_click', 'on_url_hover': 'url_hover',
            'on_source_click': 'source_click', 'on_checkbox_toggle': 'checkbox_toggle',
            'on_mermaid_zoom': 'mermaid_zoom', 'image_resolver': 'resolver',
            'show_root_block_markers': 'root_block_markers', 'autoscroll': 'autoscroll_behavior'},
        'RenderedLine': {'visible_bounds': 'visible_bounds_cell (canonical runtime cell) + visible_bounds (prepaint snapshot)'},
        'RenderedImageLink': {'bounds': 'bounds_cell (canonical runtime cell)'},
    }
    destinations = {'Markdown': 'MarkdownState', 'MarkdownElement': 'MarkdownElement',
                    'ParsedMarkdown': 'ParsedMarkdown', 'MarkdownStyle': 'MarkdownStyle',
                    'MermaidViewState': 'MermaidViewState', 'MarkdownElementBuilder': 'MarkdownElementBuilder',
                    'RenderedLine': 'RenderedLine', 'RenderedImageLink': 'RenderedImageLink'}
    excluded = {'MermaidViewState': {'container_width_for_test'}, 'MarkdownElement': {'on_render'}}
    constructors = []
    for name, target in destinations.items():
        fields = []
        for field in struct_fields(raw.decode(), name):
            if field in excluded.get(name, set()):
                fields.append({'rust_field': field, 'status': 'excluded_test'})
            else:
                fields.append({'rust_field': field, 'status': 'translated',
                    'v_field': renames.get(name, {}).get(field, field)})
        constructors.append({'rust_struct': name, 'v_struct': target, 'fields': fields})
    write('markdown_constructor_fields.json', {'source': SOURCE, 'source_commit': COMMIT,
        'constructors': constructors,
        'notes': ['Snapshot fields preserve optional presence; entity/task/scroll ownership is held by MarkdownRuntime.',
                  'Test-only constructor fields remain excluded with their source names recorded.']})
    print('Recorded 210 production functions, 3 excluded helpers, 176 exact comments and 8 constructor audits.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
