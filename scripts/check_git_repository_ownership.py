#!/usr/bin/env python3
"""Compile and run rank-33 behavior/lifetime checks and reject real ownership misuse."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/git_repository/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
tmp = ROOT / 'build/tmp'
tmp.mkdir(parents=True, exist_ok=True)
env = dict(os.environ)
env.setdefault('TMPDIR', str(tmp))
compiler = env.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe',
         '-enable-globals', '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']

def run_compile(source, target, check_only=False):
    command = [compiler, *flags]
    command += ['-check'] if check_only else ['-o', str(target)]
    command += [str(source)]
    result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True)
    return result, result.stdout + result.stderr


source = ROOT / 'modules/git/gitrepository/ownership_fixtures/positive.v.txt'
target = BUILD / 'positive.v'
target.write_bytes(source.read_bytes())
binary = BUILD / 'positive'
result, output = run_compile(target, binary)
(BUILD / 'positive_build.log').write_text(output)
assert result.returncode == 0, output
result = subprocess.run([str(binary)], cwd=ROOT, env=env, capture_output=True, text=True)
output = result.stdout + result.stderr
(BUILD / 'positive.log').write_text(output)
assert result.returncode == 0, output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I), output
positive = {'compiled': True, 'executed': True, 'exit_code': result.returncode,
            'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(), 'output': output.strip()}
print(output, end='')

negative = []
for name in ['host_move', 'path_move', 'command_move', 'git_binary_move',
             'commit_request_move', 'askpass_move', 'path_snapshot_move',
             'path_cursor_borrow', 'host_live_borrow']:
    source = ROOT / 'modules/git/gitrepository/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    expected_line = next(index for index, line in enumerate(target.read_text().splitlines(), 1)
                         if 'expected ownership error' in line)
    diagnostic = r'cannot move .*borrowed' if name in ['path_cursor_borrow', 'host_live_borrow'] else 'use of moved value'
    result, output = run_compile(target, BUILD / name, True)
    (BUILD / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert result.returncode != 0 and errors, (name, 'invalid program compiled', output)
    assert all(re.search(':' + str(expected_line) + r':\d+: error: ' + diagnostic, line)
               for line in errors), (name, output)
    negative.append({'fixture': str(source.relative_to(ROOT)), 'rejected': True,
                     'expected_line': expected_line, 'expected_diagnostic': diagnostic,
                     'exit_code': result.returncode,
                     'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                     'log_sha256': hashlib.sha256(output.encode()).hexdigest()})
    print(name + ': correctly rejected')

gaps = []
for name in ['path_borrow_gap']:
    source = ROOT / 'modules/git/gitrepository/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    result, output = run_compile(target, BUILD / name, True)
    (BUILD / (name + '.log')).write_text(output)
    if result.returncode == 0:
        status = 'accepted_compiler_gap'
    else:
        assert re.search(r'error: cannot move .*borrowed|error:.*lifetime', output), output
        status = 'rejected_by_compiler'
    gaps.append({'fixture': str(source.relative_to(ROOT)), 'status': status,
                 'exit_code': result.returncode, 'executed': False,
                 'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                 'log_sha256': hashlib.sha256(output.encode()).hexdigest(),
                 'public_api': 'RepoPath.deref returns an owned immutable snapshot; as_ref returns an owning Arc clone.'})
    print(name + ': ' + status + ' (compile-only rejected API design)')

(validation_output(ROOT, 'git_repository_ownership_validation.json')).write_text(json.dumps({
    'flags': flags, 'positive_control': positive, 'negative_fixtures': negative,
    'compiler_reference_probes': gaps,
    'scope': 'Actual translated data/handles, exact Arc/native release counts, batched object reads, '
             'Unicode/relative-path parsing, dynamic GitRepository dispatch and native command decisions.'
}, indent=2) + '\n')
