#!/usr/bin/env python3
"""Reproduce the complete rank-91 production inventory and V traceability."""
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
SOURCE = 'crates/language_models_cloud/src/language_models_cloud.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '72231ca0b737e95e00afd052d7efbcf3c61ffca314882f3aeda473f20c14ec3b'
COMMENT_GROUPS = [
    (55, 55, 'native.v', 'pub struct NativeApi', ['Host.auth_context'], 'Typed adapter contract for acquiring and refreshing LLM authentication tokens.'),
    (69, 71, 'native.v', 'pub fn (host &Host) has_data_retention_consent', ['Host.has_data_retention_consent'], 'Whether the user consented to upstream providers retaining inference logs\nfor models whose LanguageModel.requires_data_retention flag is set.'),
    (75, 76, 'types.v', 'pub struct LlmRequestError', ['LlmRequestError.into_completion_error'], 'Why an authenticated request to the Zed LLM service failed before a response arrived.'),
    (79, 79, 'types.v', 'pub enum RequestErrorKind', ['LlmRequestError.into_completion_error'], 'The token variant records that the token provider could not supply an LLM token.'),
    (89, 92, 'errors.v', 'pub fn (failure LlmRequestError) into_completion_error', ['LlmRequestError.into_completion_error'], 'Classify a failure as a completion error for the requested host.\n\nCredential and billing failures during token acquisition become provider\nrejections, keeping them distinct from connectivity failures.'),
    (154, 157, 'requests.v', 'pub fn authenticated_llm_request', ['authenticated_llm_request'], 'Send an authenticated request to the Zed LLM service. Retry once with a\nrefreshed token when the server rejects the cached token or marks it expired.\nReturn the raw response so callers can inspect headers and stream its body.'),
    (193, 193, 'types.v', 'pub struct ModelMode', ['into_anthropic_model_mode'], 'The optional reasoning-token budget must be lower than the model\'s max_output_tokens.'),
    (418, 427, 'types.v', 'pub struct CloudApiError', ['ApiError.into_completion_error'], 'An error response from Zed\'s cloud API.\n\nExample upstream HTTP error JSON:\n```json\n{\n  "code": "upstream_http_error",\n  "message": "Received an error from the Anthropic API: upstream connect error or disconnect/reset before headers, reset reason: connection timeout",\n  "upstream_status": 503\n}\n```'),
    (456, 457, 'errors.v', 'suffix := cloud.code', ['ApiError.into_completion_error', 'parse_status'], 'Use the status encoded in a code such as upstream_http_429 when a valid\nJSON upstream_status did not already take precedence.'),
    (500, 500, 'models.v', 'pub fn language_model', ['language_model'], 'Describe a model from the Zed cloud model list.'),
    (563, 563, 'models.v', 'prompt_compaction_strategy:', ['language_model'], 'Anthropic invalidates cached messages when tool_choice changes.'),
    (582, 582, 'models.v', 'pub fn requires_data_retention', ['requires_data_retention'], 'Anthropic cannot offer Fable models with Zero Data Retention.'),
    (706, 706, 'models.v', 'pub fn (provider &CloudModelProvider) config', ['CloudModelProvider.config'], 'Return the current model configuration if the model list still contains it.\nThe returned Arc lease owns a shared reference to that immutable configuration.'),
    (788, 789, 'provider.v', 'pub fn (provider &CloudModelProvider) compact_open_ai', ['CloudModelProvider.compact_open_ai'], 'Explicit compaction uses OpenAI\'s dedicated compact operation through\nthe cloud /completions/compact endpoint.'),
    (806, 808, 'provider.v', "options := ConversionOptions{protocol: .open_ai_responses", ['CloudModelProvider.compact_open_ai'], 'Cloud proxies to OpenAI\'s infrastructure. The resulting compaction state\nis owned by and interchangeable with OpenAI, rather than the cloud transport.'),
    (888, 888, 'provider.v', 'pub fn (provider &CloudModelProvider) compact(', ['CloudModelProvider.compact'], 'Compact the request conversation using the listed model.'),
    (919, 921, 'provider.v', '// The capability guard currently rules these out', ['CloudModelProvider.compact'], 'The explicit-compaction guard currently makes these provider branches\nunreachable. A future provider mismatch returns the same unsupported error\ninstead of panicking.'),
    (932, 933, 'provider.v', 'pub fn (provider &CloudModelProvider) count_input_tokens', ['CloudModelProvider.count_input_tokens'], 'Count request input tokens for the listed model. Return an absent Number\nwhen its upstream provider cannot count them.'),
    (1007, 1007, 'provider.v', 'pub fn (provider &CloudModelProvider) stream_completion', ['CloudModelProvider.stream_completion'], 'Stream a completion of the request from the listed model.'),
    (1188, 1189, 'requests.v', 'fn google_request', ['google_request'], 'A thread retains effort across model switches. Gemini rejects levels that\nthe new model does not accept, including every level for thinking-budget models.'),
    (1345, 1349, 'types.v', 'pub struct ResponseStreamError', ['ResponseStreamError.into_completion_error'], 'A failure while reading the streamed completion response body.\n\nKeep a typed read/deserialize error so consumers can attach the provider\nand construct a structured CompletionError without a runtime downcast.'),
]
FUNCTIONS = {
    59: ['Host.auth_context'], 60: ['Host.cached_token'], 64: ['Host.refresh_token'],
    69: ['Host.has_data_retention_consent'],
    89: ['LlmRequestError.into_completion_error'], 143: ['payment_required_error'],
    154: ['authenticated_llm_request', 'send_authenticated'],
    199: ['into_anthropic_model_mode'], 218: ['perform_llm_completion'],
    237: ['perform_llm_compaction'], 256: ['perform_llm_request'],
    332: ['anthropic_request'], 366: ['open_ai_request'], 399: ['needs_llm_token_refresh'],
    439: ['deserialize_optional_status_code'], 448: ['ApiError.into_completion_error', 'parse_status'],
    500: ['language_model'], 581: ['requires_data_retention'], 586: ['supports_explicit_compaction'],
    606: ['new_provider'], 623: ['CloudModelProvider.refresh_models'], 637: ['fetch_models_request'],
    669: ['CloudModelProvider.update_models'], 699: ['CloudModelProvider.clear_models'],
    706: ['CloudModelProvider.config'], 718: ['CloudModelProvider.check_data_retention_consent'],
    731: ['CloudModelProvider.compact_anthropic', 'CloudModelProvider.start_stream'],
    788: ['CloudModelProvider.compact_open_ai', 'wait_raw'], 888: ['CloudModelProvider.compact'],
    932: ['CloudModelProvider.count_input_tokens'],
    1007: ['CloudModelProvider.stream_completion', 'CloudModelProvider.start_stream', 'google_request', 'x_ai_request'],
    1247: ['CloudModelProvider.models'], 1251: ['CloudModelProvider.default_model'],
    1255: ['CloudModelProvider.default_fast_model'], 1259: ['CloudModelProvider.recommended_models'],
    1264: ['map_cloud_completion_events', 'CompletionStream.poll'], 1334: ['provider_name'],
    1356: ['ResponseStreamError.into_completion_error'], 1371: ['response_lines', 'ResponseLines.poll'],
}

def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'cloud_models_{suffix}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False)+'\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'rank 91 source differs from the pinned revision'
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 39 and len(inv['comments']) == 51
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1399}]
    write('source_inventory', inv)
    found = declarations('cloudmodels')
    # Adapt all original comment groups beside the functions/types they explain.
    # Separate markers make this pass reproducible without touching hand-written
    # implementation notes or the exact, original-source comment ledger.
    for file in {group[2] for group in COMMENT_GROUPS}:
        target = ROOT / 'modules/llm/providers/cloudmodels' / file
        text = re.sub(r'^[ \t]*// BEGIN translated source comments L\d+-L\d+\n.*?^[ \t]*// END translated source comments\n', '', target.read_text(), flags=re.M | re.S)
        target.write_text(text)
    translated_comments = {}
    for first, last, file, anchor, symbols, explanation in COMMENT_GROUPS:
        target = ROOT / 'modules/llm/providers/cloudmodels' / file
        text = target.read_text()
        # vfmt may split a struct initializer after the opening brace.
        candidates = [anchor]
        if anchor.startswith('options := ConversionOptions{'):
            candidates.append('options := ConversionOptions{')
        position = next((text.find(a) for a in candidates if a in text), -1)
        assert position >= 0, (file, anchor)
        position = text.rfind('\n', 0, position) + 1
        indent = re.match(r'[ \t]*', text[position:])[0]
        block = '\n'.join(indent+'// '+line if line else indent+'//' for line in explanation.splitlines())
        insertion = indent+f'// BEGIN translated source comments L{first}-L{last}\n'+block+'\n'+indent+'// END translated source comments\n'
        target.write_text(text[:position]+insertion+text[position:])
        for line in range(first, last+1):
            translated_comments[line] = {'translated_v_file': 'cloudmodels/'+file,
                'translated_comment': block, 'implementation_symbols': symbols}
    def targets(symbols):
        assert all(symbol in found for symbol in symbols), [s for s in symbols if s not in found]
        return {'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}
    def enclosing(line):
        return next(f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'])
    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        item.update(status='translated', **targets(FUNCTIONS[function['source_line']]))
        if function.get('declaration_only'): item['mapping_kind'] = 'typed_native_adapter'
        functions.append(item)
    production = ''.join(raw.decode().splitlines(keepends=True)[:1399])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        macros.append({'source_line': line, 'rust_name': match[1]+'!', 'status': 'translated', **targets(FUNCTIONS[enclosing(line)['source_line']])})
    ownership = ('Borrowing closures become local loops and branches. Native await calls retain owned request and host leases until they complete; '
                 'incremental stream poll state owns its queue, mapper, body and limiter lease. Returned payloads are moved, and retaining a shared model/service uses Arc.clone().')
    closures = [{'source_line': line, 'source_parameters': production[start:end], 'status': 'translated',
                 'ownership': ownership, **targets(FUNCTIONS[enclosing(line)['source_line']])}
                for line, start, end in closure_sites(masked)]
    async_blocks = []
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked):
        line = masked[:match.start()].count('\n') + 1
        async_blocks.append({'source_line': line, 'status': 'translated', 'ownership': ownership,
                             **targets(FUNCTIONS[enclosing(line)['source_line']])})
    derives = []
    for match in re.finditer(r'#\[derive\([^]]*\)\]', masked):
        line = masked[:match.start()].count('\n') + 1
        derives.append({'source_line': line, 'status': 'translated', 'v_files': ['cloudmodels/types.v', 'cloudmodels/errors.v', 'cloudmodels/native.v'],
                        'adaptation': 'Scalar enum/option records preserve Default and equality; owning data derives IClone. Typed IError msg/code methods preserve error variants; serde request/response and JSON-schema integration are explicit native dependency contracts.'})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'cloudmodels',
        'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': async_blocks,
        'ownership_adaptations': {
            'mode': 'Unmodified V -ownership, no unsafe ownership bypasses.',
            'sharing': 'ModelLease, Host, per-provider LimiterSet and private StreamCore use real sync.arc.Arc. Active streams retain the registry independently of their provider; clone retains allocation identity.',
            'borrowing': 'Read-only internal inputs use scoped & references. Public catalog/default views own Arc leases; ModelLease.get returns an independent immutable configuration snapshot so no borrowed view can outlive its owner.',
            'resources': 'Response bodies, incremental streams, mapper state and rate-limit permits have unique owners and cleanup on early exits.',
            'await': 'Native calls block to resolve each Rust await; adapters must retain/reject concrete native work, never synthesize success. Stream poll returns pending/item/done and the executor adapter receives the original background choice.',
            'external': 'Token/HTTP, serde, sibling request converters, provider event mappers, native scheduler, rate limiter and compaction collector are typed contracts; all selected-file branching and state machines remain in V.',
        }})
    ledger = 'cloudmodels/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
             'module cloudmodels', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"language_models_cloud.rs:L{comment['line']}:C{index:03d}"
        lines += ['// '+marker] + ['// '+text for text in comment['text'].splitlines()] + ['']
        translated = translated_comments[comment['line']]
        symbols = translated['implementation_symbols']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger]+sorted({found[s] for s in symbols}), **translated})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip('\n')+'\n')
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    write('upstream', {'rank': 91, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': '5d51126997d1e46204ce12642fda1f49bd81f71b', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': 35, 'interface_declarations': 4, 'production_comments': 51,
        'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives), 'separate_async_blocks': len(async_blocks),
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'license': 'GPL-3.0-or-later',
        'license_source': 'crates/language_models_cloud/Cargo.toml', 'cargo_git_blob': '611106cab8f06d6918665ef728f6cdda6386c3e5'})
    assert check('cloudmodels', 'cloud_models_translation_map.json', 'cloud_models_source_inventory.json', 39)
    print(f'Recorded rank 91: 35 bodies, 4 interface declarations, 51 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks.')

if __name__ == '__main__': record(Path(sys.argv[1]))
