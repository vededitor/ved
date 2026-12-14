"""Execute the actual translated SQL literals against SQLite, without a native UI."""
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import sys

if not __debug__:
    raise RuntimeError('Assertions must be enabled')
module = Path(__file__).resolve().parent
source = (module / 'database.v').read_text()
block = source.split('pub fn migrations()', 1)[1].split('pub enum ValueKind', 1)[0]
migrations = re.findall(r"\n\s*'([^']*)',", block)
assert len(migrations) == 4
queries = dict(re.findall(r"pub const (\w+_sql) = '([^']*)'", source))
assert len(queries) == 5
connection = sqlite3.connect(':memory:')
connection.execute('PRAGMA foreign_keys=ON')
connection.executescript('CREATE TABLE workspaces(workspace_id INTEGER PRIMARY KEY) STRICT; INSERT INTO workspaces VALUES (1),(2),(3);')
connection.executescript(migrations[0])
connection.execute('INSERT INTO terminals VALUES (1,9,?)', (b'/old',))
try:
    connection.execute('INSERT INTO terminals VALUES (2,9,?)', (b'/other',))
except sqlite3.IntegrityError:
    pass
else:
    raise AssertionError('initial migration must reject globally duplicate item id')
connection.executescript(migrations[1])
assert connection.execute('SELECT working_directory FROM terminals WHERE workspace_id=1').fetchone() == (b'/old',)
connection.execute('INSERT INTO terminals VALUES (2,9,?)', (b'/other',))
connection.executescript(migrations[2])
assert connection.execute('SELECT working_directory_path FROM terminals WHERE workspace_id=1').fetchone() == ('/old',)
connection.executescript(migrations[3])
connection.execute(queries['save_directory_sql'], (9, 1, b'/\xff', '/\ufffd'))
assert connection.execute(queries['get_directory_sql'], (9, 1)).fetchone() == (b'/\xff',)
connection.execute(queries['save_title_sql'], (9, 1, 'new title'))
assert connection.execute(queries['get_title_sql'], (9, 1)).fetchone() == ('new title',)
assert connection.execute(queries['get_directory_sql'], (9, 1)).fetchone() == (b'/\xff',)
connection.execute(queries['save_title_sql'], (9, 1, None))
assert connection.execute(queries['get_title_sql'], (9, 1)).fetchone() == (None,)
connection.execute(queries['update_workspace_sql'], (3, 1, 9))
assert connection.execute(queries['get_directory_sql'], (9, 1)).fetchone() is None
assert connection.execute(queries['get_directory_sql'], (9, 3)).fetchone() == (b'/\xff',)
connection.execute('DELETE FROM workspaces WHERE workspace_id=2')
assert connection.execute(queries['get_directory_sql'], (9, 2)).fetchone() is None
report = dict(status='passed', sqlite_version=sqlite3.sqlite_version,
    production_sha256=hashlib.sha256((module/'database.v').read_bytes()).hexdigest(),
    test_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
    migrations=4, queries=5,
    cases=['legacy unique constraint', 'copy migration preserves data', 'duplicate item ids across workspaces',
           'backfill path text', 'lossless blob and lossy text', 'upsert title preserves directory',
           'nullable title', 'workspace move', 'foreign key cascade'])
encoded = json.dumps(report, indent=2)+'\n'
if len(sys.argv) > 1:
    Path(sys.argv[1]).write_text(encoded)
print(encoded, end='')
