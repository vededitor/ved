#!/usr/bin/env python3
"""Verify real move and borrow rejection at the sandbox public API."""
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
COMPILER = os.environ['V_COMPILER']
OUT = ROOT / 'build' / 'sandbox' / 'ownership'
OUT.mkdir(parents=True, exist_ok=True)
TEMP = ROOT / 'build' / 'tmp'
TEMP.mkdir(parents=True, exist_ok=True)
ENV = dict(os.environ, TMPDIR=str(TEMP))
RESULTS = []
FLAGS = ['-ownership', '-W', '-enable-globals', '-nocache', '-no-parallel',
         '-path', '@vlib|@vmodules|' + str(ROOT)]

for fixture in sorted((ROOT / 'modules/sandbox/sandbox' / 'ownership_fixtures').glob('*.v.txt')):
    name = fixture.name.removesuffix('.v.txt')
    source = OUT / (name + '.v')
    source.write_text(fixture.read_text())
    positive = name == 'positive'
    binary = OUT / name
    command = [COMPILER, *FLAGS]
    if positive:
        command += ['-gc', 'none', '-cc', 'gcc', '-o', str(binary)]
    else:
        command += ['-check']
    command.append(str(source))
    result = subprocess.run(command, cwd=ROOT, env=ENV, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    log = OUT / (name + '.log')
    log.write_text(result.stdout)
    if positive:
        assert result.returncode == 0, result.stdout
        executed = subprocess.run([str(binary)], cwd=ROOT, env=ENV, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        (OUT / (name + '.run.log')).write_text(executed.stdout)
        assert executed.returncode == 0, executed.stdout
        assert not re.search(r'double[^\n]*free|AddressSanitizer|runtime error:',
                             executed.stdout, re.I), executed.stdout
        outcome = 'compiled_and_ran'
    else:
        assert result.returncode != 0, f'{name}: invalid ownership was accepted'
        expected = (r'(use|usage) of moved|has been moved|was moved'
                    if name.endswith('_move') else
                    r'cannot return.*(local|borrow|reference)|outlive|escap.*(local|borrow)')
        assert re.search(expected, result.stdout, re.I), result.stdout
        outcome = 'rejected_with_expected_ownership_diagnostic'
    RESULTS.append({'fixture': name, 'outcome': outcome})
    print(name + ': ' + outcome)

(OUT / 'results.json').write_text(json.dumps(RESULTS, indent=2) + '\n')
