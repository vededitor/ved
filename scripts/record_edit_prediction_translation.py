#!/usr/bin/env python3
"""Record exact rank-64 production coverage and preserved comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/edit_prediction/src/edit_prediction.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '18d6f4aba61536512dd9b222d352ec679d0b29ed8d3219f27f5efe6254165f9e'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    source = raw.decode()
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 101 and sum(f['test_only'] for f in inv['functions']) == 1
    assert len(inv['comments']) == 66
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 3640}]
    write('edit_prediction_source_inventory.json', inv)
    write('edit_prediction_upstream.json', {
        'rank': 64, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256, 'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'bytes': len(raw), 'lines': len(raw.splitlines()), 'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 100, 'production_function_bodies': 100, 'trait_declarations': 0,
        'excluded_test_helpers': 1, 'production_comments': 66,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/edit_prediction/Cargo.toml',
        'license_evidence_blob_sha': '681e195821c767a413bb83eecbd4c960abde4883',
        'ownership_reference': 'https://github.com/vlang/v/blob/master/doc/ownership.md',
        'supplemental_sources': [
            {'path': 'crates/edit_prediction/src/prediction.rs', 'blob_sha': '592d5e3b1af13d185983af4ebf75fde19bc8b39e', 'sections': 'prediction representation and native interpolation boundary'},
            {'path': 'crates/cloud_llm_client/src/cloud_llm_client.rs', 'blob_sha': '3173463b8ffc271caac7bcb743061e12a5125298', 'sections': 'headers, rejection and trigger wire contracts, maximum100'},
            {'path': 'crates/cloud_llm_client/src/predict_edits_v3.rs', 'blob_sha': '2ffb32840d6336a8318cbec11ae19eab7cc05111', 'sections': 'raw request omission, flattened v3 request, mode headers'},
            {'path': 'crates/cloud_llm_client/src/predict_edits_v4.rs', 'blob_sha': '62f58f00bfe9b65000328d50f9726ae948ed3069', 'sections': 'flattened v4 request'},
            {'path': 'crates/cloud_api_types/src/cloud_api_types.rs', 'blob_sha': '8c00b45abd2e96c48982afc879630e556e6d010d', 'sections': 'settled/feedback/sample wire shapes and maximum32'},
            {'path': 'crates/zeta_prompt/src/zeta_prompt.rs', 'blob_sha': '2ef5bba5ed78e5faa3ee2df0d172c3c52165d4ff', 'sections': 'event/related-file serialization and ZetaFormat parsing'},
            {'path': 'crates/text/src/text.rs', 'blob_sha': '6718afdecb5266fcec91e42b74afff241d71e160', 'sections': 'anchor_range_inside'},
            {'path': 'crates/text/src/anchor.rs', 'blob_sha': '3108959f5f01e5c843916dcb3836d52443c53282', 'sections': 'strict AnchorRangeExt::overlaps'},
            {'url': 'https://docs.rs/semver/1.0.28/src/semver/impls.rs.html', 'sections': 'Prerelease and BuildMetadata total ordering; MIT OR Apache-2.0'},
        ],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Every indexed comment in the complete pinned production source is preserved.', 'module editprediction', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"edit_prediction.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_file': 'editprediction/source_comments.v'})
    (ROOT / 'modules/agent/edit_prediction/editprediction/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('edit_prediction_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    names = {
        147: 'jumps_enabled_for_staff', 275: 'stored_event_can_merge', 384: 'project_events',
        499: 'project_clear_history', 707: 'finalize_last', 981: 'new_store',
        1074: 'raw_config_from_env', 3506: 'upsell_dismissed', 3619: 'workspace_copilot_for_project',
    }
    extra = {
        'new_store': ['poll_available_experiments', 'handle_user_store_event', 'show_free_plan_edit_predictions_ended_notice_once'],
        'refresh_available_experiments': ['poll_available_experiments', 'process_experiments_response'],
        'ensure_git_changed_file_sets_loading': ['poll_git_changed_file_sets'],
        'get_or_init_project': ['project_released'],
        'register_buffer_impl': ['buffer_edited', 'buffer_released', 'worktree_released'],
        'cancel_pending_prediction': ['detach_store_background', 'poll_predictions_after_store_release'],
        'queue_prediction_refresh': ['poll_prediction_refreshes', 'poll_pending_prediction', 'complete_pending_request', 'apply_prediction_result'],
        'request_prediction_internal': ['poll_request_prediction', 'capture_prompt_boundary'],
        'run_settled_predictions_worker': ['prepare_settled_capture', 'append_prepared_capture'],
        'send_settled_batches': ['poll_settled_batch', 'advance_settled_chunk', 'settled_batch_json'],
        'send_api_request': ['poll_http_task', 'handle_http_reply', 'retry_http_task'],
        'rate_prediction': ['poll_feedback_tasks', 'feedback_json'],
        'init': ['workspace_created', 'reset_onboarding', 'open_onboarding', 'reinstall_copilot'],
        'show_free_plan_edit_predictions_ended_notice_once': ['free_plan_notice_upgrade_clicked'],
    }
    found = declarations('editprediction')
    functions = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[], note='cfg(test) Deref convenience implementation; excluded from production')
        else:
            symbol = names.get(item['source_line'], item['rust_name'])
            symbols = [symbol, *extra.get(symbol, [])]
            assert all(s in found for s in symbols), (item, symbols)
            entry.update(status='translated', v_symbols=symbols, v_files=sorted(set(found[s] for s in symbols)))
        functions.append(entry)
    macros = []
    masked = mask_rust(source)[0]
    for match in re.finditer(r'\b((?:\w+::)*\w+)!\s*[({\[]', masked):
        line = masked.count('\n', 0, match.start()) + 1
        owners = [f for f in functions if f['status'] == 'translated' and f['source_line'] <= line <= f['end_line']]
        if line == 114: symbols = ['action_names']
        elif line == 151: symbols = ['register_jumps_feature', 'jumps_enabled_for_staff']
        else:
            assert owners, (line, match.group(1))
            symbols = min(owners, key=lambda f: f['end_line'] - f['source_line'])['v_symbols']
        macros.append({'source_line': line, 'name': match.group(1), 'status': 'translated', 'v_symbols': symbols})
    assert len(macros) == 39
    write('edit_prediction_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'editprediction',
        'production_function_bodies': 100, 'trait_declarations': 0,
        'functions': functions, 'macros': macros, 'excluded_macros': [],
        'closures_and_continuations': [{'source_function': name, 'v_symbols': symbols} for name, symbols in extra.items()],
        'ownership_adaptations': {
            'Arc/Weak/native entities': 'NativeHandle and WeakHandle own Arc/Weak leases; persistent ProjectState stores Weak handles; pending request captures retain strong project owners.',
            'Arc<Event>': 'SharedEvent retains immutable event allocation identity; read access returns an owned snapshot.',
            'StoredFileContext': 'Arc-owned shared storage with explicit locked final cleanup and WeakFileContext lookup entries.',
            'Tasks': 'SharedTask caches typed pending/ready/error replies; owned tickets release/cancel native tasks. Local state machines own debounce, throttle, cancellation, worker batching and continuations.',
            'Detached tasks': 'detach_store_background transfers executor-owned rejection, settled-batch and feedback work before GPUI releases the store; poll_detached_work finishes it independently.',
            'Options and maps': 'Optional owner values use zero-or-one arrays and checked pops; identity maps use linear vectors to avoid owning map projection aliasing. Copy-only Options retain Option semantics.',
            'Methods': 'Ordinary free functions with explicit receiver parameters preserve pinned ownership cleanup metadata; only required IClone/Drop and error hooks remain methods.',
        },
        'native_adapter_boundaries': [
            'GPUI entity/global/subscription/workspace event routing, native resources and executor polling',
            'language/text CRDT anchors, snapshots, edits_since and native buffer/project snapshots',
            'RelatedExcerptStore, license watcher live channel, git history, editable context and captured context',
            'zeta/fim/sweep/mercury/Copilot provider services and prediction interpolation/preview',
            'unified diff, locality syntax expansion, Tree-sitter errors and kept-rate metrics',
            'HTTP transport, client-authenticated retry verdict/token, usage parser, foreign response codec, zstd and UUID',
            'KeyValueStore, settings writes, app notifications/telemetry and external feedback submission',
        ],
    })
    print('editprediction: 100 production bodies, 1 excluded test helper, 66 comments, 39 macros recorded')


if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: record_edit_prediction_translation.py PATH_TO_EXACT_edit_prediction.rs')
    record(Path(sys.argv[1]))
