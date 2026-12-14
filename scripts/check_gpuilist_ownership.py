#!/usr/bin/env python3
"""Check exact rejected ownership misuse plus a native release positive control."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'gpuilist' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']
HEADER = '''module main
import modules.gpui.gpuilist
fn release(_ u64) {}
fn layout(_ &gpuilist.HostResource, _ gpuilist.AvailableSize, mut _ gpuilist.Window, mut _ gpuilist.App) gpuilist.Size { return gpuilist.Size{} }
fn prepaint(_ &gpuilist.HostResource, _ gpuilist.Point, mut _ gpuilist.Window, mut _ gpuilist.App) {}
fn paint(_ &gpuilist.HostResource, mut _ gpuilist.Window, mut _ gpuilist.App) {}
fn render(_ &gpuilist.HostResource, _ int, mut _ gpuilist.Window, mut _ gpuilist.App) gpuilist.Element {
 return gpuilist.Element{ owner: gpuilist.new_host_resource(2, release), layout: layout, prepaint: prepaint, paint: paint }
}
fn consume_state(state gpuilist.ListState) { _ = gpuilist.item_count(&state) }
fn consume_resource(owner gpuilist.HostResource) { _ = owner.id }
fn consume_list(list gpuilist.List) { _ = list.sizing_behavior }
fn create_list() gpuilist.List {
 return gpuilist.list(gpuilist.new_state(5, .top, 10), gpuilist.RenderItem{ owner: gpuilist.new_host_resource(1, release), call: render })
}
'''
CASES = {
 'moved_state': ('''fn main() {
 state := gpuilist.new_state(5, .top, 10)
 consume_state(state)
 println(gpuilist.item_count(&state)) // rejected here
}
''', 'use of moved value'),
 'state_move_while_borrowed': ('''fn main() {
 state := gpuilist.new_state(5, .top, 10)
 borrowed := &state
 consume_state(state) // rejected here
 println(gpuilist.item_count(borrowed))
}
''', 'borrowed'),
 'moved_list': ('''fn main() {
 list := create_list()
 consume_list(list)
 println(list.sizing_behavior) // rejected here
}
''', 'use of moved value'),
 'list_move_while_borrowed': ('''fn main() {
 list := create_list()
 borrowed := &list
 consume_list(list) // rejected here
 println(gpuilist.item_count(&borrowed.state))
}
''', 'borrowed'),
 'moved_render_callback': ('''fn main() {
 renderer := gpuilist.RenderItem{ owner: gpuilist.new_host_resource(1, release), call: render }
 list := gpuilist.list(gpuilist.new_state(5, .top, 10), renderer)
 println(renderer.owner.id) // rejected here
 println(list.sizing_behavior)
}
''', 'use of moved value'),
 'resource_move_while_borrowed': ('''fn main() {
 owner := gpuilist.new_host_resource(1, release)
 borrowed := &owner
 consume_resource(owner) // rejected here
 println(gpuilist.resource_strong_count(borrowed))
}
''', 'borrowed'),
 'moved_element': ('''fn main() {
 element := gpuilist.Element{ owner: gpuilist.new_host_resource(2, release), layout: layout, prepaint: prepaint, paint: paint }
 item := gpuilist.ItemLayout{ element: element }
 println(element.owner.id) // rejected here
 println(item.index)
}
''', 'use of moved value'),
}
results = []
for name, (body, expected) in CASES.items():
    source = HEADER + body
    line = next(i for i, text in enumerate(source.splitlines(), 1) if '// rejected here' in text)
    path = BUILD / (name + '.v')
    path.write_text(source)
    proc = subprocess.run([COMPILER, *FLAGS, '-check', str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    wanted = [(p,n,m) for p,n,m in diagnostics if Path(p).name == path.name and int(n) == line and expected in m]
    unrelated = [d for d in diagnostics if d not in wanted]
    passed = proc.returncode != 0 and bool(wanted) and not unrelated
    results.append({'case': name, 'passed': passed, 'exit_code': proc.returncode, 'expected_line': line, 'expected_diagnostic': expected,
                    'diagnostics': [{'file': Path(p).name, 'line': int(n), 'message': m} for p,n,m in diagnostics]})
    print(name + ': ' + ('rejected as required' if passed else 'FAILED\n' + proc.stdout), flush=True)
positive = '''module main
import modules.gpui.gpuilist
__global (releases = map[u64]int{})
fn release(id u64) { releases[id] = (releases[id] or { 0 }) + 1; assert releases[id] == 1 }
fn consume(owner gpuilist.HostResource) { assert gpuilist.resource_strong_count(&owner) == 2 }
fn contains(_ &gpuilist.HostResource, _ &gpuilist.Window, _ &gpuilist.App) bool { return false }
fn upgraded(owners []gpuilist.HostResource) bool { defer { drop_owned(owners) }; return owners.len == 1 }
fn resource_scope() gpuilist.WeakResource {
 owner := gpuilist.new_host_resource(41, release)
 borrowed := &owner
 assert gpuilist.resource_strong_count(borrowed) == 1
 consume(gpuilist.clone_resource(&owner))
 assert gpuilist.resource_strong_count(&owner) == 1
 weak := gpuilist.downgrade_resource(&owner)
 assert upgraded(gpuilist.upgrade_resource(&weak))
 assert gpuilist.resource_strong_count(&owner) == 1
 return weak
}
fn focus_scope() {
 state := gpuilist.new_state(2, .top, 10)
 focus := gpuilist.FocusHandle{ owner: gpuilist.new_host_resource(42, release), contains: contains }
 gpuilist.splice_focusable(&state, gpuilist.IndexRange{ end: 1 }, gpuilist.FocusItems{ entries: [gpuilist.focus_entry(focus)] })
 assert gpuilist.item_count(&state) == 2
 gpuilist.apply_uniform_item_height(&state, 20)
 gpuilist.remeasure(&state)
 assert releases[42] == 0
}
fn main() {
 weak := resource_scope()
 assert releases[41] == 1
 assert !upgraded(gpuilist.upgrade_resource(&weak))
 focus_scope()
 assert releases[42] == 1
 println('gpuilist ownership positive: borrow/clone/move and exact final resource/focus release passed')
}
'''
path = BUILD / 'positive.v'
path.write_text(positive)
binary = BUILD / 'positive'
proc = subprocess.run([COMPILER, *FLAGS, '-o', str(binary), str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'positive_compile.log').write_text(proc.stdout)
run_code = None
output = proc.stdout
if proc.returncode == 0:
    run = subprocess.run([str(binary)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / 'positive_run.log').write_text(run.stdout)
    run_code = run.returncode
    output = run.stdout
passed = proc.returncode == 0 and run_code == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output)
results.append({'case': 'borrow_clone_move_and_exact_native_release_positive_control', 'passed': passed, 'compile_exit_code': proc.returncode, 'run_exit_code': run_code})
print('native positive control: ' + ('passed' if passed else 'FAILED\n' + output), flush=True)
(validation_output(ROOT, 'gpui_list_ownership_validation.json')).write_text(json.dumps({'module': 'gpuilist', 'flags': FLAGS[:4], 'cases': results, 'all_passed': all(r['passed'] for r in results)}, indent=2) + '\n')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
