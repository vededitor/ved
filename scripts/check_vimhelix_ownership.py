#!/usr/bin/env python3
"""Verify real Helix consuming APIs and direct native lease borrows."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/vimhelix_ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
PATH_FLAGS = ['-path', f'{ROOT}|@vlib|@vmodules']
CASES = {
    'motion_consumed_by_helix_normal': ('''module main
import vimhelix
import vimmotion
fn main() {
 mut vim := vimhelix.new_vim(vimhelix.new_editor('one two'.to_owned(), [vimhelix.Selection{}], vimmotion.SnapshotOptions{}), vimhelix.Host{}, vimhelix.SearchAdapter{})
 movement := vimmotion.Motion{kind: .next_word_start}
 vimhelix.helix_normal_motion(mut vim, movement, none)
 println(movement.kind)
}
''', 'use of moved value', 8),
    'motion_consumed_by_helix_select': ('''module main
import vimhelix
import vimmotion
fn main() {
 mut vim := vimhelix.new_vim(vimhelix.new_editor('one two'.to_owned(), [vimhelix.Selection{}], vimmotion.SnapshotOptions{}), vimhelix.Host{}, vimhelix.SearchAdapter{})
 movement := vimmotion.Motion{kind: .next_word_start}
 vimhelix.helix_select_motion(mut vim, movement, none)
 println(movement.kind)
}
''', 'use of moved value', 8),
    'editor_moved_into_vim': ('''module main
import vimhelix
import vimmotion
fn main() {
 editor := vimhelix.new_editor('one two'.to_owned(), [vimhelix.Selection{}], vimmotion.SnapshotOptions{})
 vim := vimhelix.new_vim(editor, vimhelix.Host{}, vimhelix.SearchAdapter{})
 println(editor.snapshot.text)
 println(vim.mode)
}
''', 'use of moved value', 7),
    'move_borrowed_native_lease': ('''module main
import vimhelix
fn release(_ u64) {}
fn consume(lease vimhelix.SearchLease) { _ = lease.id }
fn main() {
 owner := vimhelix.new_search_lease(1, release)
 borrowed := &owner
 consume(owner)
 println(vimhelix.search_lease_strong_count(borrowed))
}
''', 'borrowed', 8),
    'native_lease_use_after_move': ('''module main
import vimhelix
fn release(_ u64) {}
fn consume(lease vimhelix.SearchLease) { _ = lease.id }
fn main() {
 owner := vimhelix.new_search_lease(1, release)
 consume(owner)
 println(owner.id)
}
''', 'use of moved value', 8),
}

positive = '''module main
import vimhelix
import vimmotion
__global (released int)
fn release(_ u64) { released++ }
fn consume(lease vimhelix.SearchLease) { assert lease.id == 7 }
fn exercise() {
 owner := vimhelix.new_search_lease(7, release)
 borrowed := &owner
 retained := owner.clone()
 assert vimhelix.search_lease_strong_count(borrowed) == 2
 consume(retained)
 assert vimhelix.search_lease_strong_count(borrowed) == 1
 mut vim := vimhelix.new_vim(vimhelix.new_editor('one two'.to_owned(), [vimhelix.Selection{}], vimmotion.SnapshotOptions{clip_at_line_ends: false}), vimhelix.Host{}, vimhelix.SearchAdapter{})
 movement := vimmotion.Motion{kind: .next_word_start}
 vimhelix.helix_normal_motion(mut vim, movement.clone(), none)
 assert movement.kind == .next_word_start
 assert vim.editor.selections[0].end.column == 4
}
fn main() { exercise(); assert released == 1 }
'''

results = []
for name, (source, expected, line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, '-check', *PATH_FLAGS, str(path)], cwd=ROOT, text=True, capture_output=True)
    output = result.stdout + result.stderr
    (BUILD / (name + '.log')).write_text(output)
    diagnostics = re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$', output, re.M)
    matching = [d for d in diagnostics if Path(d[0]).name == path.name and int(d[1]) == line and expected in d[3]]
    passed = result.returncode != 0 and len(matching) > 0 and len(matching) == len(diagnostics)
    results.append({'case': name, 'exit_code': result.returncode, 'expected_line': line,
                    'expected_diagnostic': expected, 'passed': passed,
                    'diagnostics': [{'file': Path(a).name, 'line': int(b), 'column': int(c), 'message': d} for a,b,c,d in diagnostics]})
    print(name + ': ' + ('passed' if passed else 'FAILED\n' + output), flush=True)

path = BUILD / 'borrow_clone_positive.v'
path.write_text(positive)
binary = BUILD / path.stem
compiled = subprocess.run([COMPILER, *FLAGS, *PATH_FLAGS, '-o', str(binary), str(path)], cwd=ROOT, text=True, capture_output=True)
(BUILD / 'borrow_clone_positive_compile.log').write_text(compiled.stdout + compiled.stderr)
executed = subprocess.run([str(binary)], cwd=ROOT, text=True, capture_output=True) if compiled.returncode == 0 else None
runtime_output = '' if executed is None else executed.stdout + executed.stderr
(BUILD / 'borrow_clone_positive_run.log').write_text(runtime_output)
passed = compiled.returncode == 0 and executed is not None and executed.returncode == 0 and 'double string.free() detected' not in runtime_output
results.append({'case': 'borrow_clone_positive', 'compiled': compiled.returncode == 0,
                'executed': executed is not None and executed.returncode == 0, 'passed': passed,
                'assertions': ['direct shared-owner borrow', 'independent motion clone', 'Arc counts 2 to 1', 'exactly one native final release']})
print('borrow_clone_positive: ' + ('passed' if passed else 'FAILED\n' + compiled.stdout + compiled.stderr + runtime_output), flush=True)
compiler = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler.read_bytes()).hexdigest()
toolchain = json.loads((ROOT / 'docs/ranks_50_52_54_toolchain.json').read_text())
assert binary_hash == toolchain['ownership_compiler_binary_sha256']
record = {'compiler_commit': toolchain['commit'], 'compiler_sha256': binary_hash, 'flags': FLAGS,
          'negative_checks': len(CASES), 'positive_checks': 1, 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(r['passed'] for r in results): raise SystemExit(1)
(ROOT / 'docs/vim_helix_ownership_validation.json').write_text(json.dumps(record, indent=2) + '\n')
