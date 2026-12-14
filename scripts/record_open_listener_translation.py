#!/usr/bin/env python3
"""Reproduce rank 94 provenance, body/closure/macro coverage and comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/zed/src/zed/open_listener.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '1e760072b58c1bdc3389dc02c13ca723f23eb469e58e8951b3471ef6513a71f4'
FUNCTIONS = {
    86: ['OpenKind.debug_string', 'debug_text', 'debug_optional_text'],
    126: ['OpenRequest.is_focus_app_only'], 135: ['parse'],
    217: ['OpenRequest.parse_file_path', 'percent_decode'],
    223: ['OpenRequest.parse_local_file_path'],
    230: ['OpenRequest.parse_agent_url', 'first_query_parameter'],
    243: ['OpenRequest.parse_skill_install_url'],
    250: ['OpenRequest.parse_git_clone_url'],
    270: ['OpenRequest.parse_git_commit_url'],
    292: ['OpenRequest.parse_ssh_file_path', 'same_remote'],
    332: ['parse_ssh_url', 'percent_encode', 'encode_userinfo', 'encode_user_and_password'],
    403: ['new_listener', 'new_channel'], 408: ['OpenListener.open', 'Sender.send'],
    417: ['listen_for_cli_connections', 'datagram_worker'],
    441: ['connect_to_cli', 'ipc_forward_worker'],
    472: ['open_paths_with_positions', 'finish_canonicalize', 'borrow_workspace_weak'],
    583: ['handle_cli_connection'], 596: ['handle_cli_request'],
    717: ['resolve_open_behavior', 'paths_in_existing_workspace'], 806: ['open_options_for_request'],
    820: ['open_options_for_behavior'], 855: ['open_behavior_for_default_setting'],
    862: ['open_workspaces', 'open_remote_group', 'remote_worker'],
    979: ['open_local_workspace', 'is_active_local_window'], 1127: ['derive_paths_with_position'],
}
# Explicit source sites include nested closures sharing the same source line.
CLOSURES = [
    (233, '|query|'), (235, '|(key, value)|'), (236, '|prompt|'),
    (259, '|(key, value)|'), (260, '|s|'), (278, '|(key, value)|'), (279, '|s|'),
    (296, '||'), (343, '||'), (355, '|(userinfo, host)|'), (429, '||'), (460, '||'),
    (485, '|path_with_position|'), (493, '|cx|'), (508, '|multi_workspace, window, cx|'),
    (509, '|workspace, cx|'), (518, '|multi_workspace, _cx|'),
    (521, '|parsed: &PathWithPosition|'), (526, '||'), (545, '|row|'),
    (551, '|_multi_workspace, window, cx|'), (576, '|item|'), (576, '|r|'),
    (618, '|cx|'), (669, '|cx|'), (672, '|cx|'), (700, '|cx|'),
    (730, '|cx|'), (733, '|window|'), (741, '|cx|'), (763, '|path|'), (765, '|is_dir|'),
    (794, '|cx|'), (795, '|content, _cx|'), (811, '||'),
    (894, '|cx|'), (896, '|cx|'), (900, '|cx|'), (905, '|workspace, window, cx|'),
    (918, '|cx|'), (931, '|path|'), (953, '|cx|'), (958, '|cx|'),
    (1004, '|cx|'), (1007, '|window|'), (1031, '|p|'),
    (1063, '|_, _, cx|'), (1064, '|_, _|'), (1077, '|cx|'), (1080, '|_|'),
    (1144, '|name|'), (1145, '|name|'),
]

def write(stem, value):
    path = repo_path(ROOT, Path("docs") / ('open_listener_' + stem + '.json'))
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'pinned upstream source hash differs'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 25 and len(inv['comments']) == 43
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1163}]
    write('source_inventory', inv)
    found = declarations('openlistener')
    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}
    def body_at(line):
        return next(f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'])
    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
        item.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        functions.append(item)
    ledger = 'openlistener/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Original Zed production comments, retained verbatim and source-indexed.',
             'module openlistener', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"open_listener.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + text for text in comment['text'].splitlines()] + ['']
        owners = [f for f in inv['functions'] if f['source_line'] <= comment['line'] <= f['end_line']]
        symbols = FUNCTIONS[owners[0]['source_line']] if owners else ['parse']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger], 'implementation_symbols': symbols})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    production = ''.join(raw.decode().splitlines(keepends=True)[:1163])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        owner = body_at(line)
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       **target(FUNCTIONS[owner['source_line']])})
    closures = []
    for line, parameters in CLOSURES:
        assert parameters in raw.decode().splitlines()[line - 1]
        owner = body_at(line)
        closures.append({'source_line': line, 'source_parameters': parameters, 'status': 'translated',
            'ownership': 'Borrowing closures execute in the owning call frame. Background transport/remote workers move an owned Host and owned captures. Release callbacks are native oneshot/subscription resources retained through the biased wait.',
            **target(FUNCTIONS[owner['source_line']])})
    derives = [
        {'source_line': 36, 'rust_name': 'Default, Debug', 'status': 'translated', **target(['new_open_request', 'OpenRequest.debug_string'])},
        {'source_line': 387, 'rust_name': 'Clone', 'status': 'translated', **target(['OpenListener.clone', 'Sender.clone'])},
        {'source_line': 390, 'rust_name': 'Default', 'status': 'translated', **target(['new_raw_request'])},
    ]
    async_blocks = [
        {'source_line': 765, 'status': 'translated', 'ownership': 'Directory futures are all launched before the native unordered-any wait. Early success cancels the remaining native query owners.', **target(['resolve_open_behavior'])},
        {'source_line': 1101, 'status': 'translated', 'ownership': 'Subscription/receiver arrays stay owned through try_join_all versus one-second timer selection; ready/canceled receiver completion has priority, and disconnect cancels subscriptions.', **target(['open_local_workspace'])},
    ]
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'openlistener',
        'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives,
        'async_blocks': async_blocks,
        'ownership_adaptations': {
            'values': 'Owned V requests and collections. Read-only functions borrow; independent retained records clone. CLI receiver and request kinds remain unique owners.',
            'resources': 'Arc/Weak control blocks preserve native identity. Host service parents remain owned until all returned native handles are released.',
            'channels': 'Unbounded Arc-backed queue, reference-counted senders, unique Drop receiver, close-aware wake channel. Background transport workers own their captures.',
            'async': 'This portable component uses blocking host completion calls and explicit start/join native future owners. Run top-level CLI calls on an executor worker; the host must marshal App updates to the GUI thread and pump it while waiting. It must never treat a pending result as success.',
        }})
    write('upstream', {'rank': 94, 'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': '5bd23af02d86af3ed1fb1d20eb3074383117b6a5', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': len(functions), 'production_comments': len(comments),
        'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives),
        'separate_async_blocks': len(async_blocks), 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/zed/Cargo.toml',
        'cargo_git_blob': 'd189d73dc41cd6839c779a7887e8e232ac65f4fa',
        'skill_prefix_source': 'crates/agent_skills/agent_skills.rs',
        'skill_prefix_git_blob': 'db204d261cb397f81247bfd60060e9fe93e39672',
        'skill_share_link_prefix': 'zed://skill'})
    assert check('openlistener', 'open_listener_translation_map.json', 'open_listener_source_inventory.json', 25)
    print(f'Recorded 25 production bodies, {len(comments)} comments, {len(macros)} macros, {len(closures)} closures, 3 derives and 2 separate async blocks.')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
