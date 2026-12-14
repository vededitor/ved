#!/usr/bin/env python3
"""Regenerate exact rank-26 provenance, production inventory and comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/worktree/src/worktree.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '255cf2536074853b86fb2bde3b31abc9dfb35697a9676de57c0a65727059e274'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def symbol(item):
    line = item['source_line']
    special = {
        133: 'LoadedBinaryFile.debug_string', 251: 'default_work_directory',
        496: 'new_local', 628: 'new_remote', 1635: 'clone_repository_pair',
        2555: 'new_snapshot', 3909: 'LocalWorktree.debug_string',
        3915: 'Snapshot.debug_string', 3920: 'snapshot_debug_paths', 3928: 'snapshot_debug_ids',
        4031: 'file_for_entry', 4049: 'file_from_proto', 4085: 'file_from_dyn',
        4204: 'path_summary_zero', 4211: 'PathSummary.add_summary',
        4218: 'path_progress_zero', 4224: 'PathProgress.add_summary',
        4234: 'git_summary_zero', 4238: 'add_git_path_summary',
        4247: 'PathTarget.cmp_git_progress', 4257: 'path_key_zero',
        4261: 'PathKey.add_path_summary', 4267: 'traversal_progress_zero',
        4271: 'TraversalProgress.add_path_summary', 4277: 'new_entry',
        4391: 'default_entry_summary', 4404: 'entry_summary_zero',
        4447: 'path_entry_summary_zero', 4457: 'project_entry_id_zero',
        4470: 'default_path_key', 4476: 'path_key_zero',
        4864: 'normalized_events_for_worktree', 4993: 'skip_ix',
        7048: 'traversal_progress_zero', 7062: 'default_traversal_progress',
        7083: 'new_traversal', 7200: 'PathTarget.cmp', 7206: 'PathTarget.cmp_traversal',
        7223: 'traversal_target_path', 7227: 'traversal_target_successor',
        7256: 'TraversalTarget.cmp_path_summary',
        7287: 'entry_to_proto', 7311: 'entry_from_proto',
        7356: 'new_project_entry_id', 7360: 'project_entry_id_from_proto',
        7368: 'project_entry_id_from_usize',
    }
    if line in special:
        return special[line]
    owner, name = item['rust_owner'], item['rust_name']
    if owner == 'free':
        return name
    if ' for ' in owner:
        owner = owner.rsplit(' for ', 1)[1]
    else:
        owner = re.sub(r"^impl(?:<'[^>]+>)?\s+", '', owner)
    owner = owner.split('<', 1)[0].strip()
    return owner + '.' + name


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-26 worktree.rs'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 318
    assert sum(not item['test_only'] for item in inv['functions']) == 304
    assert len(inv['comments']) == 450
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 7915}]
    write('worktree_source_inventory.json', inv)
    write('worktree_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'rank': 26, 'rank_file': 'top 200.txt',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_function_entries': 304, 'production_bodies': 304,
        'excluded_test_helpers': 14, 'comments': 450,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/worktree/Cargo.toml',
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg'],
    })
    comment_lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
                     '// Exact source comments from the rank-26 inventory.',
                     '// Adapted comments also accompany the executable V logic.',
                     'module worktree', '']
    comments = []
    for index, item in enumerate(inv['comments'], 1):
        marker = f"worktree.rs:L{item['line']}:C{index:03d}"
        comment_lines.extend(['// ' + marker, *['// ' + line for line in item['text'].splitlines()], ''])
        comments.append({'source_line': item['line'], 'marker': marker, 'text': item['text'], 'v_file': 'worktree/source_comments.v'})
    (ROOT / 'modules/project/worktree/source_comments.v').write_text('\n'.join(comment_lines).rstrip() + '\n')
    write('worktree_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('worktree')
    entries = []
    missing = []
    for item in inv['functions']:
        entry = {field: item[field] for field in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        symbols = [] if item['test_only'] else [symbol(item)]
        for value in symbols:
            if value not in found: missing.append((item['source_line'], value))
        entry.update(status='excluded_test' if item['test_only'] else 'translated', v_symbols=symbols,
                     v_files=sorted({found[value] for value in symbols if value in found}))
        entries.append(entry)
    assert not missing, f'Missing mapped declarations: {missing}'
    write('worktree_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'worktree',
        'scope': 'All 304 production bodies and source-local continuations in lines 1–7915; 14 test-only records and the inline test module excluded.',
        'functions': entries,
        'source_local_continuations': ['WorktreeContext.advance_task', 'WorktreeContext.advance_task_body',
            'WorktreeContext.advance_remote_operation', 'WorktreeContext.advance_remote_copy',
            'WorktreeContext.advance_local_copy', 'WorktreeContext.advance_observer',
            'WorktreeContext.apply_remote_updates', 'WorktreeContext.apply_scan_state',
            'BackgroundScanner.run', 'BackgroundScanner.scan_dirs', 'BackgroundScanner.update_ignore_statuses_for_paths',
            'BackgroundScanner.advance_ignore_statuses', 'BackgroundScanner.finish_event_scan',
            'WorktreeContext.advance_detached_observers'],
        'ownership_adaptations': {
            'Entity/WeakEntity': 'One owned WorktreeContext holds canonical state; File clones share a sync.arc Arc owning one entity lease, with a mutex-protected context-specific final-release queue. Explicit handler/load leases preserve strong captures and dead-target checks preserve weak continuations.',
            'Arc/native handles': 'OwnedNativeResource/NativeOwner clones retain actual filesystem, exported client, compiled matcher and root-file references. Independent watcher, reader, callback and task captures use fresh host-issued NativeLease tokens and explicit release. Snapshot/setting clones own their native resources.',
            'Snapshot/SumTree': 'Owned immutable snapshots with component-ordered traversal and bidirectional entry indices; source-local edits and summaries remain V logic.',
            'Task/Future/Stream': 'Pending task/request records, completion queues, source continuations, ordered observer acknowledgement and explicit cancellation.',
            'AtomicUsize/Mutex': 'The one owned context serializes entry-ID allocation and foreground/background commits; scanner directory ranges reserve contiguous IDs.',
            'Native filesystem awaits': 'Primitive synchronous FsBridge replies drive local scanner algorithms, yielding between directory/ignore jobs through advance(now_ms); foreground file/RPC/observer operations use actual pending queues. No fabricated native success is provided.',
        },
    })
    print(f'worktree: recorded 304 production bodies, 14 excluded test entries and {len(comments)} comments.')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_worktree_translation.py PATH_TO_EXACT_worktree.rs')
    record(Path(sys.argv[1]))
