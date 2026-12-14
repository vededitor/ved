#!/usr/bin/env python3
"""Verify intended ownership errors and persist reproducible fixture evidence."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess


ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'visual_test_runner' / 'ownership'
FIXTURES = ROOT / 'modules/application/visualtestrunner' / 'ownership_fixtures'
REPORT = validation_output(ROOT, 'visual_test_runner_ownership_validation.json')
COMPILER = os.environ.get('V_COMPILER', os.environ.get('V', 'v'))
TMP = Path(os.environ.get('TMPDIR', str(ROOT / 'build' / 'tmp')))
TMP.mkdir(parents=True, exist_ok=True)
BUILD.mkdir(parents=True, exist_ok=True)
ENV = {**os.environ, 'TMPDIR': str(TMP), 'NO_COLOR': '1'}
FLAGS = [
    '-ownership', '-W', '-gc', 'none', '-cc', 'gcc', '-nocache',
    '-no-parallel', '-enable-globals', '-no-skip-unused',
    '-path', str(ROOT) + '|@vlib|@vmodules',
]
BAD = re.compile(
    r'AddressSanitizer|runtime error:|double.{0,20}free|use.after.free', re.I
)
ANSI = re.compile(r'\x1b\[[0-?]*[ -/]*[@-~]')
ERROR = re.compile(
    r'^(?P<file>.+?):(?P<line>\d+):(?P<column>\d+): error:\s*(?P<message>.*)$'
)
MARKER = re.compile(r'// expected-error:\s*(.+)$')


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(command):
    return subprocess.run(
        command, cwd=ROOT, env=ENV, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
    )


def fixture(name):
    source = FIXTURES / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    return source, target


def compile_fixture(name):
    source, target = fixture(name)
    binary = BUILD / name
    result = run([COMPILER, *FLAGS, '-o', str(binary), str(target)])
    log = BUILD / (name + '_build.log')
    log.write_text(result.stdout)
    return source, target, binary, result, log


def positive_control():
    source, target, binary, compiled, build_log = compile_fixture('positive')
    require(compiled.returncode == 0, compiled.stdout)
    executed = run([str(binary)])
    log = BUILD / 'positive.log'
    log.write_text(executed.stdout)
    require(
        executed.returncode == 0 and not BAD.search(executed.stdout),
        executed.stdout,
    )
    print('positive: compiled and ran', flush=True)
    return {
        'fixture': str(source.relative_to(ROOT)),
        'source_sha256': sha256(source),
        'compiled': True,
        'compile_exit_code': compiled.returncode,
        'executed': True,
        'exit_code': executed.returncode,
        'output': executed.stdout.strip(),
        'binary_sha256': sha256(binary),
        'build_log': str(build_log.relative_to(ROOT)),
        'build_log_sha256': sha256(build_log),
        'log': str(log.relative_to(ROOT)),
        'log_sha256': sha256(log),
    }


def negative_control(name):
    source, target, _, compiled, log = compile_fixture(name)
    expected = {}
    for line, text in enumerate(source.read_text().splitlines(), 1):
        if marker := MARKER.search(text):
            expected[line] = marker.group(1)
            re.compile(marker.group(1))
    require(expected, name + ': no intended-error marker')
    output = ANSI.sub('', compiled.stdout)
    require(compiled.returncode != 0, name + ': ownership misuse was accepted')
    require('C compilation failed' not in output, name + '\n' + output)
    errors = []
    observed_lines = set()
    for text in output.splitlines():
        if not re.search(r'(?:^|:\s+)error:', text):
            continue
        diagnostic = ERROR.fullmatch(text)
        require(diagnostic is not None, name + ': unlocated error\n' + output)
        location = Path(diagnostic['file'])
        if not location.is_absolute():
            location = repo_path(ROOT, location)
        line = int(diagnostic['line'])
        message = diagnostic['message']
        require(
            location.resolve() == target.resolve()
            and line in expected
            and re.fullmatch(expected[line], message) is not None,
            name + ': error outside its intended fixture, line or diagnostic\n' + output,
        )
        observed_lines.add(line)
        errors.append({
            'fixture': str(source.relative_to(ROOT)),
            'line': line,
            'column': int(diagnostic['column']),
            'message': message,
        })
    require(errors and observed_lines == set(expected), name + '\n' + output)
    print(name + ': intended ownership rejection verified', flush=True)
    return {
        'fixture': str(source.relative_to(ROOT)),
        'source_sha256': sha256(source),
        'expected_errors': [
            {'line': line, 'diagnostic': pattern}
            for line, pattern in expected.items()
        ],
        'diagnostics': errors,
        'verified': True,
        'exit_code': compiled.returncode,
        'build_log': str(log.relative_to(ROOT)),
        'build_log_sha256': sha256(log),
    }


def main():
    executable = shutil.which(COMPILER)
    require(executable is not None, 'V compiler not found: ' + COMPILER)
    compiler_path = Path(executable).resolve()
    version = run([COMPILER, '-version'])
    require(version.returncode == 0, version.stdout)
    revision = run(['git', '-C', str(compiler_path.parent), 'rev-parse', 'HEAD'])
    report = {
        'module': 'visualtestrunner',
        'compiler': str(compiler_path),
        'compiler_version': version.stdout.strip(),
        'compiler_binary_sha256': sha256(compiler_path),
        'flags': FLAGS,
        'positive_control': positive_control(),
        'negative_fixtures': [
            negative_control(name) for name in [
                'image_move', 'builder_once', 'window_once', 'prompt_once', 'task_move',
            ]
        ],
        'passed': True,
    }
    if revision.returncode == 0:
        report['compiler_source_commit'] = revision.stdout.strip()
    REPORT.write_text(json.dumps(report, indent=2) + '\n')
    print(str(REPORT.relative_to(ROOT)) + ': evidence saved', flush=True)


if __name__ == '__main__':
    main()
