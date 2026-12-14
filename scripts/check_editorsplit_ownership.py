#!/usr/bin/env python3
"""Require public API moves and borrows to be checked by V -ownership."""
from repository_layout import validation_output
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / 'build' / 'editorsplit_ownership_checks'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = ROOT / 'build' / 'tmp'
TMP.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check']
ENV = dict(os.environ, TMPDIR=str(TMP))
# The fixture invokes the public constructor only for static checking. Its
# default Host explicitly errors if run; no uninitialized Arc/Weak is fabricated.
FACTORY = '''
fn release_fixture(_ editorsplit.NativeKind, _ u64) {}
fn make_editor() editorsplit.SplittableEditor {
 owner := editorsplit.new_native_handle(1, .split_editor, release_fixture)
 project := editorsplit.new_native_handle(2, .project, release_fixture)
 workspace := editorsplit.new_native_handle(3, .workspace, release_fixture)
 buffer := editorsplit.new_native_handle(4, .multibuffer, release_fixture)
 return editorsplit.new_splittable_editor(.unified, buffer, &project, &workspace, &owner, editorsplit.Host{}) or { panic(err) }
}
'''
CASES = {
    'moved_native_handle': ('''module main
import modules.editor.editorsplit
fn release(_ editorsplit.NativeKind, _ u64) {}
fn consume(owner editorsplit.NativeHandle) { _ = owner.id }
fn main() {
 owner := editorsplit.new_native_handle(1, .editor, release)
 consume(owner)
 println(owner.strong_count())
}
''', 'use of moved value', 8),
    'moved_editor_state': ('''module main
import modules.editor.editorsplit
fn consume(editor editorsplit.SplittableEditor) { _ = editor.is_split() }
fn main() {
 editor := editorsplit.SplittableEditor{}
 consume(editor)
 println(editor.is_split())
}
''', 'use of moved value', 7),
    'escaped_editor_borrow': ('''module main
import modules.editor.editorsplit
fn leak() editorsplit.EditorRef {
 editor := editorsplit.SplittableEditor{}
 return editor.rhs_editor()
}
fn main() { _ = leak() }
''', 'local storage', 5),
    'move_editor_while_borrowed': ('''module main
import modules.editor.editorsplit
fn consume(editor editorsplit.SplittableEditor) { _ = editor.is_split() }
fn main() {
 editor := editorsplit.SplittableEditor{}
 rhs := editor.rhs_editor()
 consume(editor)
 println(rhs.strong_count())
}
''', 'borrowed', 7),
    'unsplit_while_left_view_borrows': ('''module main
import modules.editor.editorsplit
fn main() {
 mut editor := make_editor()
 view := editor.lhs_editor()
 editor.unsplit() or { panic(err) }
 println(view.strong_count())
}
''', 'borrowed', 6),
    'move_editor_while_left_view_borrows': ('''module main
import modules.editor.editorsplit
fn consume(editor editorsplit.SplittableEditor) { _ = editor.is_split() }
fn main() {
 editor := make_editor()
 view := editor.lhs_editor()
 consume(editor)
 println(view.strong_count())
}
''', 'borrowed', 7),
    'unsplit_while_right_view_borrows': ('''module main
import modules.editor.editorsplit
fn main() {
 mut editor := make_editor()
 view := editor.rhs_editor()
 editor.unsplit() or { panic(err) }
 println(view.strong_count())
}
''', 'borrowed', 6),
    'moved_search_query': ('''module main
import modules.editor.editorsplit
import sync.arc
fn main() {
 editor := editorsplit.SplittableEditor{}
 query := arc.new(editorsplit.SearchQuery{text: 'needle'})
 pending := editor.find_matches_with_token(query)
 println(query.strong_count())
 _ = pending.token
}
''', 'use of moved value', 8),
}
results = []
for name, (source, expected, expected_line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source.replace('editorsplit.SplittableEditor{}', 'make_editor()') + FACTORY)
    proc = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, env=ENV, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    wanted = any(pathlib.Path(location).name == path.name and int(line) == expected_line and expected in message for location, line, message in diagnostics)
    unrelated = [item for item in diagnostics if not (pathlib.Path(item[0]).name == path.name and int(item[1]) == expected_line and expected in item[2])]
    okay = proc.returncode != 0 and wanted and not unrelated
    results.append({'case': name, 'exit_code': proc.returncode, 'expected_diagnostic': expected, 'expected_line': expected_line, 'diagnostics': [{'file': pathlib.Path(location).name, 'line': int(line), 'message': message} for location, line, message in diagnostics], 'passed': okay})
    print(name + ': ' + ('rejected as required' if okay else 'FAILED\n' + proc.stdout))

positive_source = '''module main
import modules.editor.editorsplit
import sync.arc
fn release(_ editorsplit.NativeKind, _ u64) {}
fn read_editor(editor &editorsplit.SplittableEditor) { _ = editor.rhs_editor().id() }
fn consume_editor(editor editorsplit.SplittableEditor) { _ = editor.is_split() }
fn consume_handle(owner editorsplit.NativeHandle) { _ = owner.id }
fn main() {
 owner := editorsplit.new_native_handle(1, .editor, release)
 consume_handle(owner.clone())
 weak := owner.downgrade()
 println(weak.is_alive())
 editor := editorsplit.SplittableEditor{}
 read_editor(&editor)
 query := arc.new(editorsplit.SearchQuery{text: 'needle'})
 pending := editor.find_matches_with_token(query.clone())
 println(query.strong_count())
 _ = pending.token
 consume_editor(editor)
 consume_handle(owner)
}
'''
positive_path = BUILD / 'valid_scoped_borrows_and_clones.v'
positive_path.write_text(positive_source.replace('editorsplit.SplittableEditor{}', 'make_editor()') + FACTORY)
positive = subprocess.run([COMPILER, *FLAGS, str(positive_path)], cwd=ROOT, env=ENV, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'valid_scoped_borrows_and_clones.log').write_text(positive.stdout)
results.append({'case': 'valid_scoped_borrows_and_clones', 'exit_code': positive.returncode, 'passed': positive.returncode == 0})
print('valid_scoped_borrows_and_clones: ' + ('accepted as required' if positive.returncode == 0 else 'FAILED\n' + positive.stdout))
compiler_path = pathlib.Path(shutil.which(COMPILER) or COMPILER).resolve()
record = {'compiler': compiler_path.name, 'compiler_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest(), 'flags': FLAGS, 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(item['passed'] for item in results):
    raise SystemExit(1)
(validation_output(ROOT, 'editor_split_ownership_validation.json')).write_text(json.dumps(record, indent=2) + '\n')
