#!/usr/bin/env python3
"""Check exact-line ownership diagnostics and a native final-release control."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess
ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/terminalview_ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
PATH_FLAGS = ['-path', f'{ROOT}|@vlib|@vmodules']
CASES = {
    'native_handle_use_after_move': ("""module main
import terminalview
fn release(_ terminalview.NativeKind, _ u64) {}
fn consume(handle terminalview.NativeHandle) { _ = handle.id }
fn main() {
 owner := terminalview.new_native_handle(7, .callback, release)
 consume(owner)
 println(owner.id)
}
""", 'use of moved value', 8),
    'move_directly_borrowed_native_handle': ("""module main
import terminalview
fn release(_ terminalview.NativeKind, _ u64) {}
fn consume(handle terminalview.NativeHandle) { _ = handle.id }
fn main() {
 owner := terminalview.new_native_handle(7, .callback, release)
 borrowed := &owner
 consume(owner)
 println(terminalview.native_strong_count(borrowed))
}
""", 'borrowed', 8),
    'view_consumed_by_read_only_builder': ("""module main
import terminalview
fn release(_ terminalview.NativeKind, _ u64) {}
fn main() {
 owner := terminalview.new_native_handle(7, .terminal, release)
 weak := terminalview.downgrade_native(&owner)
 view := terminalview.TerminalView{terminal: terminalview.clone_native(&owner), workspace: terminalview.clone_weak_native(&weak), project: terminalview.clone_weak_native(&weak), focus_handle: terminalview.clone_native(&owner), blink_manager: terminalview.clone_native(&owner)}
 changed := terminalview.terminal_view_with_read_only(view, true)
 println(view.read_only)
 println(changed.read_only)
}
""", 'use of moved value', 9),
    'block_capture_consumed_by_renderer': ("""module main
import terminalview
fn release(_ terminalview.NativeKind, _ u64) {}
fn main() {
 properties := terminalview.BlockProperties{height: 3, captures: [terminalview.new_native_handle(7, .callback, release)]}
 block := terminalview.new_block(properties)
 println(properties.captures.len)
 retained := terminalview.clone_block(&block)
 _ = retained
}
""", 'use of moved value', 7),
    'task_id_consumed_by_rerun_override': ("""module main
import terminalview
fn main() {
 task_id := 'build'.to_owned()
 action := terminalview.terminal_rerun_override(task_id)
 println(task_id)
 println(action.task_id.len)
}
""", 'use of moved value', 6),
}

positive = """module main
import terminalview
__global (released int)
fn release(_ terminalview.NativeKind, _ u64) { released++ }
fn consume(handle terminalview.NativeHandle) { assert handle.id == 7 }
fn consume_block(block terminalview.BlockRef) { retained := terminalview.clone_block(&block); drop_owned(retained) }
fn exercise() {
 owner := terminalview.new_native_handle(7, .callback, release)
 borrowed := &owner
 retained := terminalview.clone_native(borrowed)
 assert terminalview.native_strong_count(borrowed) == 2
 consume(retained)
 assert terminalview.native_strong_count(borrowed) == 1
 block := terminalview.new_block(terminalview.BlockProperties{height: 2, captures: [terminalview.clone_native(borrowed)]})
 assert terminalview.native_strong_count(borrowed) == 2
 consume_block(block)
 assert terminalview.native_strong_count(borrowed) == 1
 action := terminalview.terminal_rerun_override('build'.to_owned())
 assert action.allow_concurrent_runs == ?bool(true)
 assert action.use_new_terminal == ?bool(false)
}
fn main() { exercise(); assert released == 1 }
"""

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
                'assertions': ['direct whole-owner borrow', 'consuming read-only, rerun and block APIs', 'Arc counts 2 to 1', 'exactly one native final release']})
print('borrow_clone_positive: ' + ('passed' if passed else 'FAILED\n' + compiled.stdout + compiled.stderr + runtime_output), flush=True)
compiler = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler.read_bytes()).hexdigest()
toolchain = json.loads((ROOT / 'docs/ranks_62_64_66_toolchain.json').read_text())
assert binary_hash == toolchain['ownership_compiler_binary_sha256']
record = {'compiler_commit': toolchain['commit'], 'compiler_sha256': binary_hash, 'flags': FLAGS,
          'negative_checks': len(CASES), 'positive_checks': 1, 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(r['passed'] for r in results): raise SystemExit(1)
(ROOT / 'docs/terminal_view_ownership_validation.json').write_text(json.dumps(record, indent=2) + '\n')
