#!/usr/bin/env python3
"""Exact-file/line ownership rejections and native Arc/Weak lifetime control."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/editprediction_ownership'
OUT.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
PIN = 'bcc7f9b287e07a8f2dbaaeed4b01c659445840a4'
BINARY = '9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736'
CASES = {
    'native_owner_move': ('''module main
import editprediction as ep
fn release(_ ep.NativeKind, _ u64) {}
fn consume(value ep.NativeHandle) { drop_owned(value) }
fn main() {
 owner := ep.native_handle(1, .project, release)
 consume(owner)
 println(ep.native_owner_count(&owner)) // EXPECT
}
''', 'moved value'),
    'event_move': ('''module main
import editprediction as ep
fn main() {
 event := ep.Event{diff: 'owned'.to_owned()}
 shared := ep.share_event(event)
 println(event.diff) // EXPECT
 drop_owned(shared)
}
''', 'moved value'),
    'task_capture_move': ('''module main
import editprediction as ep
fn release(_ ep.NativeKind, _ u64) {}
fn main() {
 ticket := ep.TaskTicket{id: 1, owners: ep.NativeOwners{values:[ep.native_handle(1,.task,release)]}}
 task := ep.share_task(ticket)
 println(ticket.owners.values.len) // EXPECT
 drop_owned(task)
}
''', 'moved value'),
    'borrow_live_during_move': ('''module main
import editprediction as ep
fn release(_ ep.NativeKind, _ u64) {}
fn consume(value ep.NativeHandle) { drop_owned(value) }
fn main() {
 owner := ep.native_handle(1, .buffer, release)
 borrowed := &owner
 consume(owner) // EXPECT
 println(ep.native_owner_count(borrowed))
}
''', 'because it is borrowed'),
    'borrow_live_during_assignment': ('''module main
import editprediction as ep
fn release(_ ep.NativeKind, _ u64) {}
fn main() {
 mut owner := ep.native_handle(1, .buffer, release)
 borrowed := &owner
 owner = ep.native_handle(2, .buffer, release) // EXPECT
 println(ep.native_owner_count(borrowed))
}
''', 'because it is borrowed'),
}
positive = OUT / 'borrow_clone_release_positive.v'
positive.write_text('''module main
import editprediction as ep
__global released = 0
fn release(_ ep.NativeKind, _ u64) { released++ }
fn consume(value ep.NativeHandle) { assert ep.native_owner_count(&value) >= 1; drop_owned(value) }
fn main() {
 owner := ep.native_handle(1, .project, release)
 weak := ep.downgrade_native(&owner)
 {
 borrowed := &owner
 retained := ep.clone_native(borrowed)
 assert ep.native_owner_count(borrowed) == 2
 consume(retained)
 assert ep.native_owner_count(borrowed) == 1 && released == 0
 assert ep.native_alive(&weak)
 assert ep.native_owner_count(borrowed) == 1
 }
 ticket := ep.TaskTicket{id:1,owners:ep.NativeOwners{values:[ep.clone_native(&owner)]}}
 task := ep.share_task(ticket)
 clone := ep.clone_task(&task)
 assert ep.native_owner_count(&owner) == 2
 drop_owned(task)
 assert ep.native_owner_count(&owner) == 2
 drop_owned(clone)
 assert ep.native_owner_count(&owner) == 1
 drop_owned(owner)
 assert released == 1 && !ep.native_alive(&weak)
}
''')
command = [COMPILER, *FLAGS, '-path', f'{ROOT}|@vlib|@vmodules', '-o', str(OUT / positive.stem), str(positive)]
run = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
(OUT / 'positive_compile.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
run = subprocess.run([str(OUT / positive.stem)], cwd=ROOT, text=True, capture_output=True)
(OUT / 'positive_runtime.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0 and not re.search(r'double .*free|AddressSanitizer', run.stdout + run.stderr), run.stdout + run.stderr
results = []
for name, (source, expected) in CASES.items():
    line = next(i for i, text in enumerate(source.splitlines(), 1) if '// EXPECT' in text)
    path = OUT / f'{name}.v'
    path.write_text(source)
    command = [COMPILER, *FLAGS, '-check', '-path', f'{ROOT}|@vlib|@vmodules', str(path)]
    run = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    output = run.stdout + run.stderr
    (OUT / f'{name}.log').write_text(output)
    diagnostics = [{'file': Path(file).name, 'line': int(at), 'column': int(column), 'message': message}
                   for file, at, column, message in re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$', output, re.M)]
    assert run.returncode != 0 and diagnostics, (name, output)
    assert all(item['file'] == path.name for item in diagnostics), (name, output)
    assert any(item['line'] == line and expected in item['message'] for item in diagnostics), (name, output)
    results.append({'case': name, 'fixture': path.name, 'expected_line': line, 'expected_diagnostic': expected,
                    'exit_code': run.returncode, 'passed': True, 'diagnostics': diagnostics})
    print(f'editprediction ownership: {name} rejected at {path.name}:{line}')
compiler_path = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler_path.read_bytes()).hexdigest()
assert binary_hash == BINARY
(ROOT / 'docs/edit_prediction_ownership_validation.json').write_text(json.dumps({
    'module': 'editprediction', 'mode': '-ownership', 'flags': FLAGS,
    'compiler_commit': PIN, 'compiler_sha256': binary_hash,
    'positive': {'fixture': positive.name, 'compiled': True, 'executed': True,
                'assertions': ['direct whole-owner borrowed read', 'Arc clone independently retains native owner',
                               'consumed clone releases one owner', 'Weak upgrade temporary releases',
                               'shared task retains one captured native lease across task clones',
                               'last task clone releases its native capture exactly once',
                               'final native owner release and Weak expiry']},
    'negative_compile_checks': results,
    'additional_positive': 'scripts/test_editprediction.sh; project weak retention, shared file-context snapshots and task result cleanup',
}, indent=2) + '\n')
print('editprediction ownership: positive borrow/clone/native lifetime control passed')
