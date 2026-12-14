#!/usr/bin/env python3
"""Compare preview SQL with pinned Rust and exercise it against SQLite."""
from pathlib import Path
import hashlib
import re
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/markdown_preview/src/markdown_preview_view.rs'
SHA256 = '5ff7028c4b2675213827aca7f4218e79776173c551921f0a25afe88918449c6d'


def normalize(sql):
    return re.sub(r'\s+', ' ', sql).strip()


def audit_sql(source_root):
    raw = (source_root / SOURCE).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'expected the pinned Markdown preview source'
    source = raw.decode()
    v_source = (ROOT / 'modules/ui/markdownpreview/persistence.v').read_text()
    constants = dict(re.findall(r"pub const (\w+) = '([^']*)'", v_source, re.S))
    patterns = {
        'migration_sql': r'CREATE TABLE markdown_previews\s*\(.*?\) STRICT;',
        'save_preview_sql': r'INSERT OR REPLACE INTO markdown_previews\(.*?\)\s*VALUES\s*\([^)]*\)',
        'get_preview_sql': r'SELECT abs_path,\s*mode\s+FROM markdown_previews\s+WHERE item_id\s*=\s*\?\s+AND workspace_id\s*=\s*\?',
    }
    for name, pattern in patterns.items():
        matches = re.findall(pattern, source[:source.index('#[cfg(test)]')], re.S)
        assert len(matches) == 1, (name, len(matches))
        assert name in constants, f'missing concrete V SQL constant {name}'
        assert normalize(constants[name]) == normalize(matches[0]), f'{name} differs from pinned Rust SQL'
    assert constants['database_domain'] == 'MarkdownPreviewDb'
    assert "pub const database_dependencies = ['WorkspaceDb']" in v_source

    with sqlite3.connect(':memory:') as database:
        database.execute('PRAGMA foreign_keys = ON')
        database.execute('CREATE TABLE workspaces (workspace_id INTEGER PRIMARY KEY) STRICT')
        database.executemany('INSERT INTO workspaces VALUES (?)', [(1,), (2,)])
        database.execute(constants['migration_sql'])
        first_path = '/docs/café.md'.encode()
        database.execute(constants['save_preview_sql'], (7, 1, first_path, 0))
        assert database.execute(constants['get_preview_sql'], (7, 1)).fetchone() == (first_path, 0)
        replacement = b'/docs/revised.md'
        database.execute(constants['save_preview_sql'], (7, 1, replacement, 1))
        assert database.execute(constants['get_preview_sql'], (7, 1)).fetchone() == (replacement, 1)
        assert database.execute('SELECT count(*) FROM markdown_previews').fetchone() == (1,)
        database.execute(constants['save_preview_sql'], (7, 2, first_path, 0))
        assert database.execute(constants['get_preview_sql'], (7, 2)).fetchone() == (first_path, 0)
        assert database.execute(constants['get_preview_sql'], (99, 1)).fetchone() is None
        database.execute('INSERT INTO markdown_previews(workspace_id, item_id, abs_path) VALUES (?, ?, ?)',
                         (1, 8, b'/docs/default.md'))
        assert database.execute(constants['get_preview_sql'], (8, 1)).fetchone()[1] == 0
        database.execute('DELETE FROM workspaces WHERE workspace_id = 1')
        assert database.execute(constants['get_preview_sql'], (7, 1)).fetchone() is None
        assert database.execute(constants['get_preview_sql'], (8, 1)).fetchone() is None
        assert database.execute(constants['get_preview_sql'], (7, 2)).fetchone() == (first_path, 0)
        try:
            database.execute(constants['save_preview_sql'], (9, 2, 'a text value is not a path BLOB', 0))
        except sqlite3.IntegrityError:
            pass
        else:
            raise AssertionError('STRICT schema accepted TEXT in the abs_path BLOB column')
    print('markdownpreview SQL: exact migration and two queries; BLOB paths, replacement, workspace isolation, defaults and cascade passed')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: audit_markdown_preview_sql.py /path/to/pinned/zed')
    audit_sql(Path(sys.argv[1]).resolve())
