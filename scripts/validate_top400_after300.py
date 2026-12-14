#!/usr/bin/env python3
"""Build every after-300 declaration, run behavior suites and ownership rejections."""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time
from audit_top400_after300 import audit

ROOT = Path(__file__).resolve().parents[1]
FLAGS = ['-ownership', '-cc', 'gcc', '-gc', 'none', '-no-parallel', '-W', '-no-skip-unused']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', default=[])
    parser.add_argument('--sanitizers', action='store_true')
    parser.add_argument('--output', type=Path, default=ROOT / 'build/top400_after300_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    build = ROOT / 'build/top400_after300'
    build.mkdir(parents=True, exist_ok=True)
    (ROOT / 'build/tmp').mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env['TMPDIR'] = str(ROOT / 'build/tmp')
    env['ASAN_OPTIONS'] = 'detect_leaks=0'
    env['UBSAN_OPTIONS'] = 'halt_on_error=1:print_stacktrace=1'
    # These checks use the explicit flags below, without ambient compiler flags.
    for name in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS']:
        env[name] = ''
    configured = env.get('V_COMPILER')
    if not configured:
        subprocess.run(['bash', 'scripts/update_v.sh'], env=env, check=True)
        configured = str(ROOT / 'build/toolchain/v/v')
    compiler = Path(configured).resolve()
    version = subprocess.check_output([str(compiler), '-version'], text=True, env=env).strip()
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    source_audit = audit(args.source_root.resolve(), set(args.module))
    rows = source_audit['modules']
    report = dict(status='in_progress', source_revision=source_audit['source_revision'],
                  validator_sha256=hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
                  compiler=dict(version=version, revision=revision, upstream_modified=False,
                      executable_sha256=hashlib.sha256(compiler.read_bytes()).hexdigest(),
                      ownership_executable_sha256=hashlib.sha256((compiler.parent / 'v_ownership').read_bytes()).hexdigest()),
                  normalized_environment={name: env[name] for name in
                      ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']},
                  flags=FLAGS, source_audit=source_audit, modules=[], fingerprints={})
    started = time.monotonic()

    def fingerprints(module):
        return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
                for path in sorted((repo_path(ROOT, module)).rglob('*')) if path.is_file()}

    def local_dependencies(module):
        pending, found = [module], set()
        while pending:
            name = pending.pop()
            if name in found:
                continue
            found.add(name)
            for source in (repo_path(ROOT, name)).glob('*.v'):
                for imported in re.findall(r'^import ([a-zA-Z_][\w.]*)', source.read_text(), re.M):
                    candidate = imported.replace('.', '/')
                    if (repo_path(ROOT, candidate)).is_dir():
                        pending.append(candidate)
        return sorted(found)

    def save():
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label, reject=False):
        print(label, flush=True)
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        if not reject and result.returncode != 0:
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, exit_code=result.returncode, output=output[-6000:])
            save()
            raise RuntimeError(label + '\n' + output[-6000:])
        return result.returncode, output

    for source_row in rows:
        module = source_row['module']
        current = fingerprints(module)
        dependencies = {name: fingerprints(name) for name in local_dependencies(module) if name != module}
        result = dict(source_row, production_compile='pending', tests=[], ownership_rejections=[],
                      local_dependency_fingerprints=dependencies)
        report['modules'].append(result)
        library = build / (module + '.so')
        run([str(compiler), *FLAGS, '-shared', '-o', str(library), repo_path(ROOT, module).as_posix()], module + '_production')
        library.unlink()
        result['production_compile'] = 'passed'
        for test in sorted((repo_path(ROOT, module)).glob('*_test.v')):
            label = module + '_' + test.stem
            executable = build / label
            run([str(compiler), *FLAGS, '-o', str(executable), str(test)], label + '_compile')
            run([str(executable)], label + '_run')
            executable.unlink()
            test_result = dict(file=str(test.relative_to(ROOT)),
                               behavior_groups=len(re.findall(r'^fn test_\w+\(', test.read_text(), re.M)),
                               compile='passed', run='passed')
            if args.sanitizers:
                sanitized = build / (label + '_sanitized')
                run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                     '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized), str(test)], label + '_sanitizers_compile')
                run([str(sanitized)], label + '_sanitizers_run')
                sanitized.unlink()
                test_result['asan_ubsan'] = 'passed'
            result['tests'].append(test_result)
        for fixture in sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt')):
            label = module + '_' + fixture.name.removesuffix('.v.txt')
            code = fixture.read_text()
            marked = [(n, line.split('expected:', 1)[1].strip())
                      for n, line in enumerate(code.splitlines(), 1) if 'expected:' in line]
            assert len(marked) == 1, (fixture, 'one expected diagnostic marker is required')
            expected_line, expected = marked[0]
            target = build / (label + '.v')
            target.write_text(code)
            exit_code, output = run([str(compiler), *FLAGS, '-o', str(build / label), str(target)], label, reject=True)
            diagnostic = 'use of moved value' if 'moved' in expected else 'local storage'
            clean_output = re.sub(r'\x1b\[[0-9;]*m', '', output)
            filenames = [str(target), str(target.relative_to(ROOT))]
            header = re.search(r'^(?:' + '|'.join(re.escape(name) for name in filenames)
                               + rf'):{expected_line}:\d+: error: [^\n]*'
                               + re.escape(diagnostic) + r'[^\n]*$', clean_output, re.M)
            if exit_code == 0 or header is None:
                report['status'] = 'failed'
                report['failure'] = dict(fixture=str(fixture), exit_code=exit_code, output=output)
                save()
                raise RuntimeError('Ownership fixture failed: ' + str(fixture) + '\n' + output)
            result['ownership_rejections'].append(dict(fixture=str(fixture.relative_to(ROOT)),
                line=expected_line, diagnostic=header.group(0), passed=True))
        result['behavior_groups'] = sum(t['behavior_groups'] for t in result['tests'])
        after = fingerprints(module)
        assert current == after, (module, 'source files changed during validation')
        assert dependencies == {name: fingerprints(name) for name in dependencies}, (module, 'dependencies changed during validation')
        report['fingerprints'].update(after)
        save()

    if not args.module:
        example = ROOT / 'examples/top400_after300/main.v'
        executable = build / 'combined'
        run([str(compiler), *FLAGS, '-o', str(executable), str(example)], 'combined_compile')
        run([str(executable)], 'combined_run')
        executable.unlink()
        report['combined'] = dict(file=str(example.relative_to(ROOT)), compile='passed', run='passed')
        if args.sanitizers:
            sanitized = build / 'combined_sanitized'
            run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                 '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized), str(example)], 'combined_sanitizers_compile')
            run([str(sanitized)], 'combined_sanitizers_run')
            sanitized.unlink()
            report['combined']['asan_ubsan'] = 'passed'
    report['status'] = 'passed'
    report['behavior_groups'] = sum(row['behavior_groups'] for row in report['modules'])
    report['ownership_rejections'] = sum(len(row['ownership_rejections']) for row in report['modules'])
    report['sanitizers'] = dict(enabled=args.sanitizers, leak_detection=False)
    assert report['validator_sha256'] == hashlib.sha256(Path(__file__).read_bytes()).hexdigest(), 'validator changed during the run'
    assert report['compiler']['executable_sha256'] == hashlib.sha256(compiler.read_bytes()).hexdigest(), 'compiler changed during the run'
    assert report['compiler']['ownership_executable_sha256'] == hashlib.sha256((compiler.parent / 'v_ownership').read_bytes()).hexdigest(), 'ownership compiler changed during the run'
    report['elapsed_seconds'] = round(time.monotonic() - started, 3)
    save()
    print(json.dumps({k: report[k] for k in ['status', 'behavior_groups', 'ownership_rejections', 'elapsed_seconds']}, indent=2))


if __name__ == '__main__':
    main()
