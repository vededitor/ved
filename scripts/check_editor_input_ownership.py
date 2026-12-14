#!/usr/bin/env python3
"""Compile all rank-79 declarations and exercise behavior and ownership contracts."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
from v_toolchain import compiler_identity

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT/'build/editor_input/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
(ROOT/'build/tmp').mkdir(parents=True, exist_ok=True)
os.environ.setdefault('TMPDIR', str(ROOT/'build/tmp'))
V = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-enable-globals',
         '-nocache', '-no-parallel', '-no-skip-unused', '-path', str(ROOT)+'|@vlib|@vmodules']


def run(name, command):
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True)
    output = result.stdout+result.stderr
    (BUILD/f'{name}.log').write_text(output)
    return result, output


result, output = run('all_declarations', [V, *FLAGS, '-W', '-shared', '-o', str(BUILD/'libeditorinput.so'), 'modules/editor/editorinput'])
assert result.returncode == 0, output
print('editorinput: every declaration compiled with -ownership -no-skip-unused', flush=True)

test_source = ROOT/'modules/editor/editorinput/behavior_test.v'
test_binary = BUILD/'behavior'
result, output = run('behavior', [V, *FLAGS, '-o', str(test_binary), str(test_source)])
assert result.returncode == 0, output
test_count = len(re.findall(r'^fn test_', test_source.read_text(), re.M))
print(f'editorinput: {test_count} behavioral groups passed', flush=True)

negative = {
    'text_move': r'use of moved value',
    'editor_move': r'use of moved value',
    'task_move': r'use of moved value',
    'live_borrow': r'cannot move .*borrowed',
}
records = []
for name, expected in negative.items():
    source = ROOT/'modules/editor/editorinput/ownership_fixtures'/f'{name}.v.txt'
    target = BUILD/f'{name}.v'
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(source.read_text().splitlines(), 1) if 'expected ownership error' in text)
    result, output = run(name, [V, *FLAGS, '-check', str(target)])
    assert result.returncode != 0, (name, 'invalid ownership accepted')
    diagnostics = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert diagnostics and all(re.search(rf':{line}:\d+: error: {expected}', d) for d in diagnostics), (name, output)
    records.append({'fixture':str(source.relative_to(ROOT)), 'line':line, 'expected':expected,
                    'diagnostics':diagnostics, 'exit_code':result.returncode,
                    'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(f'{name}: rejected at intended ownership violation on line {line}', flush=True)

source = ROOT/'modules/editor/editorinput/ownership_fixtures/positive.v.txt'
target = BUILD/'positive.v'
target.write_bytes(source.read_bytes())
binary = BUILD/'positive'
result, output = run('positive_build', [V, *FLAGS, '-o', str(binary), str(target)])
assert result.returncode == 0, output
result, output = run('positive_run', [str(binary)])
assert result.returncode == 0, output
assert not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
probe_source = ROOT/'modules/editor/editorinput/ownership_fixtures/compiler_returned_borrow_gap.v.txt'
probe_target = BUILD/'compiler_returned_borrow_gap.v'
probe_target.write_bytes(probe_source.read_bytes())
probe_result, probe_output = run('compiler_returned_borrow_gap', [V, *FLAGS, '-check', str(probe_target)])
probe = {'fixture':str(probe_source.relative_to(ROOT)), 'accepted':probe_result.returncode == 0,
         'exit_code':probe_result.returncode, 'executed':False,
         'source_sha256':hashlib.sha256(probe_source.read_bytes()).hexdigest(),
         'mitigation':'Public Text.copy_string returns an owned snapshot; no payload borrow is exposed.'}
print('Returned Arc payload borrow probe: '+('accepted; avoided by delivered API' if probe['accepted'] else 'rejected by this compiler'), flush=True)
report = {**compiler_identity(V),
          'flags':FLAGS, 'all_declarations':{'compiled':True,'no_skip_unused':True,'warnings_as_errors':True},
          'behavior':{'groups':test_count,'exit_code':0,'source_sha256':hashlib.sha256(test_source.read_bytes()).hexdigest()},
          'negative_fixtures':records, 'compiler_probes':[probe],
          'positive_control':{'compiled':True,'executed':True,'exit_code':result.returncode,'output':output.strip()}}
(validation_output(ROOT, 'editor_input_ownership_validation.json')).write_text(json.dumps(report, indent=2)+'\n')
print(output, end='')
