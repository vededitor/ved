#!/usr/bin/env python3
"""Record the exact pinned rank-49 production inventory and preserved comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations
from record_production_macros import record_macros

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/hover_popover.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '1c7397c732cb9bd28bef3688ccf7b3da4f493b4f1f2304dbca09951db7e1b1a8'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-49 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 43 and not any(f['test_only'] for f in inv['functions'])
    assert len(inv['comments']) == 35
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1837}]
    write('hover_popover_source_inventory.json', inv)
    write('hover_popover_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 49, 'rank_file': 'top 200.txt',
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 43, 'production_functions': 43,
        'excluded_test_helpers': 0, 'production_comments': 35,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/editor/Cargo.toml',
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Exact comments from the pinned rank-49 production scope.',
             '// Adapted explanations also accompany executable V logic.', 'module hoverpopover', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"hover_popover.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'marker': marker, 'text': comment['text'], 'v_file': 'hoverpopover/source_comments.v'})
    (ROOT / 'modules/editor/hoverpopover/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('hover_popover_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('hoverpopover')
    special = {
        ('free', 'show_hover'): ['show_hover', 'start_hover_requests', 'hover_timer_elapsed', 'apply_local_diagnostic', 'progress_hover', 'publish_hover', 'append_debugger_documentation', 'complete_semantic_hover', 'complete_debugger_hover', 'complete_document_links'],
        ('free', 'hover_at'): ['hover_at', 'finish_hiding_delay'],
        ('free', 'hover_at_inlay'): ['hover_at_inlay', 'finish_inlay_delay'],
        ('free', 'open_markdown_url'): ['open_markdown_url', 'complete_open_file', 'fragment_row'],
        ('impl FallbackHoverState', 'new'): ['new_fallback_hover_state'],
        ('impl HoverState', 'render'): ['render_hover_state'],
        ('impl InfoPopover', 'render'): ['render_info_popover', 'popover_canvas', 'popover_mouse_move', 'popover_left_mouse_down', 'popover_url_click'],
        ('impl DiagnosticPopover', 'render'): ['render_diagnostic_popover', 'popover_canvas', 'popover_mouse_move', 'popover_left_mouse_down', 'popover_url_click'],
    }
    entries = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        symbols = special.get((item['rust_owner'], item['rust_name']), [item['rust_name']])
        for symbol in symbols:
            assert symbol in found, (entry, symbol)
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[symbol] for symbol in symbols}))
        entries.append(entry)
    write('hover_popover_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'hoverpopover',
        'scope': 'All 43 production function bodies and 35 comments in lines 1–1837. Inline tests are excluded.',
        'production_function_bodies': 43, 'functions': entries,
        'ownership_adaptations': {
            'String/Vec/Box/owned task captures': 'Owning V structs, strings and arrays with consuming by-value parameters and explicit independent clones.',
            'Shared Entity/Arc': 'NativeHandle wraps sync.arc.Arc, with the last owner invoking the typed release callback exactly once.',
            'WeakEntity captures': 'WeakHandle wraps sync.arc.Weak; native callbacks check live weak identity and generation tokens. Debugger project capture stays weak; the captured HoverTarget buffer and provider remain strong.',
            'Rc<RefCell<bool>>/Rc<Cell<Bounds>>/ScrollHandle': 'PopoverCells owns shared atomic cells. Render callbacks retain them. Deferred documentation shares grace but owns separate bounds and scroll cells.',
            'Task replacement and cancellation': 'PendingHover, PendingInlay and DelayTask own timer/request leases. Replacement and clear drop those leases. Stale completions are rejected.',
            'Semantic/debugger/document-link completions': 'Public completion calls consume whole result arrays into PendingHover. Imported-module compile probes reject indexed scalar reuse after each call, while explicit clones preserve caller ownership.',
            'Borrowed UTF-8 slice': 'The private Rust &str helper borrows its V input and returns independently owned bounded bytes. This deliberate copy avoids the pinned compiler returned-loan gap; moved-prefix rejection and source-move independence are tested.',
            'Optional owners': 'Zero-or-one arrays represent optional handles, language/fragment text and tasks, avoiding aliased optional-owner bindings in the pinned compiler.',
            'Imported-method cleanup': 'Production logic is in ordinary functions with explicit borrowed/mutable receiver arguments. Drop and IClone methods forward to ordinary helpers.',
        },
        'async_order': ['initial half-delay', 'launch LSP and debugger requests', 'remaining display delay', 'local diagnostic selection/render', 'await debugger first', 'publish debugger or await LSP and document links', 'append late LSP Markdown only to the matching debugger view'],
        'native_boundaries': ['GPUI timers/observe/effects', 'semantic provider requests', 'Markdown entities', 'diagnostic renderer', 'debugger view construction/navigation', 'MultiBuffer anchor/syntax/classifier facts', 'display-map movement', 'workspace opening'],
    })
    record_macros(ROOT, 'hover_popover', raw, 1837, entries, found, 13)
    print('hoverpopover: recorded 43 production functions and 35 comments')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_hover_popover_translation.py PATH_TO_EXACT_hover_popover.rs')
    record(Path(sys.argv[1]))
