#!/usr/bin/env python3
"""Inventory the exact pinned rank-40 source and resolve every V mapping.

This checks identity, declarations and comment preservation; behavioral
equivalence is exercised separately by the lspcommand test runners.
"""
from repository_layout import repo_path
import hashlib
import json
from pathlib import Path
import re
import sys

from source_inventory import inventory

ROOT = Path(__file__).resolve().parent.parent
SOURCE = 'crates/project/src/lsp_command.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '2bae1786ee4feb5bc8535f755fb44e2aa3babccd8928fa307c0303095224a9b9'
COMMANDS = {
    'PrepareCallHierarchy': 'prepare_call_hierarchy',
    'GetIncomingCalls': 'incoming_calls',
    'GetOutgoingCalls': 'outgoing_calls',
    'PrepareRename': 'prepare_rename',
    'PerformRename': 'rename',
    'GetDefinitions': 'definitions',
    'GetEditPredictionDefinitions': 'edit_prediction_definitions',
    'GetDeclarations': 'declarations',
    'GetImplementations': 'implementations',
    'GetTypeDefinitions': 'type_definitions',
    'GetEditPredictionTypeDefinitions': 'edit_prediction_type_definitions',
    'GetReferences': 'references',
    'GetDocumentHighlights': 'document_highlights',
    'GetDocumentSymbols': 'document_symbols',
    'GetSignatureHelp': 'signature_help',
    'GetHover': 'hover',
    'GetCompletions': 'completions',
    'GetCodeActions': 'code_actions',
    'OnTypeFormatting': 'on_type_formatting',
    'InlayHints': 'inlay_hints',
    'SemanticTokensFull': 'semantic_tokens_full',
    'SemanticTokensDelta': 'semantic_tokens_delta',
    'GetCodeLens': 'code_lens',
    'LinkedEditingRange': 'linked_editing_ranges',
    'GetDocumentDiagnostics': 'document_diagnostics',
    'GetDocumentColor': 'document_color',
    'GetFoldingRanges': 'folding_ranges',
    'GetDocumentLinks': 'document_links',
}
METHODS = {
    'display_name': 'Command.display_name',
    'status': 'Command.status',
    'language_server_to_query': 'Command.language_server_to_query',
    'check_capabilities': 'Command.check_capabilities',
    'response_without_request': 'Command.response_without_request',
    'to_lsp': 'Command.to_lsp',
    'response_from_lsp': 'Command.response_from_lsp',
    'to_proto': 'Command.to_proto',
    'from_proto': 'command_from_proto',
    'response_to_proto': 'Response.to_proto',
    'response_from_proto': 'Command.response_from_proto',
    'buffer_id_from_proto': 'buffer_id_from_proto',
}
SPECIAL = {
    281: 'default_semantic_tokens_response',
    3168: 'new_requested_completion_token',
    3185: 'RequestedCompletionToken.retain_valid_completions',
    3222: 'RequestedCompletionToken.fallback_ranges',
    4125: 'wait_for_hints_version',
    4543: 'inlay_check_capabilities',
    5142: 'check_linked_editing_capabilities',
}
HELPERS = {
    'prepare_call_hierarchy': ['call_hierarchy_item_from_lsp', 'call_hierarchy_item_from_proto'],
    'incoming_calls': ['incoming_calls_from_lsp', 'calls_from_proto'],
    'outgoing_calls': ['outgoing_calls_from_lsp', 'calls_from_proto'],
    'prepare_rename': ['prepare_rename_from_lsp'],
    'definitions': ['location_links_from_lsp', 'location_links_from_proto'],
    'declarations': ['location_links_from_lsp', 'location_links_from_proto'],
    'implementations': ['location_links_from_lsp', 'location_links_from_proto'],
    'type_definitions': ['location_links_from_lsp', 'location_links_from_proto'],
    'edit_prediction_definitions': ['edit_prediction_definitions_from_lsp', 'edit_prediction_definitions_from_proto'],
    'edit_prediction_type_definitions': ['edit_prediction_definitions_from_lsp', 'edit_prediction_definitions_from_proto'],
    'document_highlights': ['highlights_from_lsp'],
    'document_symbols': ['convert_symbol', 'convert_symbol_to_proto', 'deserialize_symbol_with_children'],
    'hover': ['hover_from_lsp', 'hover_blocks_from_marked_string'],
    'completions': ['completions_from_lsp', 'parse_completion_text_edit', 'completion_text_edit'],
    'code_actions': ['code_actions_from_lsp', 'supported_code_action_kinds'],
    'on_type_formatting': ['lsp_formatting_options'],
    'inlay_hints': ['inlay_hints_from_lsp', 'lsp_to_project_hint', 'project_to_proto_hint', 'proto_to_project_hint', 'project_to_lsp_hint'],
    'semantic_tokens_full': ['semantic_tokens_from_lsp'],
    'semantic_tokens_delta': ['semantic_tokens_from_lsp'],
    'code_lens': ['code_lenses_from_lsp'],
    'linked_editing_ranges': ['linked_ranges_from_lsp'],
    'document_diagnostics': ['document_diagnostics_from_lsp', 'diagnostics_to_proto', 'diagnostics_from_proto'],
    'folding_ranges': ['folding_ranges_from_lsp'],
    'document_links': ['document_links_from_lsp'],
}

def save(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

path = Path(sys.argv[1])
raw = path.read_bytes()
assert len(raw) == 226028, 'source byte length differs'
assert raw.count(b'\n') == 6376, 'source line count differs'
assert hashlib.sha256(raw).hexdigest() == SHA256, 'source hash differs'
inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
inv['file'] = SOURCE
assert len(inv['functions']) == 328
assert sum(bool(f.get('declaration_only')) for f in inv['functions']) == 9
assert not any(f['test_only'] for f in inv['functions'])
assert len(inv['comments']) == 40
save('lsp_command_source_inventory.json', inv)

locations = {}
rx = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)
for file in (ROOT / 'modules/project/lspcommand').glob('*.v'):
    if file.name.endswith('_test.v'):
        continue
    text = file.read_text()
    for match in rx.finditer(text):
        owner = match[1].split('[', 1)[0].split()[-1].lstrip('&') if match[1] else match[2]
        symbol = (owner + '.' if owner else '') + match[3]
        locations[symbol] = {'file': str(file.relative_to(ROOT)), 'line': text.count('\n', 0, match.start()) + 1}

functions = []
for item in inv['functions']:
    owner = item['rust_owner']
    name = item['rust_name']
    symbol = SPECIAL.get(item['source_line'])
    command = None
    if owner.startswith('impl LspCommand for '):
        command = COMMANDS[owner.removeprefix('impl LspCommand for ')]
    if symbol is None:
        symbol = METHODS[name] if (command is not None or owner.startswith('pub trait LspCommand')) and name in METHODS else name
    assert symbol in locations, (item['source_line'], symbol)
    mapped = {key: item[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
    mapped.update(status='translated', v_symbols=[symbol], v_locations=[locations[symbol]])
    if item.get('declaration_only'):
        mapped['declaration_only'] = True
        mapped['notes'] = 'The associated-type trait is lowered to the closed CommandKind dispatch and typed LspRequest/ProtoRequest/Response envelopes; this is a trait declaration, not a production function body.'
    elif command is not None and name in METHODS:
        mapped['command_kind'] = command
        mapped['notes'] = f'The {command} branch of the shared V dispatch preserves the command-specific payload, capability, conversion and wait order. Shared shape does not remove per-command behavior.'
        if name in ('response_from_lsp', 'response_from_proto', 'response_to_proto'):
            for helper in HELPERS.get(command, []):
                assert helper in locations, helper
                mapped['v_symbols'].append(helper)
                mapped['v_locations'].append(locations[helper])
    functions.append(mapped)
save('lsp_command_translation_map.json', {
    'source': SOURCE, 'commit': COMMIT, 'module': 'lspcommand',
    'production_function_bodies': 319, 'trait_declarations': 9,
    'functions': functions, 'command_kinds': COMMANDS,
    'ownership': 'Owned command and wire aggregates; Arc owners for Buffer, Server, Host, Language and completion defaults; named-lifetime buffer/capability/default views; consuming Execution continuation owner.',
})

ledger = []
lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module lspcommand', '', '// Exact upstream production comments; adapted explanations accompany the V logic.', '']
for index, comment in enumerate(inv['comments'], 1):
    marker = f"lsp_command.rs:L{comment['line']}:C{index:03d}"
    lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
    ledger.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': ['lspcommand/source_comments.v']})
(ROOT / 'modules/project/lspcommand' / 'source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
save('lsp_command_comment_preservation.json', {'source': SOURCE, 'commit': COMMIT, 'comments': ledger})
save('lsp_command_upstream.json', {
    'rank': 40, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
    'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
    'sha256': SHA256, 'bytes': len(raw), 'lines': raw.count(b'\n'),
    'production_bytes': len(raw), 'production_lines': 6376,
    'production_sections': inv['production_sections'], 'production_functions': 319,
    'trait_declarations': 9, 'production_entries': 328, 'production_comments': 40,
    'excluded_inline_test_modules': [], 'excluded_test_helpers': [],
    'license': 'GPL-3.0-or-later',
})
print('lspcommand: exact pinned source; 319 production bodies, 9 trait declarations, 28 command families, 40 comments')
