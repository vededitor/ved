#!/usr/bin/env python3
"""Require ownership rejection through the rank-49 public API."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'hoverpopover' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', '-path', str(ROOT) + '|@vlib|@vmodules']
CASES = {
    'moved_native_owner': ('''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn consume(owner hoverpopover.NativeHandle) { println(owner.id) }
fn main() {
 owner := hoverpopover.new_native_handle(1, .editor, release)
 consume(owner)
 println(hoverpopover.strong_count(&owner))
}
''', 'use of moved value', 8),
    'move_while_owner_borrowed': ('''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn consume(owner hoverpopover.NativeHandle) { println(owner.id) }
fn main() {
 owner := hoverpopover.new_native_handle(1, .editor, release)
 borrowed := &owner
 consume(owner)
 println(hoverpopover.strong_count(borrowed))
}
''', 'borrowed', 8),
    'move_while_text_borrowed': ('''module main
import modules.editor.hoverpopover
fn consume(text string) { println(text) }
fn main() {
 text := 'owned text'.to_owned()
 borrowed := &text
 consume(text)
 println(hoverpopover.truncated_to_byte_budget(borrowed, 4))
}
''', 'borrowed', 7),
    'moved_owned_prefix': ('''module main
import modules.editor.hoverpopover
fn consume(text string) { println(text) }
fn main() {
 text := 'owned text'.to_owned()
 prefix := hoverpopover.truncated_to_byte_budget(&text, 4)
 consume(prefix)
 println(prefix)
}
''', 'use of moved value', 8),
    'reused_semantic_completion': ('''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn main() {
 mut editor := hoverpopover.Editor{owner: hoverpopover.new_native_handle(1, .editor, release)}
 values := [hoverpopover.HoverResult{contents: [hoverpopover.HoverBlock{text: 'text'.to_owned()}]}]
 hoverpopover.complete_semantic_hover(mut editor, 1, values)
 println(values[0].contents[0].kind)
}
''', 'use of moved value', 8),
    'reused_debugger_completion': ('''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn main() {
 mut editor := hoverpopover.Editor{owner: hoverpopover.new_native_handle(1, .editor, release)}
 values := [hoverpopover.DebuggerResponse{data: [u8(1)]}]
 hoverpopover.complete_debugger_hover(mut editor, 1, values)
 println(values[0].data.len)
}
''', 'use of moved value', 8),
    'reused_document_links_completion': ('''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn main() {
 mut editor := hoverpopover.Editor{owner: hoverpopover.new_native_handle(1, .editor, release)}
 values := [hoverpopover.DocumentLink{tooltip: ['link'.to_owned()]}]
 hoverpopover.complete_document_links(mut editor, 1, values)
 println(values[0].range == none)
}
''', 'use of moved value', 8),
}
results = []
for name, (source, expected, line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    errors = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', result.stdout, re.M)
    wanted = [e for e in errors if Path(e[0]).name == path.name and int(e[1]) == line and expected in e[2]]
    passed = result.returncode != 0 and bool(wanted) and all(e in wanted for e in errors)
    results.append({'case': name, 'passed': passed, 'exit_code': result.returncode, 'expected_line': line, 'expected_diagnostic': expected, 'diagnostics': [{'file': Path(p).name, 'line': int(n), 'message': m} for p, n, m in errors]})
    print(name + ': ' + ('rejected as required' if passed else 'FAILED\n' + result.stdout))
positive = '''module main
import modules.editor.hoverpopover
fn release(_ hoverpopover.NativeKind, _ u64) {}
fn consume(owner hoverpopover.NativeHandle) { println(owner.id) }
fn main() {
 owner := hoverpopover.new_native_handle(1, .editor, release)
 consume(hoverpopover.clone_handle(&owner))
 println(hoverpopover.strong_count(&owner))
 text := 'owned text'.to_owned()
 prefix := hoverpopover.truncated_to_byte_budget(&text, 4)
 println(text)
 println(prefix)
 mut editor := hoverpopover.Editor{owner: hoverpopover.clone_handle(&owner)}
 hovers := [hoverpopover.HoverResult{contents: [hoverpopover.HoverBlock{text: 'text'.to_owned()}]}]
 hoverpopover.complete_semantic_hover(mut editor, 1, hovers.clone())
 println(hovers[0].contents[0].kind)
 responses := [hoverpopover.DebuggerResponse{data: [u8(1)]}]
 hoverpopover.complete_debugger_hover(mut editor, 1, responses.clone())
 println(responses[0].data.len)
 links := [hoverpopover.DocumentLink{tooltip: ['link'.to_owned()]}]
 hoverpopover.complete_document_links(mut editor, 1, links.clone())
 println(links[0].range == none)
}
'''
path = BUILD / 'positive.v'
path.write_text(positive)
result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'positive.log').write_text(result.stdout)
results.append({'case': 'borrow_and_clone_positive_control', 'passed': result.returncode == 0, 'exit_code': result.returncode})
print('borrow_and_clone_positive_control: ' + ('passed' if result.returncode == 0 else 'FAILED\n' + result.stdout))
(validation_output(ROOT, 'hover_popover_ownership_validation.json')).write_text(json.dumps({'module': 'hoverpopover', 'flags': FLAGS[:5], 'cases': results, 'all_passed': all(r['passed'] for r in results)}, indent=2) + '\n')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
