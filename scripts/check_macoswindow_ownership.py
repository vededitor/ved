#!/usr/bin/env python3
"""Check real rejected moves and live borrows through rank 52's public API."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'macoswindow' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', '-path', str(ROOT) + '|@vlib|@vmodules']
HEADER = '''module main
import modules.platform.macos.macoswindow
import sync.arc
fn release(_ macoswindow.NativeKind, _ u64) {}
fn make_window() macoswindow.MacWindow {
 return macoswindow.open_window(macoswindow.new_runtime(macoswindow.Host{}), 1,
  macoswindow.WindowParams{}, arc.new_atomic(true),
  macoswindow.new_native_handle(9, .language, release)) or { panic(err) }
}
'''
CASES = {
 'moved_native_owner': ('''fn consume(owner macoswindow.NativeHandle) { _ = owner.id }
fn main() {
 owner := macoswindow.new_native_handle(1, .window, release)
 consume(owner)
 println(macoswindow.native_strong_count(&owner)) // rejected here
}
''', 'use of moved value'),
 'moved_window': ('''fn main() {
 window := make_window()
 macoswindow.consume_window(window)
 println(macoswindow.window_state_strong_count(&window.state)) // rejected here
}
''', 'use of moved value'),
 'moved_task': ('''fn main() {
 task := macoswindow.Task{kind: .activate, runtime: macoswindow.new_runtime(macoswindow.Host{})}
 macoswindow.run_task(task) or { panic(err) }
 println(task.kind) // rejected here
}
''', 'use of moved value'),
 'moved_shared_state': ('''fn consume(state macoswindow.WindowRef) { _ = macoswindow.window_state_strong_count(&state) }
fn main() {
 window := make_window()
 state := macoswindow.clone_window_state(&window.state)
 consume(state)
 println(macoswindow.window_state_strong_count(&state)) // rejected here
}
''', 'use of moved value'),
 'move_native_while_borrowed': ('''fn consume(owner macoswindow.NativeHandle) { _ = owner.id }
fn main() {
 owner := macoswindow.new_native_handle(1, .window, release)
 borrowed := &owner
 consume(owner) // rejected here
 println(macoswindow.native_strong_count(borrowed))
}
''', 'borrowed'),
 'moved_native_handle_lease': ('''fn consume(lease macoswindow.WindowHandleLease) { _ = lease.native_view_id }
fn main() {
 window := make_window()
 lease := macoswindow.window_handle(&window.state) or { panic(err) }
 consume(lease)
 println(lease.native_view_id) // rejected here
}
''', 'use of moved value'),
 'move_window_while_borrowed': ('''fn main() {
 window := make_window()
 borrowed := &window
 macoswindow.consume_window(window) // rejected here
 println(macoswindow.window_state_strong_count(&borrowed.state))
}
''', 'borrowed'),
}
results = []
for name, (body, expected) in CASES.items():
    source = HEADER + body
    line = next(i for i, text in enumerate(source.splitlines(), 1) if '// rejected here' in text)
    path = BUILD / (name + '.v')
    path.write_text(source)
    proc = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    wanted = [(p, n, m) for p, n, m in diagnostics if Path(p).name == path.name and int(n) == line and expected in m]
    unrelated = [d for d in diagnostics if d not in wanted]
    passed = proc.returncode != 0 and bool(wanted) and not unrelated
    results.append({'case': name, 'passed': passed, 'exit_code': proc.returncode, 'expected_diagnostic': expected,
                    'expected_line': line, 'diagnostics': [{'file': Path(p).name, 'line': int(n), 'message': m} for p,n,m in diagnostics]})
    print(name + ': ' + ('rejected as required' if passed else 'FAILED\n' + proc.stdout), flush=True)
positive = HEADER + '''fn consume(owner macoswindow.NativeHandle) { _ = owner.id }
fn main() {
 owner := macoswindow.new_native_handle(1, .window, release)
 borrowed := &owner
 println(macoswindow.native_strong_count(borrowed))
 consume(macoswindow.clone_native(&owner))
 println(macoswindow.native_strong_count(&owner))
 window := make_window()
 view := macoswindow.window_handle(&window.state) or { panic(err) }
 println(view.native_view_id)
 state := macoswindow.clone_window_state(&window.state)
 weak := macoswindow.downgrade_window_state(&state)
 println(macoswindow.upgrade_window_state(&weak).len)
}
'''
path = BUILD / 'positive.v'
path.write_text(positive)
proc = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'positive.log').write_text(proc.stdout)
results.append({'case': 'borrow_clone_and_retained_handle_positive_control', 'passed': proc.returncode == 0, 'exit_code': proc.returncode})
print('borrow_clone_and_retained_handle_positive_control: ' + ('passed' if proc.returncode == 0 else 'FAILED\n' + proc.stdout), flush=True)
(validation_output(ROOT, 'macos_window_ownership_validation.json')).write_text(json.dumps({'module': 'macoswindow', 'flags': FLAGS[:5], 'cases': results, 'all_passed': all(r['passed'] for r in results)}, indent=2) + '\n')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
