#!/usr/bin/env python3
"""Exact-line ownership diagnostics and native Arc/Weak release control."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess
from v_toolchain import compiler_identity

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build/bufferdiff_ownership'
OUT.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
CASES = {
    'snapshot_move': ('''module main
import modules.text.bufferdiff as diff
fn main() {
 snapshot := diff.DiffSnapshot{base_text: diff.local_text_snapshot(1, 1, 'owned'.to_owned())}
 shared := diff.share_snapshot(snapshot)
 println(diff.snapshot_buffer_id(&snapshot)) // EXPECT
 drop_owned(shared)
}
''', 'moved value'),
    'native_entity_move': ('''module main
import modules.text.bufferdiff as diff
fn release(_ diff.NativeKind, _ u64) {}
fn main() {
 base := diff.native_handle(1, .buffer, release)
 buffer := diff.local_text_snapshot(2, 2, 'owned'.to_owned())
 state := diff.diff_new_with_base_text_buffer(&buffer, base)
 println(diff.native_owner_count(&base)) // EXPECT
 println(diff.diff_base_text_exists(&state))
}
''', 'moved value'),
    'update_move': ('''module main
import modules.text.bufferdiff as diff
fn consume(update diff.DiffUpdate) { drop_owned(update) }
fn main() {
 update := diff.DiffUpdate{base_text: diff.local_text_snapshot(1, 1, 'owned'.to_owned())}
 consume(update)
 println(update.base_text.text) // EXPECT
}
''', 'moved value'),
    'borrow_live_during_move': ('''module main
import modules.text.bufferdiff as diff
fn consume(owner diff.SharedText) { drop_owned(owner) }
fn main() {
 owner := diff.shared_text('owned'.to_owned())
 borrowed := &owner
 consume(owner) // EXPECT
 println(diff.shared_text_copy(borrowed))
}
''', 'because it is borrowed'),
    'borrow_live_during_assignment': ('''module main
import modules.text.bufferdiff as diff
fn main() {
 mut owner := diff.shared_text('owned'.to_owned())
 borrowed := &owner
 owner = diff.shared_text('replacement'.to_owned()) // EXPECT
 println(diff.shared_text_copy(borrowed))
}
''', 'because it is borrowed'),
}
positive = OUT / 'borrow_clone_release_positive.v'
positive.write_text('''module main
import modules.text.bufferdiff as diff
__global released = 0
fn release(_ diff.NativeKind, _ u64) { released++ }
fn consume_text(owner diff.SharedText) { assert diff.shared_text_copy(&owner) == 'owned'; drop_owned(owner) }
fn consume_native(owner diff.NativeHandle) { assert diff.native_owner_count(&owner) >= 1; drop_owned(owner) }
fn main() {
 text := diff.shared_text('owned'.to_owned())
 borrowed := &text
 retained := text.clone()
 assert diff.shared_text_owner_count(borrowed) == 2
 consume_text(retained)
 assert diff.shared_text_owner_count(borrowed) == 1
 assert diff.shared_text_copy(borrowed) == 'owned'
 owner := diff.native_handle(1, .buffer, release)
 weak := diff.downgrade_native(&owner)
 snapshot := diff.local_text_snapshot(2, 2, 'buffer'.to_owned())
 state := diff.diff_new_with_base_text_buffer(&snapshot, owner.clone())
 assert diff.native_owner_count(&owner) == 2
 lease := diff.diff_base_text_buffer(&state)
 assert diff.native_owner_count(&owner) == 3
 consume_native(lease)
 assert diff.native_owner_count(&owner) == 2
 drop_owned(state)
 assert diff.native_owner_count(&owner) == 1 && released == 0
 assert diff.native_alive(&weak)
 assert diff.native_owner_count(&owner) == 1
 drop_owned(owner)
 assert released == 1 && !diff.native_alive(&weak)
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
    results.append({'case': name, 'fixture': path.name, 'expected_line': line,
                    'expected_diagnostic': expected, 'exit_code': run.returncode,
                    'passed': True, 'diagnostics': diagnostics})
    print(f'bufferdiff ownership: {name} rejected at {path.name}:{line}')
identity = compiler_identity(COMPILER)
(validation_output(ROOT, 'buffer_diff_ownership_validation.json')).write_text(json.dumps({
    'module': 'bufferdiff', 'mode': '-ownership', 'flags': FLAGS,
    **identity,
    'positive': {'fixture': positive.name, 'compiled': True, 'executed': True,
                'assertions': ['direct borrowed read', 'Arc clone retains allocation', 'consumed clone releases exactly one owner',
                               'BufferDiff consumes a base entity', 'getter returns a retained owning native lease',
                               'weak upgrade releases its temporary strong owner', 'last owner releases native resource exactly once']},
    'negative_compile_checks': results,
    'additional_positive': 'scripts/test_bufferdiff.sh; native task cancellation and exact payload release regression',
}, indent=2) + '\n')
print('bufferdiff ownership: positive borrow/clone/native lifetime control passed')
