#!/usr/bin/env python3
"""Check concrete consuming APIs, direct Arc-owner borrows and clone retention."""
from pathlib import Path
import json
import hashlib
import re
import shutil
import os
import subprocess

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'build' / 'openaicompletion_ownership'
OUT.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check']
EXPECTED_LINES = {'request_move': 8, 'mapper_move': 6, 'raw_arc_getter_removed': 5,
                  'arc_move_while_borrowed': 7}
CASES = {
    'request_move': ('''module main
import openaicompletion as completion
fn main() {
 request := completion.LanguageModelRequest{}
 model := 'model'
 owner := 'openai'
 _ := completion.into_open_ai_response(request, &model, false, false, none, none, false, &owner) or { panic(err) }
 _ := completion.into_open_ai_response(request, &model, false, false, none, none, false, &owner) or { panic(err) }
}
''', 'moved value'),
    'mapper_move': ('''module main
import openaicompletion as completion
fn main() {
 mut mapper := completion.new_open_ai_response_event_mapper('openai')
 mut stream := completion.map_stream(mapper, completion.MissingResponseEventSource{})
 _ := completion.map_event(mut mapper, completion.ResponseStreamEvent{kind: .completed})
 completion.mapped_response_stream_close(mut stream)
}
''', 'moved value'),
    'raw_arc_getter_removed': ('''module main
import openaicompletion as completion
fn main() {
 owner := completion.shared_text('value'.to_owned())
 println(owner.get())
}
''', 'unknown method'),
    'arc_move_while_borrowed': ('''module main
import openaicompletion as completion
fn consume(owner completion.SharedText) { assert completion.shared_text_copy(&owner) == 'value' }
fn main() {
 owner := completion.shared_text('value'.to_owned())
 borrowed := &owner
 consume(owner)
 println(completion.shared_text_copy(borrowed))
}
''', 'because it is borrowed'),
}

positive_path = OUT / 'arc_borrow_clone_positive.v'
positive_path.write_text('''module main
import openaicompletion as completion
fn consume(owner completion.SharedText) { assert completion.shared_text_copy(&owner) == 'value' }
fn main() {
 owner := completion.shared_text('value'.to_owned())
 borrowed := &owner
 retained := owner.clone()
 assert completion.shared_text_copy(borrowed) == 'value'
 assert owner.strong_count() == 2
 consume(retained)
 assert completion.shared_text_copy(borrowed) == 'value'
 assert borrowed.strong_count() == 1
}
''')
positive_command = [COMPILER, *[flag for flag in FLAGS if flag != '-check'], '-path',
                    f'{ROOT}|@vlib|@vmodules', '-o', str(OUT / positive_path.stem), str(positive_path)]
positive_compile = subprocess.run(positive_command, cwd=ROOT, text=True, capture_output=True)
(OUT / 'arc_borrow_clone_positive.log').write_text(positive_compile.stdout + positive_compile.stderr)
assert positive_compile.returncode == 0, positive_compile.stdout + positive_compile.stderr
positive_run = subprocess.run([str(OUT / positive_path.stem)], cwd=ROOT, text=True, capture_output=True)
assert positive_run.returncode == 0, positive_run.stdout + positive_run.stderr
print('openaicompletion ownership: borrowed read and explicit Arc clone: passed')

results = []
for name, (source, expected) in CASES.items():
    path = OUT / f'{name}.v'
    path.write_text(source)
    command = [COMPILER, *FLAGS, '-path', f'{ROOT}|@vlib|@vmodules', '-o', str(OUT / name), str(path)]
    run = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    output = run.stdout + run.stderr
    (OUT / f'{name}.log').write_text(output)
    diagnostics = [{'file': Path(file).name, 'line': int(line), 'column': int(column), 'message': message}
                   for file, line, column, message in re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$', output, re.M)]
    assert run.returncode != 0 and diagnostics, (name, run.returncode, output)
    assert all(d['file'] == path.name for d in diagnostics), (name, output)
    assert any(d['line'] == EXPECTED_LINES[name] and expected in d['message'] for d in diagnostics), (name, output)
    results.append({'case': name, 'exit_code': run.returncode, 'expected_diagnostic': expected,
                    'expected_line': EXPECTED_LINES[name], 'passed': True, 'diagnostics': diagnostics})
    print(f'openaicompletion ownership: {name}: rejected as expected')
compiler_path = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler_path.read_bytes()).hexdigest()
toolchain = json.loads((ROOT / 'docs/ranks_44_46_48_toolchain.json').read_text())
assert binary_hash == toolchain['ownership_compiler_binary_sha256'], 'Compiler differs from the validated ownership toolchain'
record = {'module': 'openaicompletion', 'mode': '-ownership',
          'compiler_commit': toolchain['commit'],
          'compiler_sha256': binary_hash,
          'flags': FLAGS,
          'positive': {'fixture': positive_path.name, 'compiled': True, 'executed': True,
                       'assertions': ['borrowed read remains valid', 'clone retains allocation',
                                      'consumed clone releases exactly one owner']},
          'additional_positive': 'scripts/test_openaicompletion.sh and examples/openaicompletion',
          'borrow_api': 'Direct &SharedText; nested raw Arc getters are intentionally not exposed because current V does not reject move-while-borrow-live through those methods.',
          'negative_compile_checks': results}
(ROOT / 'docs' / 'open_ai_completion_ownership_validation.json').write_text(json.dumps(record, indent=2) + '\n')
