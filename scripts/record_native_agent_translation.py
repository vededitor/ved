#!/usr/bin/env python3
"""Record rank-14 source provenance and declaration/comment coverage.

This reads source text; it does not execute or create behavioral tests. The
source has both a leading external test declaration and an inline test module.
Production helpers after the inline module must remain in the inventory.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent/src/agent.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '0d4a4e847d0355218b2c6eb0e5e37ae0a39d5cae35f6b24e3bc1d5075e3dc176'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


ROOT_SYMBOLS = {
    81: ['jitter_retry_delay', 'duration_from_seconds_f64'],
    125: ['SkillLoadingIssueData.from_load_error'],
    133: ['SkillLoadingIssueData.from_load_warning'],
    146: ['SkillLoadingIssueData.catalog_budget_exceeded'],
    175: ['NativeAvailableSkill.from_skill'],
    191: ['ambiguous_mcp_prompt_names'],
    282: ['NativeRetryAction.for_prompt'],
    698: ['NativeAgent.new_agent', 'NativeAgent.on_release'],
    827: ['NativeAgent.set_sibling_thread_host'],
    831: ['NativeAgent.sibling_thread_host_id'],
    1030: ['NativeAgent.language_models'],
    2982: ['Command.is_unqualified'],
    2988: ['Command.parse'],
    3038: ['strip_slash_command_prefix'],
    10958: ['mcp_message_content_to_acp_content_block'],
    10998: ['mcp_annotations_to_acp'],
}


def common_records(path):
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == SHA256, 'Expected the pinned rank-14 source'
    inv = inventory(path, include_production_suffix=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 146 and len(inv['comments']) == 342
    assert sum(bool(f.get('declaration_only')) for f in inv['functions']) == 2
    assert sum(bool(f.get('test_only')) for f in inv['functions']) == 1
    write('native_agent_source_inventory.json', inv)
    comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module nativeagent', '',
                '// Complete indexed production-source comment ledger for agent.rs.',
                '// Adapted ownership and continuation explanations also accompany the V logic.', '']
    ledger = []
    for comment in inv['comments']:
        line = comment['line']
        comments.extend([f'// agent.rs:{line}', *['// ' + text for text in comment['text'].splitlines()], ''])
        ledger.append({'source_line': line, 'text': comment['text'], 'v_files': ['nativeagent/source_comments.v']})
    (ROOT / 'modules/agent/nativeagent/source_comments.v').write_text('\n'.join(comments))
    write('native_agent_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    write('native_agent_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'clone_depth': 1, 'rank': 14, 'file': SOURCE,
        'bytes': len(data), 'lines': len(data.splitlines()), 'sha256': SHA256,
        'production_sections': inv['production_sections'],
        'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'],
        'production_function_count': 143, 'trait_declaration_count': 2,
        'source_comment_count': 342,
        'excluded_test_modules': [[9, 10], [4442, 10956]],
        'excluded_test_helpers': [{'rust_name': 'maximum_retry_delay_with_jitter', 'range': [87, 90]}],
        'production_suffix_functions': ['mcp_message_content_to_acp_content_block', 'mcp_annotations_to_acp'],
        'ranking_file': 'top 200.txt',
    })
    return inv


def record(path):
    inv = common_records(path)
    found = declarations('nativeagent')
    by_line = {}
    for part in ['catalog', 'execution', 'protocol']:
        document = json.loads((repo_path(ROOT, f'docs/native_agent_{part}_map.json')).read_text())
        for item in document['functions']:
            line = item['source_line']
            assert line not in by_line and line not in ROOT_SYMBOLS, f'Duplicate ownership at {line}'
            by_line[line] = item
    mapping = []
    for item in inv['functions']:
        line = item['source_line']
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item.get('test_only'):
            entry.update(status='excluded_test', v_symbols=[])
        else:
            if line in ROOT_SYMBOLS:
                symbols = ROOT_SYMBOLS[line]
            else:
                source = by_line[line]
                symbols = source.get('v_symbols') or [source['v_symbol']]
            entry.update(status='interface_declaration' if item.get('declaration_only') else 'translated',
                         v_symbols=symbols)
        entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols'] if symbol in found})
        mapping.append(entry)
    write('native_agent_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'nativeagent', 'functions': mapping,
        'ownership_adaptations': {
            'Arc_and_Entity': 'Borrowed registry handles and stable IDs retain identity; owned snapshots explicitly clone retained values.',
            'async_tasks': 'Typed pending state and completion handlers preserve suspension, cancellation, retry, and delivery ordering.',
            'weak_entities': 'Liveness and generation checks guard late completions and release callbacks.',
            'mutable_hash_map_entries': 'Clone, mutate, and explicitly write back owned entries.',
            'trait_objects': 'Concrete V adapters preserve the protocol entry points; missing native services use typed request/completion records.',
            'source_callbacks': 'Named V handlers perform source-local callback logic; hosts only deliver external events and results.',
        },
    })
    missing = [(entry['source_line'], symbol) for entry in mapping for symbol in entry['v_symbols'] if symbol not in found]
    if missing:
        print('Missing V symbols:', missing)
        return False
    print('Recorded 143 production bodies, two trait declarations, one excluded test helper, and all 342 comments.')
    return True


if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
