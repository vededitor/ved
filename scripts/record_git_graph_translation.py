#!/usr/bin/env python3
"""Record the pinned rank-24 production translation; no tests are executed."""
from repository_layout import repo_path
from pathlib import Path
import ast
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/git_ui/src/git_graph.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '85115cccded365d0cbf28773e2721bfefe055a8a544a335f0fa47c67a755f2f3'
FUNCTION = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def symbol(match):
    receiver = match[1].split()[-1].lstrip('&') if match[1] else match[2]
    return (receiver + '.' if receiver else '') + match[3]


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected pinned rank-24 source'
    source = raw.decode()
    inv = inventory(path, include_production_suffix=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 5439
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 5439}]
    assert len(inv['functions']) == 158 and len(inv['comments']) == 109
    assert sum(f['test_only'] for f in inv['functions']) == 7
    write('git_graph_source_inventory.json', inv)

    ledger = []
    comment_source = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module gitgraph', '',
                      '// Complete indexed comment ledger for the pinned production prefix.',
                      '// Test-only helper documentation is retained without translating tests.', '']
    for comment in inv['comments']:
        marker = 'git_graph.rs:' + str(comment['line'])
        comment_source.extend(['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], ''])
        ledger.append({'source_line': comment['line'], 'text': comment['text'],
                       'marker': marker, 'v_files': ['gitgraph/source_comments.v']})
    (ROOT / 'modules/git/gitgraph/source_comments.v').write_text('\n'.join(comment_source))
    write('git_graph_comment_preservation.json', {'source': SOURCE, 'comments': ledger})

    by_line = {}
    for path in (ROOT / 'modules/git/gitgraph').glob('*.v'):
        if path.name == 'source_comments.v':
            continue
        text = path.read_text()
        markers = list(re.finditer(r'^// Rust: git_graph.rs:(\d+)[^\n]*', text, re.M))
        for i, marker in enumerate(markers):
            body = text[marker.end():markers[i + 1].start() if i + 1 < len(markers) else len(text)]
            names = [symbol(m) for m in FUNCTION.finditer(body)]
            if names:
                by_line.setdefault(int(marker[1]), []).extend(names)
    by_line[5249] = ['save_git_graph', 'save_git_graph_sql']
    by_line[5272] = ['get_git_graph', 'get_git_graph_sql']
    found = declarations('gitgraph')
    mapping = []
    for item in inv['functions']:
        entry = {k: item[k] for k in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            names = by_line.get(item['source_line'], [])
            assert names, ('Missing production body mapping', item)
            assert all(n in found for n in names), ('Missing V symbol', names)
            entry.update(status='translated', v_symbols=names, v_files=sorted({found[n] for n in names}))
        mapping.append(entry)

    def macro(name, needle, names, end_needle=None):
        at = source.index(needle)
        line = source[:at].count('\n') + 1
        end = line if end_needle is None else source[:source.index(end_needle, at) + len(end_needle)].count('\n') + 1
        return {'rust_name': name, 'source_line': line, 'end_line': end,
                'v_symbols': names, 'v_files': sorted({found[n] for n in names})}

    macros = [
        macro('actions!', 'actions!(\n    git_graph,', ['builtin_action_definitions', 'GitGraph.dispatch_ui'], '\n);'),
        macro('derive(Action)', '#[action(namespace = git_graph)]', ['builtin_action_definitions', 'dispatch_workspace_action'], '\n}'),
        macro('derive(RegisterSetting)', '#[derive(Clone, Debug, RegisterSetting)]', ['git_graph_settings_from_settings'], '\n}'),
        macro('Domain::NAME/MIGRATIONS/sql!', 'impl Domain for GitGraphsDb', ['git_graph_database_name', 'git_graph_database_migrations'], '\n    }'),
        macro('db::static_connection!', 'db::static_connection!', ['register_git_graph_database'], ';'),
        macro('query! save_git_graph', 'query! {\n            pub async fn save_git_graph', ['save_git_graph', 'save_git_graph_sql'], '\n        }'),
        macro('query! get_git_graph', 'query! {\n            pub fn get_git_graph', ['get_git_graph', 'get_git_graph_sql'], '\n        }'),
    ]

    # Compare complete SQL token sequences against all source macro bodies.
    sql_expected = re.findall(r'\bsql!\(\s*(.*?)\n\s*\),', source, re.S)
    sql_expected += [re.search(r'\n\s*(INSERT OR REPLACE INTO git_graphs.*?)\n\s*}\n', source, re.S)[1],
                     re.search(r'\n\s*(SELECT\n\s*repo_working_path,.*?)\n\s*}\n', source, re.S)[1]]
    v_sql = []
    for text in re.findall(r"'((?:[^'\\]|\\.)*)'", (ROOT / 'modules/git/gitgraph/persistence.v').read_text()):
        if text.startswith(('CREATE TABLE ', 'ALTER TABLE ', 'INSERT OR REPLACE ', 'SELECT\\n')):
            v_sql.append(ast.literal_eval("'" + text + "'"))
    normalize = lambda text: re.sub(r'\s+', ' ', text).strip()
    assert [normalize(x) for x in sql_expected] == [normalize(x) for x in v_sql], 'SQL macro text changed'

    constructor_fields = {
        'focus_handle': 'focus_id', 'search_state': 'search_state', 'graph_data': 'graph_data',
        'git_store': 'git_store', 'workspace': 'workspace', 'context_menu': 'context_menu',
        'table_interaction_state': 'table_interaction_state', 'column_widths': 'column_widths / column_widths_id',
        'column_visibility': 'column_visibility', 'selected_entry_idx': 'selected_entry_idx',
        'selected_commit_sha': 'selected_commit_sha', 'hovered_entry_idx': 'hovered_entry_idx',
        'graph_canvas_bounds': 'graph_canvas_bounds', 'ref_labels_bounds': 'ref_labels_bounds',
        'log_source': 'log_source', 'log_order': 'log_order', 'selected_commit_diff': 'selected_commit_diff',
        'selected_commit_diff_stats': 'selected_commit_diff_stats', '_commit_diff_task': 'commit_diff_task',
        'selected_commit_message': 'selected_commit_message', '_selected_commit_message_task': 'selected_commit_message_task',
        'commit_details_split_state': 'commit_details_split_state', 'repo_id': 'repo_id',
        'changed_files_scroll_handle': 'changed_files_scroll_handle', 'changed_files_view_mode': 'changed_files_view_mode',
        'commit_details_metadata_collapsed': 'commit_details_metadata_collapsed',
        'commit_details_message_collapsed': 'commit_details_message_collapsed',
        'changed_files_expanded_dirs': 'changed_files_expanded_dirs', 'pending_select_sha': 'pending_select_sha',
        'nav_history': 'nav_history',
    }
    rust_fields = re.findall(r'^    (\w+):', re.search(r'pub struct GitGraph \{(.*?)\n}', source, re.S)[1], re.M)
    assert set(constructor_fields) == set(rust_fields)
    write('git_graph_translation_map.json', {'source': SOURCE, 'commit': COMMIT, 'module': 'gitgraph',
        'functions': mapping, 'macros': macros,
        'constructor_fields': [{'rust_field': f, 'v_field': constructor_fields[f], 'v_files': ['gitgraph/types.v', 'gitgraph/state.v']} for f in rust_fields],
        'ownership_adaptations': {
            'Arc_Rc_data': 'Owned IClone snapshots retain immutable commit, line, menu, list and canvas data.',
            'Entity_lifetime': 'StrongLease tokens emit ordered native retain/release operations; constructor dependencies belong to the constructed object.',
            'WeakEntity': 'Weak captures upgrade separately at each event and asynchronous continuation.',
            'Task_cancellation': 'Replacing or clearing source Task fields cancels their request; canceled reply IDs cannot mutate a new selection.',
            'Channel_stream': 'advance_search drains real supplied OID batches, preserves insertion order and marks empty matches only on channel closure.',
            'Tree_references': 'Stable arena indices and borrowed arrays replace recursive BTreeMap node borrows; flattening retains lexical ordering.',
            'UI_callbacks': 'UiBinding dispatch and named local list, table, canvas, observer, selection and deserialization handlers contain source callback logic.',
            'Native_interfaces': 'GPUI, repository, language line_diff, hosting providers, settings and database results enter typed Host records without simulated success.',
            'Unicode_matching': 'Reuses devcontainer.unicode_lowercase for Rust-compatible expansions and contextual sigma; original UTF-8 boundaries are checked.',
        },
    })
    write('git_graph_upstream.json', {'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'clone_depth': 1, 'rank': 24, 'file': SOURCE, 'bytes': len(raw), 'lines': len(raw.splitlines()), 'sha256': SHA256,
        'production_sections': inv['production_sections'], 'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'], 'production_function_count': 151,
        'source_comment_count': 109, 'excluded_test_helper_count': 7, 'excluded_test_modules': [[5440, 9133]],
        'action_declaration_count': 8, 'sql_migration_count': 4, 'query_macro_count': 2,
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/git_ui/Cargo.toml',
        'v_source_bytes': sum(p.stat().st_size for p in (ROOT / 'modules/git/gitgraph').glob('*.v')),
        'v_files_sha256': {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((ROOT / 'modules/git/gitgraph').glob('*.v'))},
    })
    print('Recorded 151 production bodies, 7 excluded test helpers, 109 comments, 8 actions, four SQL migrations and both query macros.')
    return True

if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
