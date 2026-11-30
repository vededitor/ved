#!/usr/bin/env python3
"""Positive resource lifetimes and exact-location consuming/borrow diagnostics."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/threadmetadatastore_ownership'
OUT.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
CASES = {
    'metadata_move': ('''module main
import threadmetadatastore as metadata
fn release(_ metadata.NativeKind, _ u64) {}
fn main() {
 database := metadata.native_handle(1, .database, release)
 row := metadata.ThreadMetadata{title: metadata.some_text('owned'.to_owned())}
 pending := metadata.db_save(&database, row, &metadata.SiblingAdapters{}) or { panic(err) }
 println(metadata.display_title(&row))
 println(metadata.db_task_status(&pending))
}
''', 8, 'moved value'),
    'operation_batch_move': ('''module main
import threadmetadatastore as metadata
fn main() {
 operations := [metadata.upsert_operation(metadata.ThreadMetadata{title: metadata.some_text('owned'.to_owned())})]
 remaining := metadata.dedup_db_operations(operations)
 println(operations.len)
 println(remaining.len)
}
''', 6, 'moved value'),
    'task_move': ('''module main
import threadmetadatastore as metadata
fn release(_ metadata.NativeKind, _ u64) {}
fn consume(task metadata.DbTask) { drop_owned(task) }
fn main() {
 database := metadata.native_handle(1, .database, release)
 pending := metadata.db_list(&database)
 consume(pending)
 println(metadata.db_task_status(&pending))
}
''', 9, 'moved value'),
    'borrow_live_during_move': ('''module main
import threadmetadatastore as metadata
fn consume(owner metadata.SharedText) { drop_owned(owner) }
fn main() {
 owner := metadata.shared_text('owned'.to_owned())
 borrowed := &owner
 consume(owner)
 println(metadata.text_copy(borrowed))
}
''', 7, 'because it is borrowed'),
}

positive = OUT / 'borrow_clone_release_positive.v'
positive.write_text('''module main
import threadmetadatastore as metadata
__global released = 0
fn release(_ metadata.NativeKind, _ u64) { released++ }
fn consume(owner metadata.SharedText) { assert metadata.text_copy(&owner) == 'owned'; drop_owned(owner) }
fn main() {
 owner := metadata.shared_text('owned'.to_owned())
 borrowed := &owner
 retained := owner.clone()
 assert metadata.text_owner_count(borrowed) == 2
 consume(retained)
 assert metadata.text_owner_count(borrowed) == 1
 assert metadata.text_copy(borrowed) == 'owned'
 database := metadata.native_handle(1, .database, release)
 weak := metadata.downgrade(&database)
 pending := metadata.db_list(&database)
 assert metadata.native_owner_count(&database) == 2
 drop_owned(database)
 assert released == 0 && metadata.weak_alive(&weak)
 drop_owned(pending)
 assert released == 1 && !metadata.weak_alive(&weak)
}
''')
command = [COMPILER, *FLAGS, '-path', f'{ROOT}|@vlib|@vmodules', '-o', str(OUT / positive.stem), str(positive)]
compiled = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
(OUT / 'positive_compile.log').write_text(compiled.stdout + compiled.stderr)
assert compiled.returncode == 0, compiled.stdout + compiled.stderr
executed = subprocess.run([str(OUT / positive.stem)], cwd=ROOT, text=True, capture_output=True)
(OUT / 'positive_runtime.log').write_text(executed.stdout + executed.stderr)
assert executed.returncode == 0, executed.stdout + executed.stderr
assert 'double string.free() detected' not in executed.stdout + executed.stderr
print('threadmetadatastore ownership: direct borrow, Arc clone, task retention and final Weak release passed')
results = []
for name, (source, line, expected) in CASES.items():
    path = OUT / f'{name}.v'
    path.write_text(source)
    command = [COMPILER, *FLAGS, '-check', '-path', f'{ROOT}|@vlib|@vmodules', str(path)]
    run = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    output = run.stdout + run.stderr
    (OUT / f'{name}.log').write_text(output)
    diagnostics = [{'file': Path(file).name, 'line': int(at), 'column': int(column), 'message': message}
                   for file, at, column, message in re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$', output, re.M)]
    assert run.returncode != 0 and diagnostics, (name, run.returncode, output)
    assert all(item['file'] == path.name for item in diagnostics), (name, output)
    assert any(item['line'] == line and expected in item['message'] for item in diagnostics), (name, output)
    results.append({'case': name, 'fixture': path.name, 'expected_line': line,
                    'expected_diagnostic': expected, 'exit_code': run.returncode,
                    'passed': True, 'diagnostics': diagnostics})
    print(f'threadmetadatastore ownership: {name} rejected at {path.name}:{line}')
toolchain = json.loads((ROOT / 'docs/ranks_44_46_48_toolchain.json').read_text())
compiler_path = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler_path.read_bytes()).hexdigest()
assert binary_hash == toolchain['ownership_compiler_binary_sha256']
(ROOT / 'docs/thread_metadata_store_ownership_validation.json').write_text(json.dumps({
    'module': 'threadmetadatastore', 'mode': '-ownership', 'flags': FLAGS,
    'compiler_commit': toolchain['commit'], 'compiler_sha256': binary_hash,
    'positive': {'fixture': positive.name, 'compiled': True, 'executed': True,
                'assertions': ['direct borrowed read', 'clone retains allocation', 'consumed clone releases one owner',
                               'pending database task retains connection', 'last owner releases native resource exactly once',
                               'weak upgrade stops after final release']},
    'negative_compile_checks': results,
    'additional_positive': 'scripts/test_threadmetadatastore.sh; 14 focused behavior functions',
}, indent=2) + '\n')
