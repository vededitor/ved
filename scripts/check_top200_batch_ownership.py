#!/usr/bin/env python3
"""Check ownership diagnostics against real APIs in the ten-file top200 batch.

Run after scripts/update_v.sh; V_COMPILER defaults to the managed compiler.
Every negative must fail at its marked line with the requested ownership reason
and no unrelated errors. --positive-controls also checks the corrected variants.
No invalid fixture is executed and dependency placeholders are never invoked.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / 'tests/ownership/top200_batch_ownership'
BUILD = ROOT / 'build/top200_batch_ownership'
MODULES = ['golang', 'linewrapper', 'editreversal', 'typescriptlang', 'textline',
           'shellcommandparser', 'defaultcolors', 'acpmention', 'vscodeimport', 'formatprompt']
MOVE = r'use of moved value'
ESCAPE = r'cannot return (?:a )?reference to local storage|cannot return.*local (?:storage|variable|value)|does not live long enough|reference .*outlive'
CASES = [dict(name=f'{module}_move', module=module, diagnostic=MOVE) for module in MODULES]
CASES += [
    dict(name='linewrapper_fragment_escape', module='linewrapper', diagnostic=ESCAPE,
         positive_return='return linewrapper.text_fragment(fallback)'),
    dict(name='textline_cursor_escape', module='textline', diagnostic=ESCAPE,
         positive_return='return fallback.cursor()'),
    dict(name='acpmention_path_escape', module='acpmention', diagnostic=ESCAPE,
         positive_return="return fallback.abs_path() or { panic('missing path') }"),
]
ANSI = re.compile(r'\x1b\[[0-9;]*[a-zA-Z]')
ERROR = re.compile(r'^(.+?\.v):(\d+):(\d+): error: (.+)$', re.M)


def invoke(command: list[str], env: dict[str, str], timeout: int) -> tuple[int, str, bool]:
    try:
        run = subprocess.run(command, cwd=ROOT, env=env, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             timeout=timeout)
        return run.returncode, ANSI.sub('', run.stdout), False
    except subprocess.TimeoutExpired as error:
        output = error.stdout or ''
        if isinstance(output, bytes):
            output = output.decode(errors='replace')
        return 124, ANSI.sub('', output), True


def module_fingerprint(module: str) -> str:
    digest = hashlib.sha256()
    for path in sorted((repo_path(ROOT, module)).glob('*.v')):
        if path.name.endswith('_test.v'):
            continue
        digest.update(path.name.encode() + b'\0' + path.read_bytes() + b'\0')
    return digest.hexdigest()


def run(selected: list[str], positive_controls: bool, timeout: int) -> dict:
    BUILD.mkdir(parents=True, exist_ok=True)
    (ROOT / 'build/tmp').mkdir(parents=True, exist_ok=True)
    compiler = os.environ.get('V_COMPILER', str(ROOT / 'build/toolchain/v/v'))
    env = dict(os.environ, TMPDIR=str(ROOT / 'build/tmp'), NO_COLOR='1')
    flags = ['-ownership', '-W', '-gc', 'none', '-no-parallel', '-check',
             '-path', f'{ROOT}|@vlib|@vmodules']
    version = subprocess.check_output([compiler, '-version'], cwd=ROOT, env=env, text=True).strip()
    source_dir = Path(compiler).resolve().parent
    revision_run = subprocess.run(['git', '-C', str(source_dir), 'rev-parse', 'HEAD'],
                                  text=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    results = []
    for case in CASES:
        if case['module'] not in selected:
            continue
        fixture = FIXTURES / (case['name'] + '.v.txt')
        source = fixture.read_text()
        lines = source.splitlines()
        rejected = [index for index, line in enumerate(lines, 1) if '// rejected here' in line]
        assert len(rejected) == 1, f'{fixture}: expected exactly one rejected-line marker'
        expected_line = rejected[0]
        path = BUILD / (case['name'] + '.v')
        path.write_text(source)
        result = dict(case=case['name'], module=case['module'], fixture=str(fixture.relative_to(ROOT)),
                      source_sha256=hashlib.sha256(source.encode()).hexdigest(),
                      module_sha256=module_fingerprint(case['module']),
                      expected_line=expected_line, expected_diagnostic=case['diagnostic'])
        if positive_controls:
            positive_lines = list(lines)
            positive_lines[expected_line - 1] = '    ' + case.get('positive_return', '')
            positive = BUILD / (case['name'] + '_positive.v')
            positive.write_text('\n'.join(positive_lines) + '\n')
            code, output, timed_out = invoke([compiler, *flags, str(positive)], env, timeout)
            (BUILD / (case['name'] + '_positive.log')).write_text(output)
            result['positive_control_exit_code'] = code
            if code != 0:
                result.update(passed=False, status='positive_control_timeout' if timed_out else 'positive_control_failed')
                results.append(result)
                print(f"{case['name']}: FAILED positive control\n{output}", flush=True)
                continue
        code, output, timed_out = invoke([compiler, *flags, str(path)], env, timeout)
        (BUILD / (case['name'] + '.log')).write_text(output)
        errors = ERROR.findall(output)
        expected = [error for error in errors if Path(error[0]).name == path.name
                    and int(error[1]) == expected_line and re.search(case['diagnostic'], error[3])]
        passed = code != 0 and bool(expected) and all(error in expected for error in errors) and not timed_out
        result.update(passed=passed, exit_code=code, diagnostics=[dict(file=e[0], line=int(e[1]), message=e[3]) for e in errors],
                      status='passed' if passed else ('timeout' if timed_out else 'unexpected_acceptance' if code == 0 else 'diagnostic_mismatch'))
        results.append(result)
        print(f"{case['name']}: {'passed' if passed else 'FAILED ' + result['status']}", flush=True)
        if not passed:
            print(output, flush=True)
    all_passed = bool(results) and all(result['passed'] for result in results)
    revision = revision_run.stdout.strip() if revision_run.returncode == 0 else None
    report_path = BUILD / 'validation.json'
    previous = json.loads(report_path.read_text()) if report_path.exists() else {}
    combined = {}
    if previous.get('compiler_version') == version and previous.get('compiler_source_revision') == revision and previous.get('flags') == flags:
        for result in previous.get('batch_results', previous.get('results', [])):
            fixture = FIXTURES / (result['case'] + '.v.txt')
            if fixture.exists() and result['source_sha256'] == hashlib.sha256(fixture.read_bytes()).hexdigest() and result['module_sha256'] == module_fingerprint(result['module']):
                combined[result['case']] = result
    retained = sorted(combined)
    for result in results:
        combined[result['case']] = result
    batch_results = [combined[case['name']] for case in CASES if case['name'] in combined]
    report = dict(compiler=compiler, compiler_version=version,
                  compiler_source_revision=revision, flags=flags,
                  selected_modules=selected, positive_controls=positive_controls,
                  results=results, all_selected_passed=all_passed,
                  retained_current_results=retained, batch_results=batch_results,
                  complete_batch=len(batch_results) == len(CASES) and all(result['passed'] for result in batch_results))
    report_path.write_text(json.dumps(report, indent=2) + '\n')
    print(f'Results: {report_path.relative_to(ROOT)}', flush=True)
    return report


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--modules', choices=MODULES, nargs='+', default=MODULES,
                        help='Check only these modules while another port is still being finished.')
    parser.add_argument('--positive-controls', action='store_true',
                        help='Also compile a corrected variant before each negative fixture.')
    parser.add_argument('--timeout', type=int, default=180, help='Seconds allowed per compiler check.')
    args = parser.parse_args()
    report = run(list(dict.fromkeys(args.modules)), args.positive_controls, args.timeout)
    return 0 if report['all_selected_passed'] else 1


if __name__ == '__main__':
    sys.exit(main())
