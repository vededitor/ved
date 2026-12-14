#!/usr/bin/env python3
"""Regenerate rank-42 production coverage and the exact source-prefix ledger."""
from repository_layout import repo_path
import hashlib
import json
import pathlib
import re
import sys
from source_inventory import inventory

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/split.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
DIGEST = 'c46c22390bc47c1975ef309ccb0eba9bab777e1a85168b152abc2db8cd46db9f'

def save(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def symbol(entry):
    owner, name = entry['rust_owner'], entry['rust_name']
    if owner == 'free':
        return name
    if 'SplitLhsDiffHunkRenderer' in owner:
        return 'SplitLhsDiffHunkRenderer.' + name
    if 'DiffStyleControls' in owner:
        return 'new_diff_style_controls' if name == 'new' else 'DiffStyleControls.' + name
    if name == 'new':
        return 'new_splittable_editor'
    if name == 'unshare_scroll_anchors':
        return name
    return 'SplittableEditor.' + name

source = pathlib.Path(sys.argv[1])
raw = source.read_bytes()
assert len(raw) == 205899 and raw.count(b'\n') == 6631
assert hashlib.sha256(raw).hexdigest() == DIGEST
inv = inventory(source, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
inv['file'] = SOURCE
assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2350}]
assert sum(not f['test_only'] for f in inv['functions']) == 79
assert sum(f['test_only'] for f in inv['functions']) == 8
assert len(inv['comments']) == 40
save('editor_split_source_inventory.json', inv)

declaration = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)
locations = {}
for path in (ROOT / 'modules/editor/editorsplit').glob('*.v'):
    if path.name.endswith('_test.v'):
        continue
    text = path.read_text()
    for match in declaration.finditer(text):
        owner = match[1].split('[', 1)[0].split()[-1].lstrip('&') if match[1] else match[2]
        name = (owner + '.' if owner else '') + match[3]
        locations[name] = {'file': str(path.relative_to(ROOT)), 'line': text.count('\n', 0, match.start()) + 1}

functions = []
for entry in inv['functions']:
    result = {key: entry[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
    if entry['test_only']:
        result.update(status='excluded_test', v_symbols=[], reason='Diagnostic helper in the #[cfg(test)] SplittableEditor impl, including its nested helper functions.')
    else:
        name = symbol(entry)
        assert name in locations, name
        result.update(status='translated', v_symbols=[name], v_locations=[locations[name]])
    functions.append(result)
save('editor_split_translation_map.json', {
    'source': SOURCE, 'commit': COMMIT, 'module': 'editorsplit',
    'production_function_bodies': 79, 'functions': functions,
    'source_action': {'rust_name': 'ToggleSplitDiff', 'representation': 'UiAction.toggle_split'},
    'event_emitters': ['EditorEvent', 'SearchEvent'], 'macros': []})

ledger = []
lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module editorsplit', '',
         '// Exact prefix comments. Comments from excluded diagnostic helpers are retained',
         '// as provenance only; their Rust test implementations are not translated.', '']
helper_comments = 0
for index, comment in enumerate(inv['comments'], 1):
    marker = f"split.rs:L{comment['line']}:C{index:03d}"
    test_only = any(f['test_only'] and f['source_line'] <= comment['line'] <= f['end_line'] for f in inv['functions'])
    helper_comments += test_only
    lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
    ledger.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                   'v_files': ['editorsplit/source_comments.v'], 'excluded_helper_comment': test_only})
(ROOT / 'modules/editor/editorsplit/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
save('editor_split_comment_preservation.json', {'source': SOURCE, 'commit': COMMIT, 'comments': ledger,
    'prefix_comments': 40, 'production_comments': 40 - helper_comments, 'excluded_helper_comments_preserved': helper_comments})
save('editor_split_upstream.json', {
    'rank': 42, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
    'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
    'sha256': DIGEST, 'bytes': len(raw), 'lines': 6631, 'production_prefix_lines': 2350,
    'production_prefix_bytes': len(b''.join(raw.splitlines(keepends=True)[:2350])),
    'production_functions': 79, 'excluded_test_helpers': 8,
    'production_comments': 40 - helper_comments, 'source_prefix_comments': 40,
    'excluded_helper_comments_preserved': helper_comments,
    'inline_test_module': {'start_line': 2351, 'end_line': 6631}, 'license': 'GPL-3.0-or-later'})
print('editorsplit: 79 production functions, 8 excluded test helpers, 40 exact prefix comments (16 production).')
