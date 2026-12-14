#!/usr/bin/env python3
"""Check the public owned-callback API, including its static dispatch boundary."""
from repository_layout import validation_output
from pathlib import Path
import json, os, re, subprocess
ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'gpuiapp_callbacks' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-W', '-check', '-path', str(ROOT) + '|@vlib|@vmodules']
PREFIX = '''module main
import modules.gpui.gpuiapp
fn release(_ u64) {}
fn call(mut _ gpuiapp.CallbackCapture, mut _ gpuiapp.App) {}
'''
CASES = {
    'callback_move': ('''fn take(callback gpuiapp.OwnedAppCallback) { assert callback.owner.is_active() }
fn main() {
 callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{}, unsafe { gpuiapp.static_app_dispatch(call) })
 take(callback)
 assert callback.owner.is_active() // rejected here
}
''', 'use of moved value'),
    'output_move': ('''fn take(output gpuiapp.CallbackOutput) { assert output.values.len == 1 }
fn main() {
 output := gpuiapp.new_callback_output(gpuiapp.IntValue{ value: 3 })
 take(output)
 println(output.values.len) // rejected here
}
''', 'use of moved value'),
    'capture_move': ('''fn main() {
 capture := gpuiapp.CallbackCapture{ resources: [gpuiapp.new_resource(99, unsafe { gpuiapp.static_resource_release(release) })] }
 callback := gpuiapp.new_owned_app_callback(capture, unsafe { gpuiapp.static_app_dispatch(call) })
 println(capture.resources.len) // rejected here
 assert callback.owner.is_active()
}
''', 'use of moved value'),
    'borrowed_resource_move': ('''fn main() {
 resource := gpuiapp.new_resource(99, unsafe { gpuiapp.static_resource_release(release) })
 borrowed := &resource
 callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{ resources: [resource] }, unsafe { gpuiapp.static_app_dispatch(call) }) // rejected here
 println(borrowed.id)
 assert callback.owner.is_active()
}
''', 'borrowed'),
    'local_reference_capture': ('''struct BorrowedCapture['a] { value &'a gpuiapp.Resource }
fn escape() gpuiapp.OwnedAppCallback {
 local := gpuiapp.new_resource(99, unsafe { gpuiapp.static_resource_release(release) })
 capture := gpuiapp.CallbackCapture{ values: [gpuiapp.CallbackValue(BorrowedCapture{ value: &local })] } // rejected here
 return gpuiapp.new_owned_app_callback(capture, unsafe { gpuiapp.static_app_dispatch(call) })
}
fn main() { callback := escape(); assert callback.owner.is_active() }
''', 'cast'),
    'raw_function_argument': ('''fn main() {
 callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{}, call) // rejected here
 assert callback.owner.is_active()
}
''', 'StaticAppDispatch'),
    'dispatch_requires_unsafe': ('''fn main() {
 dispatch := gpuiapp.static_app_dispatch(call) // rejected here
 callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{}, dispatch)
 assert callback.owner.is_active()
}
''', 'unsafe'),
    'private_dispatch_field': ('''fn main() {
 dispatch := gpuiapp.StaticAppDispatch{ call: call } // rejected here
 callback := gpuiapp.new_owned_app_callback(gpuiapp.CallbackCapture{}, dispatch)
 assert callback.owner.is_active()
}
''', 'private'),
    'resource_requires_static_release': ('''fn main() {
 resource := gpuiapp.new_resource(1, release) // rejected here
 println(resource.id)
}
''', 'StaticResourceRelease'),
    'release_requires_unsafe': ('''fn main() {
 dispatch := gpuiapp.static_resource_release(release) // rejected here
 resource := gpuiapp.new_resource(1, dispatch)
 println(resource.id)
}
''', 'unsafe'),
    'private_callback_field': ('''fn main() {
 callback := gpuiapp.OwnedAppCallback{ owner: gpuiapp.new_callback_owner(gpuiapp.CallbackCapture{}), call: call } // rejected here
 assert callback.owner.is_active()
}
''', 'private'),
}
POSITIVE = PREFIX + '''fn main() {
 resource := gpuiapp.new_resource(99, unsafe { gpuiapp.static_resource_release(release) })
 borrowed := &resource
 capture := gpuiapp.CallbackCapture{ resources: [borrowed.clone()], strings: ['owned'.clone()] }
 dispatch := unsafe { gpuiapp.static_app_dispatch(call) }
 callback := gpuiapp.new_owned_app_callback(capture, dispatch)
 token := callback.owner.clone()
 token.cancel()
 assert !callback.owner.is_active()
 assert borrowed.id == 99
}
'''
def run(name, source):
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    return path, result

def diagnostics(text):
    text = re.sub(r'\x1b\[[0-9;]*m', '', text)
    return [(Path(p).resolve(), int(line), message) for p, line, message in re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$', text, re.M)]

records = []
_, result = run('positive', POSITIVE)
assert result.returncode == 0, result.stdout
records.append({'case': 'positive', 'status': 'accepted', 'exit_code': 0})
for name, (body, phrase) in CASES.items():
    source = PREFIX + body
    (ROOT / 'tests' / 'ownership' / ('gpuiapp_callback_' + name + '.v.txt')).write_text(source)
    path, result = run(name, source)
    line = next(i for i, value in enumerate(source.splitlines(), 1) if '// rejected here' in value)
    errors = diagnostics(result.stdout)
    assert result.returncode != 0 and errors and all(p == path.resolve() and n == line and phrase in message for p, n, message in errors), name + ': expected diagnostic missing or unrelated errors:\n' + result.stdout
    records.append({'case': name, 'status': 'rejected', 'exit_code': result.returncode, 'expected_line': line, 'expected_diagnostic': phrase, 'diagnostics': [{'line': n, 'message': message} for _, n, message in errors]})
    print(name + ': rejected at intended use', flush=True)
(validation_output(ROOT, 'gpui_app_callback_ownership_validation.json')).write_text(json.dumps({'module': 'gpuiapp', 'flags': FLAGS[:5], 'cases': records, 'all_passed': True}, indent=2) + '\n')
print('gpuiapp callbacks: positive control and 11 ownership/API-negative probes passed')
