#!/usr/bin/env python3
"""Build every after-400 declaration, run behavior suites and ownership rejections."""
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
import time
from audit_top800_after400_batch17 import audit

ROOT = Path(__file__).resolve().parents[1]
# Pipe GCC's assembler input instead of materializing a large temporary .s file.
# This changes intermediate storage only; the backend and sanitizer checks stay identical.
FLAGS = ['-ownership', '-nocache', '-b', 'c', '-cc', 'gcc', '-cflags', '-pipe', '-gc', 'none', '-no-parallel', '-W', '-no-skip-unused']
NORMALIZED_EMPTY = ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                    'VTEST_SHOW_ASSERTS', 'V_CHECK_INSTANCES_IN_BUILD',
                    'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def selection_identity():
    manifest = json.loads((ROOT / 'translations/reports/top800_after400_batch17_selection.json').read_text())
    return dict(source_revision=manifest['source_revision'], modules=[
        {key: row[key] for key in ['rank', 'module', 'source_path', 'source_blob']}
        for row in manifest['modules']])


def main():
    if not __debug__:
        raise RuntimeError('Validation requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', default=[])
    parser.add_argument('--sanitizers', action='store_true')
    parser.add_argument('--output', type=Path, default=ROOT / 'build/top800_after400_batch17_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    build = ROOT / 'build/top800_after400_batch17' / ('_'.join(sorted(args.module)) if args.module else 'all')
    build.mkdir(parents=True, exist_ok=True)
    (ROOT / 'build/tmp').mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env['TMPDIR'] = str(build / 'tmp')
    Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)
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
    if compiler.name not in {'v', 'v_ownership'}:
        raise SystemExit('Use the managed upstream v (built with -d ownership) or v_ownership executable.')
    # Current upstream can embed the ownership checker directly in cmd/v.
    # The managed update script builds exactly this configuration. Reject an
    # ambiguous cached delegate; module negative controls prove checking is on.
    integrated = compiler.name == 'v'
    if integrated and (compiler.parent / 'v_ownership').exists():
        raise SystemExit('An integrated driver must not have an ambiguous cached delegate; select the actual ownership executable.')
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    launcher = compiler.parent / 'v'
    launcher_version = (subprocess.check_output([str(launcher), '-version'], text=True, env=env).strip()
                        if launcher.is_file() else None)
    source_version_match = re.search(r"const v_version = '([^']+)'",
                                    (compiler.parent / 'cmd/v/v.v').read_text())
    assert source_version_match, 'upstream compiler version declaration is missing'
    source_version = source_version_match.group(1)
    # The current internal ownership driver has no version command. Ask the
    # actual compiler to emit its embedded source hash; @VHASH alone refers to
    # the vc bootstrap revision, whereas @VCURRENTHASH identifies this build.
    identity_source = build / 'compiler_identity.v'
    identity_program = build / 'compiler_identity'
    identity_source.write_text('module main\nfn main() { println(@VCURRENTHASH)\nprintln(@VHASH) }\n')
    subprocess.run([str(compiler), '-ownership', '-nocache', '-cc', 'gcc', '-cflags', '-pipe', '-gc', 'none',
                    '-o', str(identity_program), str(identity_source)], check=True, env=env)
    embedded_revision, bootstrap_revision = subprocess.check_output([str(identity_program)], text=True, env=env).splitlines()
    assert embedded_revision and revision.startswith(embedded_revision), 'ownership compiler was built from a different V revision'
    if launcher_version is not None:
        assert revision[:7] in launcher_version, 'launcher version does not identify current source'
    version = launcher_version or f'V {source_version} {embedded_revision} (direct ownership driver)'
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    selection = selection_identity()
    selected = set(args.module) or {row['module'] for row in selection['modules']}
    assert selected <= {row['module'] for row in selection['modules']}, 'Unknown module selection'
    inputs = ['scripts/validate_top800_after400_batch17.py',
              'scripts/audit_top800_after400_batch17.py', 'scripts/source_inventory.py', 'top800.txt']
    inputs.extend(f'docs/{module}_translation.json' for module in sorted(selected))
    if not args.module:
        inputs.extend(['examples/top800_after400_batch17/main.v'])
    input_fingerprints = {name: digest(repo_path(ROOT, name)) for name in inputs}
    source_audit = audit(args.source_root.resolve(), set(args.module))
    rows = source_audit['modules']
    report = dict(status='in_progress', source_revision=source_audit['source_revision'],
                  validator_sha256=digest(__file__), execution_model='fresh_execution',
                  validation_input_fingerprints=input_fingerprints, selection_identity=selection,
                  compiler=dict(version=version, launcher_version=launcher_version, revision=revision, upstream_modified=False,
                      entrypoint=compiler.name, checker_mode='integrated' if integrated else 'dedicated', embedded_revision=embedded_revision, bootstrap_revision=bootstrap_revision, version_source="Upstream cmd/v version declaration and actual compiler @VCURRENTHASH; launcher -version additionally checked when available",
                      executable_sha256=hashlib.sha256(compiler.read_bytes()).hexdigest(),
                      ownership_executable_sha256=hashlib.sha256(compiler.read_bytes()).hexdigest()),
                  normalized_environment={name: env[name] for name in
                      [*NORMALIZED_EMPTY, 'V_SKIP_VVMRC', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']},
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
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label, reject=False):
        print(label, flush=True)
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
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
                run([str(compiler), *test_flags, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                     '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized), str(test)], label + '_sanitizers_compile')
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
                run([str(compiler), *test_flags, '-o', str(executable), str(target)], label + '_compile')
                run([str(executable)], label + '_run')
                executable.unlink()
                positive = dict(fixture=str(fixture.relative_to(ROOT)), passed=True)
                if args.sanitizers:
                    sanitized = build / (label + '_sanitized')
                    run([str(compiler), *test_flags, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                         '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized), str(target)], label + '_sanitizers_compile')
                    run([str(sanitized)], label + '_sanitizers_run')
                    sanitized.unlink()
                    positive['asan_ubsan'] = 'passed'
                result.setdefault('ownership_positive_controls', []).append(positive)
                continue
            marked = [(n, line.split('expected:', 1)[1].strip())
                      for n, line in enumerate(code.splitlines(), 1) if 'expected:' in line]
            assert len(marked) == 1, (fixture, 'one expected diagnostic marker is required')
            expected_line, expected = marked[0]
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
        example = ROOT / 'examples/top800_after400_batch17/main.v'
        executable = build / 'combined'
        env['VJOBS'] = '1'
        combined_flags = [*FLAGS, '-parallel-cc']
        report['combined_flags'] = combined_flags
        report['combined_environment'] = {'VJOBS': '1'}
        run([str(compiler), *combined_flags, '-o', str(executable), str(example)], 'combined_compile')
        run([str(executable)], 'combined_run')
        executable.unlink()
        report['combined'] = dict(file=str(example.relative_to(ROOT)), compile='passed', run='passed')
        if args.sanitizers:
            sanitized = build / 'combined_sanitized'
            run([str(compiler), *combined_flags, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                 '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized), str(example)], 'combined_sanitizers_compile')
            run([str(sanitized)], 'combined_sanitizers_run')
            sanitized.unlink()
            report['combined']['asan_ubsan'] = 'passed'
    report['status'] = 'passed'
    report['behavior_groups'] = sum(row['behavior_groups'] for row in report['modules'])
    report['ownership_rejections'] = sum(len(row['ownership_rejections']) for row in report['modules'])
    report['ownership_positive_controls'] = sum(len(row.get('ownership_positive_controls', [])) for row in report['modules'])
    report['sanitizers'] = dict(enabled=args.sanitizers, leak_detection=False)
    assert selection == selection_identity(), 'source selection changed during validation'
    assert input_fingerprints == {name: digest(repo_path(ROOT, name)) for name in inputs}, 'validation inputs changed during the run'
    assert dependency_names == {name: local_dependencies(name) for name in module_names}, 'dependency sets changed during the run'
    assert initial_sources == {name: fingerprints(name) for name in all_names}, 'module/dependency file sets changed during the run'
    assert report['validator_sha256'] == hashlib.sha256(Path(__file__).read_bytes()).hexdigest(), 'validator changed during the run'
    assert report['compiler']['executable_sha256'] == hashlib.sha256(compiler.read_bytes()).hexdigest(), 'compiler changed during the run'
    assert report['compiler']['ownership_executable_sha256'] == hashlib.sha256(compiler.read_bytes()).hexdigest(), 'ownership compiler changed during the run'
    assert not integrated or not (compiler.parent / 'v_ownership').exists(), 'driver delegated to another ownership executable'
    assert revision == subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    report['elapsed_seconds'] = round(time.monotonic() - started, 3)
    save()
    print(json.dumps({k: report[k] for k in ['status', 'behavior_groups', 'ownership_rejections', 'elapsed_seconds']}, indent=2))


if __name__ == '__main__':
    main()
