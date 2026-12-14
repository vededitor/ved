#!/usr/bin/env python3
"""Require rejected moves and live-borrow conflicts through rank-44's public API."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'buffersearch' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', '-path', str(ROOT) + '|@vlib|@vmodules']
FACTORY = '''
fn release(_ buffersearch.NativeKind, _ u64) {}
fn make_bar() buffersearch.BufferSearchBar {
 return buffersearch.new_buffer_search_bar(buffersearch.new_native_handle(1, .bar, release),
  buffersearch.new_native_handle(2, .editor, release), buffersearch.new_native_handle(3, .editor, release),
  buffersearch.SearchSettings{}, buffersearch.Host{}, []buffersearch.NativeHandle{})
}
'''
CASES = {
    'moved_bar': ('''module main
import modules.search.buffersearch
fn consume(value buffersearch.BufferSearchBar) { _ = buffersearch.is_dismissed(&value) }
fn main() {
 bar := make_bar()
 consume(bar)
 println(buffersearch.is_dismissed(&bar))
}
''', 'use of moved value', 7),
    'moved_native_owner': ('''module main
import modules.search.buffersearch
fn consume(value buffersearch.NativeHandle) { _ = value.id }
fn main() {
 owner := buffersearch.new_native_handle(9, .editor, release)
 consume(owner)
 println(owner.strong_count())
}
''', 'use of moved value', 7),
    'moved_search_receiver': ('''module main
import modules.search.buffersearch
fn consume(value buffersearch.SearchReceiver) { _ = value.status() }
fn main() {
 mut bar := make_bar()
 text := 'word'
 receiver := buffersearch.search(mut bar, &text, none, false)
 consume(receiver)
 println(receiver.status())
}
''', 'use of moved value', 9),
    'move_while_bar_borrowed': ('''module main
import modules.search.buffersearch
fn consume(value buffersearch.BufferSearchBar) { _ = buffersearch.is_dismissed(&value) }
fn main() {
 bar := make_bar()
 borrowed := &bar
 consume(bar)
 println(buffersearch.query(borrowed))
}
''', 'borrowed', 7),
}
results = []
for name, (source, expected, line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source + FACTORY)
    proc = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    wanted = [(p, n, m) for p, n, m in diagnostics if Path(p).name == path.name and int(n) == line and expected in m]
    unrelated = [d for d in diagnostics if d not in wanted]
    passed = proc.returncode != 0 and bool(wanted) and not unrelated
    results.append({'case': name, 'passed': passed, 'exit_code': proc.returncode, 'expected_diagnostic': expected,
                    'expected_line': line, 'diagnostics': [{'file': Path(p).name, 'line': int(n), 'message': m} for p, n, m in diagnostics]})
    print(name + ': ' + ('rejected as required' if passed else 'FAILED\n' + proc.stdout))

positive = '''module main
import modules.search.buffersearch
fn read(value &buffersearch.BufferSearchBar) { _ = buffersearch.is_dismissed(value) }
fn consume(value buffersearch.NativeHandle) { _ = value.id }
fn main() {
 bar := make_bar()
 read(&bar)
 borrowed := &bar
 println(buffersearch.query(borrowed))
 owner := buffersearch.new_native_handle(9, .editor, release)
 consume(owner.clone())
 println(owner.strong_count())
}
'''
path = BUILD / 'positive.v'
path.write_text(positive + FACTORY)
proc = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'positive.log').write_text(proc.stdout)
results.append({'case': 'borrow_and_clone_positive_control', 'passed': proc.returncode == 0, 'exit_code': proc.returncode})
print('borrow_and_clone_positive_control: ' + ('passed' if proc.returncode == 0 else 'FAILED\n' + proc.stdout))
(validation_output(ROOT, 'buffer_search_ownership_validation.json')).write_text(json.dumps({
    'module': 'buffersearch', 'flags': FLAGS[:5], 'cases': results,
    'all_passed': all(result['passed'] for result in results),
}, indent=2) + '\n')
raise SystemExit(0 if all(result['passed'] for result in results) else 1)
