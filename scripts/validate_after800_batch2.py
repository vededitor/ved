#!/usr/bin/env python3
"""Build twenty selected ports, run behavior suites and exact ownership rejections."""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
FLAGS = ['-ownership', '-nocache', '-b', 'c', '-cc', 'gcc', '-gc', 'none', '-no-parallel', '-W', '-no-skip-unused']
SANITIZER_FLAGS = ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer -fno-pie',
                   '-ldflags', '-fsanitize=address,undefined -no-pie']
NORMALIZED_EMPTY = ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                    'VTEST_SHOW_ASSERTS', 'V_CHECK_INSTANCES_IN_BUILD',
                    'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def save_report(path, report):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent,
                                         prefix=path.name + '.', suffix='.tmp', delete=False) as output:
            temporary = Path(output.name)
            output.write(json.dumps(report, indent=2) + '\n')
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def selection_identity():
    manifest = json.loads((ROOT / 'translations/reports/after800_batch2_selection.json').read_text())
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 20
    identity = {key: manifest[key] for key in (
        'source_revision', 'selection_baseline', 'requested_source_count',
        'selected_source_count', 'minimum_rank', 'maximum_rank')}
    identity['modules'] = [dict(
        {key: row[key] for key in ('rank', 'module', 'source_path', 'source_blob',
                                  'source_bytes', 'source_lines', 'translation_map')},
        ranking_file=row.get('ranking_file', manifest.get('ranking_file', 'top1000.txt')))
        for row in manifest['modules']]
    return identity


def validate(args, report):
    if not __debug__:
        raise RuntimeError('Validation requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    build = ROOT / 'build/after800_batch2' / ('_'.join(sorted(args.module)) if args.module else 'all')
    build.mkdir(parents=True, exist_ok=True)
    (ROOT / 'build/tmp').mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env['TMPDIR'] = str(build / 'tmp')
    Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)
    env['VTMP'] = env['TMPDIR']
    env['VMODULES'] = str(ROOT / 'build/vmodules')
    Path(env['VMODULES']).mkdir(parents=True, exist_ok=True)
    env['VJOBS'] = '2'
    env['ASAN_OPTIONS'] = 'detect_leaks=0'
    env['UBSAN_OPTIONS'] = 'halt_on_error=1:print_stacktrace=1'
    env['V_SKIP_VVMRC'] = '1'
    # These checks use the explicit flags below, without ambient compiler flags.
    for name in NORMALIZED_EMPTY:
        env[name] = ''
    configured = env.get('V_COMPILER')
    if not configured:
        raise SystemExit('Refresh the unmodified upstream compiler with scripts/update_v.sh, then set V_COMPILER to its absolute path. Validation never mutates a shared compiler.')
    compiler = Path(configured).resolve()
    if compiler != (ROOT / 'build/toolchain/v/v').resolve():
        raise SystemExit('Use the current managed compiler built by scripts/update_v.sh.')
    launcher_version = subprocess.check_output([str(compiler.parent / 'v'), '-version'], text=True, env=env).strip()
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    # update_v.sh builds this binary with -d ownership. Ask it to emit the
    # embedded source hash: @VHASH alone identifies the vc bootstrap, while
    # @VCURRENTHASH identifies the actual ownership-enabled compiler build.
    identity_source = build / 'compiler_identity.v'
    identity_program = build / 'compiler_identity'
    identity_source.write_text('module main\nfn main() { println(@VCURRENTHASH)\nprintln(@VHASH) }\n')
    subprocess.run([str(compiler), '-ownership', '-cc', 'gcc', '-gc', 'none',
                    '-o', str(identity_program), str(identity_source)], check=True, env=env)
    embedded_revision, bootstrap_revision = subprocess.check_output([str(identity_program)], text=True, env=env).splitlines()
    assert embedded_revision and revision.startswith(embedded_revision), 'ownership compiler was built from a different V revision'
    assert revision[:7] in launcher_version, 'launcher version does not identify current source'
    version = launcher_version
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    selection = selection_identity()
    selected = set(args.module) or {row['module'] for row in selection['modules']}
    assert selected <= {row['module'] for row in selection['modules']}, 'Unknown module selection'
    inputs = ['scripts/validate_after800_batch2.py',
              'scripts/audit_after800_batch2.py', 'scripts/source_inventory.py']
    manifest = json.loads((ROOT / 'translations/reports/after800_batch2_selection.json').read_text())
    inputs.extend(sorted({row.get('ranking_file', manifest.get('ranking_file', 'top1000.txt'))
                          for row in manifest['modules'] if row['module'] in selected}))
    inputs.extend(f'docs/{module}_translation.json' for module in sorted(selected))
    if not args.module:
        inputs.extend(['examples/after800_batch2/main.v'])
    input_fingerprints = {name: digest(repo_path(ROOT, name)) for name in inputs}
    from audit_after800_batch2 import audit
    source_audit = audit(args.source_root.resolve(), set(args.module))
    rows = source_audit['modules']
    report.update(status='in_progress', source_revision=source_audit['source_revision'],
                  validator_sha256=digest(__file__), execution_model='fresh_execution',
                  validation_input_fingerprints=input_fingerprints, selection_identity=selection,
                  compiler=dict(version=version, launcher_version=launcher_version, revision=revision, upstream_modified=False,
                      entrypoint=compiler.name, ownership_entrypoint=compiler.name,
                      ownership_checker='built_into_managed_compiler_by_update_v.sh',
                      embedded_revision=embedded_revision, bootstrap_revision=bootstrap_revision,
                      version_source='-version and compiled @VCURRENTHASH identity probe',
                      executable_sha256=hashlib.sha256(compiler.read_bytes()).hexdigest(),
                      ownership_executable_sha256=hashlib.sha256(compiler.read_bytes()).hexdigest()),
                  normalized_environment={name: env[name] for name in
                      [*NORMALIZED_EMPTY, 'V_SKIP_VVMRC', 'VJOBS', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']},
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

    # Snapshot every selected module and dependency before compilation, then
    # compare complete file sets again after the entire run.
    module_names = [row['module'] for row in rows]
    dependency_names = {name: local_dependencies(name) for name in module_names}
    all_names = sorted({name for names in dependency_names.values() for name in names})
    initial_sources = {name: fingerprints(name) for name in all_names}

    def save():
        save_report(args.output, report)

    save()

    def run(command, label, reject=False):
        report['phase'] = label
        save()
        print(label, flush=True)
        try:
            result = subprocess.run(command, cwd=ROOT, env=env, text=True, errors='replace',
                                    capture_output=True, timeout=900)
        except subprocess.TimeoutExpired as error:
            chunks = [chunk.decode(errors='replace') if isinstance(chunk, bytes) else chunk or ''
                      for chunk in (error.stdout, error.stderr)]
            output = ''.join(chunks)
            (build / (label + '.log')).write_text(output)
            report['failure'] = dict(label=label, command=command,
                                     timeout_seconds=error.timeout, output=output[-6000:])
            raise
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        # V can diagnose a second string release without returning a failing
        # process status. Such a run is not a successful ownership check.
        memory_diagnostic = re.search(
            r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)'
            r'|runtime error:|(?m:^.*: fn test_[^\n]*\n\s*assert )', output)
        if not reject and (result.returncode != 0 or memory_diagnostic):
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, exit_code=result.returncode,
                                     memory_diagnostic=memory_diagnostic.group(0) if memory_diagnostic else None,
                                     output=output[-6000:])
            save()
            raise RuntimeError(label + '\n' + output[-6000:])
        return result.returncode, output

    for source_row in rows:
        module = source_row['module']
        tests = sorted((repo_path(ROOT, module)).glob('*_test.v'))
        fixtures = sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt'))
        assert tests, (module, 'at least one behavior file is required')
        assert sum('positive' not in path.name for path in fixtures) >= 1, (module, 'at least one ownership rejection is required')
        assert any('positive' in path.name for path in fixtures), (module, 'an imported positive ownership control is required')
        current = initial_sources[module]
        dependencies = {name: initial_sources[name] for name in dependency_names[module] if name != module}
        result = dict(source_row, production_compile='pending', tests=[], ownership_rejections=[],
                      local_dependency_fingerprints=dependencies)
        report['modules'].append(result)
        library = build / (module + '.so')
        run([str(compiler), *FLAGS, '-shared', '-o', str(library), repo_path(ROOT, module).as_posix()], module + '_production')
        library.unlink()
        result['production_compile'] = 'passed'
        test_flags = FLAGS.copy()
        result['test_flags'] = test_flags
        for test in tests:
            label = module + '_' + test.stem
            executable = build / label
            run([str(compiler), *test_flags, '-o', str(executable), str(test)], label + '_compile')
            run([str(executable)], label + '_run')
            executable.unlink()
            test_result = dict(file=str(test.relative_to(ROOT)),
                               behavior_groups=len(re.findall(r'^fn test_\w+\(', test.read_text(), re.M)),
                               compile='passed', run='passed')
            assert test_result['behavior_groups'] > 0, (test, 'no behavior groups executed')
            if args.sanitizers:
                sanitized = build / (label + '_sanitized')
                run([str(compiler), *test_flags, *SANITIZER_FLAGS,
                     '-o', str(sanitized), str(test)], label + '_sanitizers_compile')
                run([str(sanitized)], label + '_sanitizers_run')
                sanitized.unlink()
                test_result['asan_ubsan'] = 'passed'
            result['tests'].append(test_result)
        for fixture in fixtures:
            label = module + '_' + fixture.name.removesuffix('.v.txt')
            code = fixture.read_text()
            target = build / (label + '.v')
            target.write_text(code)
            compile_target = target
            fixture_flags = test_flags
            if '// fixture-context: module' in code:
                fixture_directory = build / (label + '_module')
                if fixture_directory.exists():
                    shutil.rmtree(fixture_directory)
                fixture_directory.mkdir(exist_ok=True)
                for production in (repo_path(ROOT, module)).glob('*.v'):
                    if not production.name.endswith('_test.v'):
                        shutil.copyfile(production, fixture_directory / production.name)
                target = fixture_directory / 'case.v'
                target.write_text(code)
                compile_target = fixture_directory
                fixture_flags = [*test_flags, '-shared']
            executable = build / label
            if 'positive' in fixture.name:
                assert '// fixture-context: module' not in code, (fixture, 'positive control must import the public module')
                assert re.search(r'^import\s+' + re.escape(module) + r'(?:\s|$)', code, re.M), (fixture, 'positive control must import the public module')
                run([str(compiler), *test_flags, '-o', str(executable), str(target)], label + '_compile')
                run([str(executable)], label + '_run')
                executable.unlink()
                positive = dict(fixture=str(fixture.relative_to(ROOT)), passed=True)
                if args.sanitizers:
                    sanitized = build / (label + '_sanitized')
                    run([str(compiler), *test_flags, *SANITIZER_FLAGS,
                         '-o', str(sanitized), str(target)], label + '_sanitizers_compile')
                    run([str(sanitized)], label + '_sanitizers_run')
                    sanitized.unlink()
                    positive['asan_ubsan'] = 'passed'
                result.setdefault('ownership_positive_controls', []).append(positive)
                continue
            marked = [(n, line.split('expected:', 1)[1].strip())
                      for n, line in enumerate(code.splitlines(), 1) if 'expected:' in line]
            assert len(marked) == 1, (fixture, 'one expected diagnostic marker is required')
            expected_line, expected = marked[0]
            assert expected, (fixture, 'expected diagnostic marker must not be empty')
            exit_code, output = run([str(compiler), *fixture_flags, '-o', str(executable), str(compile_target)], label, reject=True)
            diagnostic = expected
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
        assert dependency_names[module] == local_dependencies(module), (module, 'dependency set changed during validation')
        assert dependencies == {name: fingerprints(name) for name in dependencies}, (module, 'dependencies changed during validation')
        report['fingerprints'].update(after)
        save()

    if not args.module:
        example = ROOT / 'examples/after800_batch2/main.v'
        executable = build / 'combined'
        run([str(compiler), *FLAGS, '-o', str(executable), str(example)], 'combined_compile')
        run([str(executable)], 'combined_run')
        executable.unlink()
        report['combined'] = dict(file=str(example.relative_to(ROOT)), compile='passed', run='passed')
        if args.sanitizers:
            sanitized = build / 'combined_sanitized'
            run([str(compiler), *FLAGS, *SANITIZER_FLAGS,
                 '-o', str(sanitized), str(example)], 'combined_sanitizers_compile')
            run([str(sanitized)], 'combined_sanitizers_run')
            sanitized.unlink()
            report['combined']['asan_ubsan'] = 'passed'
    report['phase'] = 'final_verification'
    report['behavior_groups'] = sum(row['behavior_groups'] for row in report['modules'])
    report['ownership_rejections'] = sum(len(row['ownership_rejections']) for row in report['modules'])
    report['ownership_positive_controls'] = sum(len(row.get('ownership_positive_controls', [])) for row in report['modules'])
    report['sanitizers'] = dict(enabled=args.sanitizers, leak_detection=False)
    save()
    assert selection == selection_identity(), 'source selection changed during validation'
    assert input_fingerprints == {name: digest(repo_path(ROOT, name)) for name in inputs}, 'validation inputs changed during the run'
    assert dependency_names == {name: local_dependencies(name) for name in module_names}, 'dependency sets changed during the run'
    assert initial_sources == {name: fingerprints(name) for name in all_names}, 'module/dependency file sets changed during the run'
    assert report['validator_sha256'] == hashlib.sha256(Path(__file__).read_bytes()).hexdigest(), 'validator changed during the run'
    assert report['compiler']['executable_sha256'] == hashlib.sha256(compiler.read_bytes()).hexdigest(), 'compiler changed during the run'
    assert report['compiler']['ownership_executable_sha256'] == hashlib.sha256(compiler.read_bytes()).hexdigest(), 'ownership compiler changed during the run'
    assert revision == subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    report['elapsed_seconds'] = round(time.monotonic() - started, 3)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', default=[])
    parser.add_argument('--sanitizers', action='store_true')
    parser.add_argument('--output', type=Path, default=ROOT / 'build/after800_batch2_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    args.output = args.output.resolve()
    report = dict(status='in_progress', phase='preflight')
    save_report(args.output, report)
    try:
        validate(args, report)
    except BaseException as error:
        report['status'] = 'failed'
        failure = report.setdefault('failure', {})
        failure.update(phase=report['phase'], error_type=type(error).__name__, message=str(error))
        save_report(args.output, report)
        raise
    report.update(status='passed', phase='completed')
    save_report(args.output, report)
    print(json.dumps({k: report[k] for k in ['status', 'behavior_groups', 'ownership_rejections', 'elapsed_seconds']}, indent=2))


if __name__ == '__main__':
    main()
