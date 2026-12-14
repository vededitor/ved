#!/usr/bin/env python3
"""Regenerate rank 98 source coverage and exact production-comment ledgers."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/context_server/src/oauth.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = 'ff1ac627405410a27c768db48fd0b86fff4c7f3f61faea875631ca5bf2e294e3'

FUNCTIONS = {
    39: ['require_https_or_loopback', 'ipv6_loopback'],
    65: ['validate_oauth_url', 'blocked_ipv4', 'ipv4_text'],
    163: ['OAuthClientRegistration.str', 'redacted_optional'],
    183: ['OAuthTokens.str', 'redacted_optional', 'display_expiry'],
    218: ['OAuthSession.str'],
    243: ['parse_bearer_error'],
    267: ['parse_www_authenticate', 'split_whitespace'],
    316: ['parse_auth_params', 'rust_whitespace', 'trim_unicode', 'unicode_lowercase', 'unicode_sigma_is_final', 'unicode_case_mapping', 'unicode_in_ranges'],
    383: ['protected_resource_metadata_urls'],
    410: ['auth_server_metadata_urls'],
    453: ['canonical_server_uri'],
    476: ['select_scopes'],
    510: ['determine_registration_strategy'],
    538: ['PkceChallenge.str'],
    546: ['generate_pkce_challenge', 'pkce_from_random'],
    565: ['build_authorization_url', 'form_encode', 'form_body'],
    609: ['TokenResponse.str', 'display_optional'],
    623: ['into_tokens'],
    645: ['OAuthTokenError.str', 'OAuthTokenError.msg', 'OAuthTokenError.code'],
    656: ['token_exchange_params'],
    679: ['token_refresh_params'],
    710: ['dcr_registration_body', 'encode_dcr_body', 'json_quote', 'json_strings'],
    745: ['fetch_protected_resource_metadata', 'protected_resource_candidates', 'same_origin'],
    813: ['fetch_auth_server_metadata'],
    863: ['discover'],
    897: ['resolve_client_registration'],
    933: ['perform_dcr'],
    982: ['exchange_code'],
    1006: ['refresh_tokens'],
    1019: ['post_token_request', 'form_body'],
    1072: ['OAuthCallback.str'],
    1081: ['parse_callback_query'],
    1092: ['start_callback_server', 'CallbackFuture.poll', 'release_callback', 'CallbackFuture.drop'],
    1124: ['fetch_json', 'send', 'read_body', 'decode'],
    1194: ['OAuthTokenProvider.access_token'],
    1197: ['OAuthTokenProvider.try_refresh'],
    1213: ['new_provider'],
    1225: ['access_token_is_expired'],
    1236: ['McpOAuthTokenProvider.access_token'],
    1244: ['McpOAuthTokenProvider.try_refresh'],
}

CLOSURES = [(168, '|_|'), (188, '|_|'), (297, '|v|'), (299, '|e|'),
    (303, '|v|'), (305, '|v|'), (324, '|c: char|'), (369, '|c: char|'),
    (614, '|_|'), (627, '|secs|'), (722, '|gt|'), (722, '|s|'),
    (792, '||'), (824, '||'), (839, '||'), (842, '||'), (877, '||'),
    (883, '|m|'), (1028, '|(k, v)|'), (1146, '||'),
    (1226, '|expires_at|'), (1229, '|now_with_buffer|')]

def write(name, value):
    (repo_path(ROOT, Path("docs") / ('oauth_' + name + '.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'different OAuth source revision'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 40 and len(inv['comments']) == 201
    assert sum(f.get('declaration_only', False) for f in inv['functions']) == 2
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1294}]
    write('source_inventory', inv)
    found = declarations('contextserveroauth')
    def target(symbols):
        assert all(symbol in found for symbol in symbols), [symbol for symbol in symbols if symbol not in found]
        return {'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}
    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        item.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        if function.get('declaration_only'): item['mapping_kind'] = 'interface_declaration'
        functions.append(item)
    def enclosing(line):
        return next(f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'])
    prefix = ''.join(raw.decode().splitlines(keepends=True)[:1294])
    masked, _ = mask_rust(prefix)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        owner = enclosing(line)
        macros.append({'source_line': line, 'rust_name': match[1]+'!', 'status': 'translated', **target(FUNCTIONS[owner['source_line']])})
    closures = []
    for line, parameters in CLOSURES:
        assert parameters in prefix.splitlines()[line-1], (line, parameters)
        owner = enclosing(line)
        closures.append({'source_line': line, 'source_parameters': parameters, 'status': 'translated',
                         'ownership': 'Synchronous borrowed closure becomes a local branch/loop/helper; returned strings and collections own independent storage.',
                         **target(FUNCTIONS[owner['source_line']])})
    derives = []
    for match in re.finditer(r'#\[derive\(([^)]*)\)\]\s*(?:pub\s+)?(?:struct|enum)\s+(\w+)', prefix):
        line = prefix[:match.start()].count('\n') + 1
        equality = {'WwwAuthenticate': ['www_authenticate_equal'], 'ClientRegistrationStrategy': ['registration_strategy_equal'], 'OAuthTokenError': ['token_error_equal']}.get(match[2], [])
        derives.append({'source_line': line, 'rust_type': match[2], 'rust_derives': [s.strip() for s in match[1].split(',')],
                        'status': 'translated', 'v_symbols': equality, 'v_files': ['contextserveroauth/types.v', 'contextserveroauth/redaction.v'] + (['contextserveroauth/equality.v'] if equality else []),
                        'adaptation': 'V IClone derives independent owning copies; scalar enums/option records retain value equality. Serde decode/encode is an explicit typed native dependency; secret-bearing Debug implementations are custom redacted str methods.'})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'contextserveroauth',
        'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives,
        'async_blocks': [{'source_line': 1108, 'async_move': True, 'status': 'translated',
            'ownership': 'CallbackFuture owns its receiver ID and a strong Host Arc lease. poll maps ready, inner error, and channel shutdown; Drop closes the receiver once and then releases the host.',
            **target(['start_callback_server', 'CallbackFuture.poll', 'CallbackFuture.drop'])}],
        'ownership_adaptations': {
            'mode': 'Unmodified V -ownership; no unsafe or ownership bypasses.',
            'borrows': 'Read-only inputs use explicit & references; returned strings, URL snapshots, metadata, token/session records are owning values with IClone.',
            'shared': 'Host and McpOAuthTokenProvider own real sync.arc.Arc control blocks; provider data uses shared locks. Last-drop releases native service and sender resources.',
            'await': 'HTTP adapter calls block until each native await resolves. Source ordering, fallback and errors remain local; no synthetic successful HTTP result. Provider lock is released across HTTP refresh.',
            'callback': 'Unique CallbackFuture cannot be cloned; it retains the service during native callback wait and cancels on drop.',
            'secrets': 'All seven source-specific Debug/Display impls have explicit translated methods; tokens, refresh tokens, client secrets, verifier, code and state retain redaction.',
        }})
    ledger = 'contextserveroauth/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
             'module contextserveroauth', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"oauth.rs:L{comment['line']}:C{index:03d}"
        lines += ['// '+marker] + ['// '+line for line in comment['text'].splitlines()] + ['']
        owner = next((f for f in inv['functions'] if f['source_line'] <= comment['line'] <= f['end_line']), None)
        symbols = FUNCTIONS[owner['source_line']] if owner else ['discover']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger]+sorted({found[s] for s in symbols}), 'implementation_symbols': symbols})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines)+'\n')
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    write('upstream', {'rank': 98, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
          'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
          'git_blob': 'ea94b830ccf636c1b9bf4f348f3d3109d5551115', 'sha256': SHA,
          'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
          'production_functions': 38, 'interface_declarations': 2, 'production_comments': 201,
          'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives), 'separate_async_blocks': 1,
          'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
          'license': 'GPL-3.0-or-later', 'license_source': 'crates/context_server/Cargo.toml',
          'cargo_git_blob': '3ed8c341c1b301cc5d3a01fc06c34f3aba60eb69'})
    assert check('contextserveroauth', 'oauth_translation_map.json', 'oauth_source_inventory.json', 40)
    print(f'Recorded rank 98: 38 bodies, 2 interface declarations, 201 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, 1 async block.')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
