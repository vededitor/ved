#!/usr/bin/env python3
"""Compile real projectcore move/borrow failures and execute owned lifecycle probes."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/project_core/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = BUILD / 'tmp'
TMP.mkdir(exist_ok=True)
ENV = {**os.environ, 'TMPDIR': str(TMP)}
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe',
         '-enable-globals', '-nocache', '-no-parallel',
         '-path', str(ROOT) + '|@vlib|@vmodules']

def invoke(arguments, log):
    result = subprocess.run(arguments, cwd=ROOT, env=ENV, capture_output=True,
                            text=True, timeout=180)
    output = result.stdout + result.stderr
    (BUILD / log).write_text(output)
    return result, output

negative = []
for name, diagnostic in {
    'native_move': 'use of moved value',
    'guard_move': 'use of moved value',
    'project_move': 'use of moved value',
    'path_live_borrow': 'cannot move .*borrowed',
    'path_reassign_borrow': 'cannot assign to .*borrowed',
}.items():
    source = ROOT / 'modules/project/projectcore/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1)
                if 'expected ownership error' in text)
    result, output = invoke([COMPILER, *FLAGS, '-check', str(target)], name + '.log')
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert result.returncode != 0, (name, 'ownership misuse was accepted')
    assert errors and all(re.search(':' + str(line) + r':\d+: error: ' + diagnostic, item)
                          for item in errors), (name, output)
    negative.append({'fixture': str(source.relative_to(ROOT)), 'expected_line': line,
                     'expected_diagnostic': diagnostic, 'rejected': True,
                     'exit_code': result.returncode,
                     'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                     'log_sha256': hashlib.sha256(output.encode()).hexdigest()})
    print(name + ': correctly rejected', flush=True)

positive = []
for name, path in [('lifecycle', 'examples/project_core'),
                   ('continuations', 'examples/project_core/continuations')]:
    binary = BUILD / name
    result, output = invoke([COMPILER, *FLAGS, '-o', str(binary), path], name + '_build.log')
    assert result.returncode == 0, output
    result, output = invoke([str(binary)], name + '.log')
    assert result.returncode == 0, output
    assert not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
    positive.append({'fixture': path, 'compiled': True, 'executed': True,
                     'exit_code': result.returncode, 'output': output.strip()})
    print(output, end='', flush=True)

report = {'flags': FLAGS, 'negative_fixtures': negative, 'positive_controls': positive,
          'compiler_limitations': [
              'Borrowed service iteration and worker-held arrays required indexed borrowing and explicit continuation cleanup; final Host/Native counters verify the chosen implementation.',
              'Owned thread-result arrays trigger a clone-helper code-generation error in the pinned compiler; per-buffer workers use an owned completion channel instead.',
              'Missing native implementations remain explicit errors; injected fixtures exercise selected-file logic without claiming that GPUI, transport or stores are ported.'
          ]}
(validation_output(ROOT, 'project_core_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
