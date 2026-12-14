#!/usr/bin/env python3
"""Compare keymap-editor SQL with pinned Rust and exercise its SQLite behavior."""
from pathlib import Path
import hashlib
import re
import sqlite3
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/keymap_editor/src/keymap_editor.rs'
SHA256 = 'f287122a4b6f62049f78a08c9be79ab36cb0abd31f5b8f32c7d895e599feba51'


def normalize(sql):
    return re.sub(r'\s+', ' ', sql).strip()


def audit_sql(source_root):
    raw = (source_root / SOURCE).read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'expected the pinned keymap-editor source'
    source = ''.join(raw.decode().splitlines(keepends=True)[:4054])
    v_source = (ROOT / 'modules/settings/keymapeditor/persistence.v').read_text()
    constants = dict(re.findall(r"pub const (\w+) = '([^']*)'", v_source, re.S))
    patterns = {
        'migration_sql': r'CREATE TABLE keybinding_editors\s*\(.*?\) STRICT;',
        'save_keybinding_editor_sql': r'INSERT OR REPLACE INTO keybinding_editors\(.*?\)\s*VALUES\s*\([^)]*\)',
        'get_keybinding_editor_sql': r'SELECT item_id\s+FROM keybinding_editors\s+WHERE item_id\s*=\s*\?\s+AND workspace_id\s*=\s*\?',
    }
    for name, pattern in patterns.items():
        matches = re.findall(pattern, source, re.S)
        assert len(matches) == 1, (name, len(matches))
        assert name in constants, f'missing concrete V SQL constant {name}'
        assert normalize(constants[name]) == normalize(matches[0]), f'{name} differs from pinned Rust SQL'
    assert constants['database_domain'] == 'KeybindingEditorDb'
    assert "pub const database_dependencies = ['WorkspaceDb']" in v_source

    with sqlite3.connect(':memory:') as database:
        database.execute('PRAGMA foreign_keys = ON')
        database.execute('CREATE TABLE workspaces (workspace_id INTEGER PRIMARY KEY) STRICT')
        database.executemany('INSERT INTO workspaces VALUES (?)', [(1,), (2,)])
        database.execute(constants['migration_sql'])
        save = constants['save_keybinding_editor_sql']
        get = constants['get_keybinding_editor_sql']
        database.execute(save, (7, 1))
        assert database.execute(get, (7, 1)).fetchone() == (7,)
        assert database.execute(get, (7, 2)).fetchone() is None
        database.execute(save, (7, 1))
        assert database.execute('SELECT count(*) FROM keybinding_editors').fetchone() == (1,)
        # Rust declares item_id UNIQUE in addition to the composite primary key.
        # Replacing the same item in another workspace removes its previous row.
        database.execute(save, (7, 2))
        assert database.execute(get, (7, 1)).fetchone() is None
        assert database.execute(get, (7, 2)).fetchone() == (7,)
        database.execute(save, (8, 1))
        assert database.execute(get, (8, 2)).fetchone() is None
        assert database.execute(get, (99, 1)).fetchone() is None
        database.execute('DELETE FROM workspaces WHERE workspace_id = 2')
        assert database.execute(get, (7, 2)).fetchone() is None
        assert database.execute(get, (8, 1)).fetchone() == (8,)
        for parameters in [('not-an-item-id', 1), (9, 999)]:
            try:
                database.execute(save, parameters)
            except sqlite3.IntegrityError:
                pass
            else:
                raise AssertionError(f'STRICT/FK schema accepted invalid parameters: {parameters!r}')
    print('keymapeditor SQL: exact migration and queries; item uniqueness, workspace lookup, replacement, strict types and cascade passed')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: audit_keymap_editor_sql.py /path/to/pinned/zed')
    audit_sql(Path(sys.argv[1]).resolve())
