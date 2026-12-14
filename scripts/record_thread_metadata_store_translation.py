#!/usr/bin/env python3
"""Exact rank-54 source function/comment/SQL/macro provenance ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
import ast
import sqlite3

from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent_ui/src/thread_metadata_store.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '19ea4e998d67d81c4f56ed5655146207ce61d366aa27817b294bca98300bd86b'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def test_sql():
    """Execute the actual V literals against SQLite, including historical rows."""
    source = (ROOT / 'modules/agent/threadmetadatastore/schema.v').read_text()
    migrations = [ast.literal_eval(item) for item in re.findall(r"^\s*('(?:\\.|[^'\\])*'),\s*$", source, re.M)]
    queries = {name: ast.literal_eval(value) for name, value in re.findall(r"^pub const (\w+) = ('(?:\\.|[^'\\])*')\s*$", source, re.M)}
    assert len(migrations) == 12 and len(queries) == 14  # includes the domain name
    connection = sqlite3.connect(':memory:')
    connection.execute('PRAGMA foreign_keys=ON')
    for migration in migrations[:7]:
        connection.executescript(migration)
    connection.execute("INSERT INTO sidebar_threads(session_id,title,updated_at) VALUES ('native','old','2024-01-01T00:00:00+00:00')")
    connection.execute("INSERT INTO archived_git_worktrees(id,worktree_path,main_repo_path,branch_name,staged_commit_hash,unstaged_commit_hash,original_commit_hash) VALUES (1,'/linked','/repo','main','s','u','o')")
    connection.execute("INSERT INTO archived_git_worktrees(id,worktree_path,main_repo_path) VALUES (2,'/orphan','/repo')")
    connection.execute("INSERT INTO thread_archived_worktrees VALUES ('native',1)")
    connection.executescript(migrations[7])
    native_id = connection.execute("SELECT thread_id FROM sidebar_threads WHERE session_id='native'").fetchone()[0]
    assert len(native_id) == 16
    assert connection.execute('SELECT thread_id,archived_worktree_id FROM thread_archived_worktrees').fetchall() == [(native_id, 1)]
    draft_id = b'\x11' * 16
    connection.execute("INSERT INTO sidebar_threads(thread_id,session_id,title,updated_at) VALUES (?,NULL,'draft','2024-01-02T00:00:00+00:00')", (draft_id,))
    connection.execute("INSERT INTO archived_git_worktrees(id,worktree_path,main_repo_path) VALUES (3,'/draft','/repo')")
    connection.execute('INSERT INTO thread_archived_worktrees VALUES (?,3)', (draft_id,))
    connection.executescript(migrations[8])
    assert connection.execute('SELECT thread_id FROM sidebar_threads').fetchall() == [(native_id,)]
    assert connection.execute('SELECT id FROM archived_git_worktrees').fetchall() == [(1,)]
    for migration in migrations[9:11]:
        connection.executescript(migration)
    try:
        connection.execute(queries['list_query'])
    except sqlite3.OperationalError as error:
        assert 'delta_clones' in str(error)
    else:
        raise AssertionError('new query must fail before delta_clones migration')
    old_rows = connection.execute(queries['list_without_delta_query']).fetchall()
    assert len(old_rows[0]) == 15 and old_rows[0][14] is None
    connection.executescript(migrations[11])
    bindings = (native_id, 'promoted', None, 'updated', '2024-01-03T00:00:00+00:00', None,
                None, '/a\n/b', '1,0', 0, '/a\n/b', '1,0', None, 'chosen', None)
    connection.execute(queries['save_query'], bindings)
    # The historical draft cleanup is not repeated: newly saved drafts survive.
    connection.execute(queries['save_query'], (draft_id, None, None, '', '2024-01-04T00:00:00+00:00',
                       None, None, None, None, 0, None, None, None, None, None))
    listed = connection.execute(queries['list_query']).fetchall()
    assert [row[0] for row in listed] == [draft_id, native_id]
    assert listed[1][1] == 'promoted' and listed[1][13] == 'chosen'
    archive_id = connection.execute(queries['create_archived_query'], ('/linked','/repo','new','s2','u2','o2')).fetchone()[0]
    connection.execute(queries['link_archived_query'], (native_id, archive_id))
    linked = connection.execute(queries['get_archived_query'], (native_id,)).fetchall()
    assert len(linked) == 2
    branches = connection.execute(queries['all_archived_branches_query']).fetchall()
    assert [row[2] for row in branches] == ['main', 'new']
    assert connection.execute(queries['is_archived_referenced_query'], (archive_id,)).fetchone()[0] == 1
    connection.execute(queries['delete_archived_links_query'], (archive_id,))
    connection.execute(queries['delete_archived_query'], (archive_id,))
    assert connection.execute(queries['is_archived_referenced_query'], (archive_id,)).fetchone()[0] == 0
    connection.execute(queries['unlink_archived_query'], (native_id,))
    connection.execute(queries['delete_query'], (draft_id,))
    assert connection.execute(queries['list_ids_query']).fetchall() == [(native_id,)]
    connection.close()
    print('threadmetadatastore SQL: all 12 migrations, historical ID/link transfer, draft/orphan cleanup, fallback, upsert and archived-worktree queries passed on SQLite')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    source = raw.decode()
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 81
    assert sum(item['test_only'] for item in inv['functions']) == 3
    assert len(inv['comments']) == 144
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1865}]
    write('thread_metadata_store_source_inventory.json', inv)
    write('thread_metadata_store_upstream.json', {
        'rank': 54, 'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256,
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 78, 'excluded_test_helpers': 3,
        'production_comments': 144,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/agent_ui/Cargo.toml',
        'license_evidence_blob_sha': 'e6be8b373d8a3726dc69dcedf5e25be545cc9911',
        'ownership_reference': 'https://github.com/vlang/v/blob/master/doc/ownership.md',
        'supplemental_sources': [
            {'path': 'crates/util/src/path_list.rs', 'blob_sha': '47ade219c6bd4a2217f7ac00ecccfd92fe64c199'},
            {'path': 'crates/project/src/worktree_store.rs', 'blob_sha': '2d2e96572ad5d79cd823c6f071c790b011686bdd', 'sections': 'WorktreePaths and DeltaClone'},
            {'path': 'crates/remote/src/remote_identity.rs', 'blob_sha': 'b99bd8b154f13a207a67fdd76eac57c9e8699d40'},
            {'path': 'crates/project/src/git_store.rs', 'blob_sha': 'bdf44c37c91961064e53afe5c57060d634332d12', 'sections': 'repo_identity_path, linked_worktree_short_name, delta_checkout_short_name, is_numbered_mount_name'},
        ],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Every comment from the pinned rank-54 production span.',
             '// Source documentary discrepancies are preserved; executable V follows Rust logic.',
             'module threadmetadatastore', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"thread_metadata_store.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_file': 'threadmetadatastore/source_comments.v'})
    (ROOT / 'modules/agent/threadmetadatastore/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('thread_metadata_store_comment_preservation.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'comments': comments,
    })
    found = declarations('threadmetadatastore')
    functions = []
    extra = {
        'migrate_thread_metadata': ['advance_migration', 'plan_legacy_migration', 'next_migration_save', 'finish_migration_writes'],
        'migrate_thread_remote_connections': ['advance_migration', 'plan_remote_connection_migration', 'finish_marker_if_ready'],
        'migrate_thread_ids': ['advance_migration', 'next_migration_save', 'finish_migration_writes'],
        'new_store': ['observe_conversation', 'release_conversation', 'worker_requests', 'complete_worker_operation'],
        'reload': ['reload_requests', 'complete_reload'],
        'db_save': ['metadata_save_statement', 'resolve_db_task'],
        'update_restored_worktree_paths': ['restore_paths'],
        'complete_worktree_restore': ['restore_paths'],
        'list_thread_metadata_from_connection': ['resolve_db_task'],
        'db_get_all_archived_branch_names': ['db_task_branches'],
        'db_create_archived_worktree': ['db_task_integer'],
        'db_is_archived_worktree_referenced': ['db_task_boolean'],
    }
    for item in inv['functions']:
        entry = {key: item[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[],
                         note='cfg(test/test-support) helper outside the production build')
            functions.append(entry)
            continue
        name, owner = item['rust_name'], item['rust_owner']
        if owner == 'impl ThreadId': symbol = 'thread_id_' + name
        elif owner == 'impl Bind for ThreadId': symbol = 'thread_id_bind'
        elif owner == 'impl Column for ThreadId': symbol = 'thread_id_column'
        elif owner == 'impl Column for ThreadMetadata': symbol = 'metadata_column'
        elif owner == 'impl Column for ArchivedGitWorktree': symbol = 'archived_worktree_column'
        elif owner == 'impl ThreadMetadataDb': symbol = 'db_' + name
        elif owner == 'impl DbOperation': symbol = 'db_operation_id'
        elif name == 'from': symbol = 'agent_session_info_from'
        elif name == 'new': symbol = 'new_store'
        else: symbol = name
        symbols = [symbol, *extra.get(symbol, [])]
        assert all(value in found for value in symbols), (item, symbols)
        entry.update(status='translated', v_symbols=symbols,
                     v_files=sorted(set(found[value] for value in symbols)))
        functions.append(entry)
    macros, excluded = [], []
    prefix = '\n'.join(source.splitlines()[:1865])
    for match in re.finditer(r'\b((?:\w+::)*\w+)!\s*[({\[]', prefix):
        line = prefix.count('\n', 0, match.start()) + 1
        name = match.group(1)
        if line == 592:
            excluded.append({'source_line': line, 'name': name, 'status': 'excluded_test'})
            continue
        symbols = {'sql': ['schema_migrations'], 'stringify': ['schema_migrations'],
                   'db::static_connection': ['db_list', 'new_store'],
                   'log::info': ['advance_migration', 'finish_migration_writes'],
                   'matches': ['plan_remote_connection_migration'],
                   'format': ['worktree_info_from_thread_paths'],
                   'debug_assert': ['update_working_directories'],
                   'vec': ['worker_requests']}[name]
        macros.append({'source_line': line, 'name': name, 'status': 'translated', 'v_symbols': symbols})
    assert len(macros) == 20 and len(excluded) == 1
    write('thread_metadata_store_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'threadmetadatastore',
        'production_function_bodies': 78, 'functions': functions, 'macros': macros,
        'excluded_macros': excluded,
        'ownership_adaptations': {
            'UUID/DateTime': 'Copy fixed-size UUID and scalar UTC timestamp values.',
            'Arc<str>/SharedString': 'SharedText retains sync.arc.Arc allocation identity; OptionalText is private zero-or-one owning storage.',
            'Entity/WeakEntity/Subscription/Sender': 'NativeHandle and WeakHandle retain Arc/Weak native resources; final Drop invokes the supplied release hook exactly once.',
            'Task/Shared<Task>': 'SharedTask has atomic completion and retained native lifetime. Reload continuations keep WeakTask so replacement cancels when the final observer disappears.',
            'async move/closures': 'MigrationTask owns captured handles and immutable work snapshots; explicit request/reply continuations preserve pending states, errors, sequential writes, eager reload scheduling and dependency ordering.',
            'channel drain': 'Owned DbOperation queue drains before dedup; last operation per thread wins. New operations wait for the next batch while the current batch runs.',
            'borrowed collection outputs': 'Direct borrowed receiver APIs return independent owning snapshots. Maps use membership checks plus indexed clones; no owning map guard projection.',
            'module methods': 'Ordinary functions with explicit receivers preserve compiler return/local cleanup metadata. Only IClone and Drop trait implementations are methods.',
        },
        'native_adapter_boundaries': ['ThreadSafeConnection statement prepare/bind/execute and async completion', 'GPUI entity/global/task/subscription/effect delivery', 'native thread-store initial reload and entry snapshots', 'KVP marker reads/writes and filesystem-backed recent workspace lookup', 'remote::RemoteConnectionOptions serde codec', 'non-POSIX PathAdapters including Windows SanitizedPath/dunce'],
    })
    print('threadmetadatastore: 78 production functions, 3 excluded helpers, 144 comments, 20 production macros, 12 SQL migrations recorded.')


if __name__ == '__main__':
    if sys.argv[1:] == ['--test-sql']:
        test_sql()
        raise SystemExit(0)
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_thread_metadata_store_translation.py PATH_TO_EXACT_thread_metadata_store.rs')
    record(Path(sys.argv[1]))
