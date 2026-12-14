#!/usr/bin/env python3
"""Check ownership and explicit closed-result boundaries against public APIs."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT/'build/gpuiapp/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
COMPILER = os.environ.get('V_COMPILER','v')
FLAGS = ['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
HEADER = 'module main\nimport modules.gpui.gpuiapp\n__global probe_releases = 0\nfn release(id u64) { if id == 9001 || id == 9002 { probe_releases++ } }\nfn make_resource(id u64) gpuiapp.Resource {\n dispatch := unsafe { gpuiapp.static_resource_release(release) }\n return gpuiapp.new_resource(id,dispatch)\n}\nfn make_cell() gpuiapp.AppCell { return gpuiapp.new_app(gpuiapp.new_platform(gpuiapp.PlatformSnapshot{}),make_resource(9001),make_resource(9002)) }\nfn make_app() gpuiapp.App { return gpuiapp.App{platform:gpuiapp.new_platform(gpuiapp.PlatformSnapshot{}),text_system_resource:make_resource(3),background:make_resource(4),foreground:make_resource(5),asset_source_resource:make_resource(6),svg_renderer_resource:make_resource(7),http_client_resource:make_resource(8),missing_glyph_callback:gpuiapp.new_missing_glyph_slot()} }\n'

CASES = {}

def case(name, category, body, *phrases):
    CASES[name] = (category, body, phrases)

case('resource_move', 'ownership', '''fn main() {
 owner := make_resource(1)
 drop_owned(owner)
 println(owner.id) // rejected here
}
''', 'use of moved value')
case('resource_borrow_move', 'ownership', '''fn main() {
 owner := make_resource(1)
 borrowed := &owner
 drop_owned(owner) // rejected here
 println(borrowed.id)
}
''', 'borrow')
case('guard_move', 'ownership', '''fn main() {
 cell := make_cell()
 guard := cell.borrow('misuse') or { panic(err) }
 drop_owned(guard)
 println(guard.read(fn (app &gpuiapp.App) int { return app.pending_updates })) // rejected here
}
''', 'use of moved value')
case('app_direct_borrow_mutation', 'ownership', '''fn main() {
 mut app := make_app()
 borrowed := &app
 app.set_global(gpuiapp.IntValue{value:1}) // rejected here
 println(borrowed.pending_updates)
}
''', 'borrow')
case('scoped_read_pointer', 'scoped_result', '''fn main() {
 cell := make_cell()
 guard := cell.borrow('misuse') or { panic(err) }
 leaked := guard.read(fn (app &gpuiapp.App) &string { return &app.keyboard_layout_name }) // rejected here
 println(leaked.len)
}
''', 'scoped callback result must be a supported owned value')
case('scoped_global_pointer', 'scoped_result', '''fn main() {
 mut app := make_app()
 app.set_global(gpuiapp.IntValue{value:1})
 key := 'i64'
 leaked := app.read_global(&key, fn (value &gpuiapp.Value, _ &gpuiapp.App) &gpuiapp.Value { return value }) // rejected here
 println(leaked.type_key())
}
''', 'scoped callback result must be a supported owned value')
case('scoped_borrowed_aggregate', 'scoped_result', '''struct BorrowedResult { value &string }
fn main() {
 cell := make_cell()
 guard := cell.borrow('misuse') or { panic(err) }
 leaked := guard.read(fn (app &gpuiapp.App) BorrowedResult { return BorrowedResult{value:&app.keyboard_layout_name} }) // rejected here
 println(leaked.value.len)
}
''', 'scoped callback result must be a supported owned value')
case('global_borrowed_value', 'retained_value_type', '''struct BorrowedGlobal { resource &gpuiapp.Resource }
fn main() {
 mut app := make_app()
 resource := make_resource(1)
 app.set_global(BorrowedGlobal{resource:&resource}) // rejected here
}
''', 'cannot use', 'gpuiapp.Value')
case('inspector_borrowed_result', 'scoped_inspector_type', '''fn main() {
 app := make_app()
 app.text_system(fn (resource &gpuiapp.Resource) &gpuiapp.Resource { return resource }) // rejected here
}
''', 'cannot use', 'gpuiapp.Resource')

POSITIVE = HEADER + '''fn retained_guard() gpuiapp.AppRef {
 cell := make_cell()
 return cell.borrow('positive owning guard') or { panic(err) }
}
fn main() {
 mut guard := retained_guard()
 assert probe_releases == 0
 assert guard.read(fn (app &gpuiapp.App) int { return app.pending_updates }) == 0
 text := guard.read(fn (app &gpuiapp.App) string { return app.keyboard_layout_name.clone() })
 assert text.len == 0
 guard.drop()
 assert probe_releases == 2
 mut app := make_app()
 app.text_system(fn (resource &gpuiapp.Resource) { assert resource.id == 3 })
 app.key_bindings(fn (bindings &[]gpuiapp.KeyBinding) { assert bindings.len == 0 })
 app.clear_key_bindings()
 println('gpuiapp: owning guard retained the allocation and released both native executors')
}
'''

def errors(output):
    output = re.sub(r'\x1b\[[0-9;]*m', '', output)
    return [(Path(path).resolve(), int(line), message) for path, line, message in
            re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$', output, re.M)]


def compile_source(name, source, native=False):
    path = BUILD / (name + '.v')
    path.write_text(source)
    arguments = [COMPILER, *FLAGS]
    arguments += ['-o', str(BUILD / name)] if native else ['-check']
    result = subprocess.run([*arguments, str(path)], cwd=ROOT, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    return path, result


def main():
    records = []
    _, positive = compile_source('positive_owning_guard', POSITIVE)
    if positive.returncode:
        raise SystemExit('Positive control did not compile; negatives are not counted:\n' + positive.stdout)
    records.append({'case':'positive_compile', 'category':'positive_control', 'passed':True, 'exit_code':0})
    scope_file = (ROOT / 'modules/gpui/gpuiapp/scoped.v').resolve()
    scope_line = next(n for n, line in enumerate(scope_file.read_text().splitlines(), 1)
                      if '$compile_error(' in line and 'scoped callback result' in line)
    for name, (category, body, phrases) in CASES.items():
        source = HEADER + body
        fixture = ROOT / 'tests/ownership' / ('gpuiapp_' + name + '.v.txt')
        fixture.write_text(source)
        marked_line = next(n for n, line in enumerate(source.splitlines(), 1) if '// rejected here' in line)
        path, result = compile_source(name, source, native=(category == 'scoped_result'))
        diagnostics = errors(result.stdout)
        expected_file, expected_line = ((scope_file, scope_line) if category == 'scoped_result'
                                       else (path.resolve(), marked_line))
        passed = result.returncode != 0 and bool(diagnostics) and all(
            file == expected_file and line == expected_line and all(phrase in message for phrase in phrases)
            for file, line, message in diagnostics)
        records.append({'case':name, 'category':category, 'passed':passed, 'exit_code':result.returncode,
                        'fixture':str(fixture.relative_to(ROOT)), 'fixture_call_line':marked_line,
                        'expected_file':str(expected_file.relative_to(ROOT)), 'expected_line':expected_line,
                        'expected_phrases':phrases, 'compilation_mode':'native' if category == 'scoped_result' else 'check',
                        'diagnostics':[{'file':str(file.relative_to(ROOT)), 'line':line, 'message':message}
                                       for file, line, message in diagnostics]})
        print(name + ': ' + ('rejected at intended boundary' if passed else 'FAILED\n' + result.stdout), flush=True)
    _, native = compile_source('positive_owning_guard', POSITIVE, native=True)
    native_status, native_output = native.returncode, native.stdout
    if native_status == 0:
        result = subprocess.run([str(BUILD / 'positive_owning_guard')], cwd=ROOT, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
        native_status, native_output = result.returncode, result.stdout
    (BUILD / 'positive_owning_guard_runtime.log').write_text(native_output)
    native_passed = native_status == 0 and 'released both native executors' in native_output
    records.append({'case':'positive_owning_guard_runtime', 'category':'positive_control',
                    'passed':native_passed, 'exit_code':native_status,
                    'native_final_releases':2 if native_passed else None})
    print('positive owning guard runtime: ' + ('passed' if native_passed else 'FAILED\n' + native_output), flush=True)
    report = {'module':'gpuiapp', 'compiler_record':'docs/ranks_57_59_61_toolchain.json', 'flags':FLAGS[:4],
              'cases':records, 'all_passed':all(record['passed'] for record in records),
              'ownership_rejection_cases':sum(record.get('category') == 'ownership' for record in records),
              'api_boundary_rejection_cases':sum(record.get('category') in ['scoped_result','retained_value_type','scoped_inspector_type'] for record in records),
              'positive_controls':sum(record.get('category') == 'positive_control' for record in records)}
    (validation_output(ROOT, 'gpui_app_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
    raise SystemExit(0 if report['all_passed'] else 1)

if __name__ == '__main__':
    main()
