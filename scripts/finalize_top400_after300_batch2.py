#!/usr/bin/env python3
"""Verify exact-input module receipts, then freshly run the combined example.

Module tests and negative fixtures are NOT rerun. Their receipts and original
collective reports remain evidence. Only the combined normal/sanitized runs and
the compile-only upstream ownership-gap check are new executions.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

from audit_top400_after300_batch2 import audit
import validate_top400_after300_batch2 as validator


ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/top400_after300_batch2_finalization'
ORIGINAL_BUILD = ROOT / 'build/top400_after300_batch2'
BASE_INPUTS = ['scripts/validate_top400_after300_batch2.py',
               'scripts/audit_top400_after300_batch2.py',
               'scripts/source_inventory.py', 'top400.txt']
EXAMPLE = 'examples/top400_after300_batch2/main.v'
GAP = 'docs/top400_after300_batch2_borrow_after_move.v.txt'
ANSI = re.compile(r'\x1b\[[0-9;]*m')


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def digest(path):
    return sha256(Path(path).read_bytes())


def project_path(relative):
    """Receipt paths are repository-relative; never follow them outside it."""
    require(isinstance(relative, str), 'A recorded path is not a string')
    path = Path(relative)
    require(not path.is_absolute() and '..' not in path.parts,
            f'Invalid repository-relative path: {relative!r}')
    resolved = (repo_path(ROOT, path)).resolve()
    require(resolved.is_relative_to(ROOT), f'Path escapes the repository: {relative}')
    return resolved


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f'Duplicate JSON key: {key}')
        result[key] = value
    return result


def read_json(path):
    data = Path(path).read_bytes()
    return json.loads(data, object_pairs_hook=unique_object), sha256(data)


def fingerprints(module):
    directory = project_path(module)
    require(directory.is_dir(), f'Missing module/dependency directory: {module}')
    result = {}
    for path in sorted(directory.rglob('*')):
        if path.is_file():
            relative = str(path.relative_to(ROOT))
            project_path(relative)
            result[relative] = digest(path)
    require(result, f'Empty module/dependency directory: {module}')
    return result


def imported_modules(source):
    # Include grouped imports as well as the spelling used in this batch.
    grouped = False
    for line in source.splitlines():
        text = line.strip()
        if grouped:
            if text.startswith(')'):
                grouped = False
                continue
            match = re.match(r'([A-Za-z_]\w*(?:\.\w+)*)\b', text)
        else:
            if re.match(r'import\s*\(', text):
                grouped = True
                continue
            match = re.match(r'import\s+([A-Za-z_]\w*(?:\.\w+)*)\b', text)
        if match:
            yield match.group(1)


def local_dependencies(module, compiler):
    pending, found = [module], set()
    while pending:
        name = pending.pop()
        if name in found:
            continue
        found.add(name)
        for source in project_path(name).rglob('*'):
            if not source.is_file() or not source.name.endswith(('.v', '.v.txt')):
                continue
            for imported in imported_modules(source.read_text()):
                candidate = imported.replace('.', '/')
                if (repo_path(ROOT, candidate)).is_dir():
                    pending.append(candidate)
                else:
                    require((compiler.parent / 'vlib' / candidate).is_dir(),
                            f'Unfingerprinted external import {imported} in {source}')
    return sorted(found)


def normalized_environment():
    env = os.environ.copy()
    for name in validator.NORMALIZED_EMPTY:
        env[name] = ''
    env.update(TMPDIR=str(ROOT / 'build/tmp'), V_SKIP_VVMRC='1',
               ASAN_OPTIONS='detect_leaks=0',
               UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
    names = [*validator.NORMALIZED_EMPTY, 'V_SKIP_VVMRC', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']
    return env, {name: env[name] for name in names}


def compiler_identity(compiler, env):
    require(compiler.name == 'v_ownership' and compiler.is_file()
            and os.access(compiler, os.X_OK),
            'V_COMPILER must name the explicitly built executable v_ownership')
    for extra in [[], ['--cached']]:
        subprocess.run(['git', '-C', str(compiler.parent), 'diff', *extra, '--quiet'],
                       check=True, env=env)
    version = subprocess.check_output([str(compiler), '-version'], text=True, env=env).strip()
    revision = subprocess.check_output(
        ['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True, env=env).strip()
    return dict(version=version, revision=revision, upstream_modified=False,
                entrypoint=compiler.name, executable_sha256=digest(compiler),
                ownership_executable_sha256=digest(compiler.parent / 'v_ownership'))


def unique_records(records, key, label):
    require(isinstance(records, list), f'{label}: expected an array')
    indexed = {}
    for row in records:
        value = row[key]
        require(value not in indexed, f'{label}: duplicate {value}')
        indexed[value] = row
    return indexed


def validate_test_evidence(module, result):
    directory = project_path(module)
    tests = sorted(directory.glob('*_test.v'))
    require(tests and tests == sorted(directory.rglob('*_test.v')),
            f'{module}: missing tests or nested tests not covered by the validator')
    recorded_tests = unique_records(result['tests'], 'file', f'{module} tests')
    require(set(recorded_tests) == {str(p.relative_to(ROOT)) for p in tests},
            f'{module}: test inventory differs from the receipt')
    groups = 0
    for test in tests:
        relative = str(test.relative_to(ROOT))
        row = recorded_tests[relative]
        names = re.findall(r'^fn (test_\w+)\(', test.read_text(), re.M)
        require(names and len(names) == len(set(names)), f'{relative}: invalid test group inventory')
        require(all(row.get(key) == 'passed' for key in ['compile', 'run', 'asan_ubsan']),
                f'{relative}: compile, run, and sanitizer evidence must all pass')
        require(type(row.get('behavior_groups')) is int and row['behavior_groups'] == len(names),
                f'{relative}: behavioral group count differs from the source')
        groups += len(names)
    require(type(result.get('behavior_groups')) is int and result['behavior_groups'] == groups,
            f'{module}: total behavioral group count is inconsistent')

    fixture_dir = directory / 'ownership_fixtures'
    fixtures = sorted(fixture_dir.glob('*.v.txt'))
    require(fixtures and fixtures == sorted(fixture_dir.rglob('*.v.txt')),
            f'{module}: missing fixtures or nested fixtures not covered by the validator')
    recorded_fixtures = unique_records(result['ownership_rejections'], 'fixture',
                                      f'{module} ownership fixtures')
    require(set(recorded_fixtures) == {str(p.relative_to(ROOT)) for p in fixtures},
            f'{module}: ownership fixture inventory differs from the receipt')
    for fixture in fixtures:
        relative = str(fixture.relative_to(ROOT))
        row = recorded_fixtures[relative]
        marked = [(n, line.split('expected:', 1)[1].strip())
                  for n, line in enumerate(fixture.read_text().splitlines(), 1)
                  if 'expected:' in line]
        require(len(marked) == 1, f'{relative}: exactly one expected diagnostic is required')
        line, expected = marked[0]
        phrase = 'use of moved value' if 'moved' in expected else 'local storage'
        target = ORIGINAL_BUILD / f'{module}_{fixture.name.removesuffix(".v.txt")}.v'
        paths = [str(target), str(target.relative_to(ROOT))]
        header = (r'(?:' + '|'.join(re.escape(path) for path in paths)
                  + rf'):{line}:\d+: error: [^\n]*' + re.escape(phrase) + r'[^\n]*')
        require(row.get('passed') is True and type(row.get('line')) is int and row['line'] == line,
                f'{relative}: missing successful evidence at the expected line')
        require(re.fullmatch(header, ANSI.sub('', row.get('diagnostic', ''))) is not None,
                f'{relative}: the receipt lacks the expected diagnostic header')
    return groups, len(fixtures)


def validate_extraction(receipt, module, result, selection, origins, output):
    origin = receipt.get('extraction_source')
    if origin is None:
        require(receipt.get('execution_model') == 'fresh_execution',
                f'{module}: a non-fresh receipt must identify its extraction source')
        require(receipt.get('selection_identity') == selection,
                f'{module}: receipt source selection differs')
        return
    path = project_path(origin['file'])
    require(path != output, 'The output would overwrite an extraction source')
    original, checksum = read_json(path)
    require(checksum == origin['sha256'], f'{module}: extraction source hash differs')
    require(original.get('execution_model') == 'fresh_execution',
            f'{module}: extraction source was not a fresh validator execution')
    require(original.get('status') in ['passed', 'failed'], f'{module}: incomplete extraction source')
    require(original.get('selection_identity') == selection, f'{module}: extraction selection differs')
    for key in ['source_revision', 'validator_sha256', 'compiler', 'flags', 'normalized_environment']:
        require(original[key] == receipt[key], f'{module}: extraction changed {key}')
    original_rows = unique_records(original['modules'], 'module', 'extraction source modules')
    require(original_rows.get(module) == result, f'{module}: extracted module result differs')
    for key in ['fingerprints', 'validation_input_fingerprints']:
        require(all(original[key].get(name) == value for name, value in receipt[key].items()),
                f'{module}: extracted {key} differ from the source report')
    if 'overall_status' in origin:
        require(origin['overall_status'] == original['status'], f'{module}: wrong original status')
    failure = original.get('failure', {})
    if 'failure_scope' in origin:
        require(origin['failure_scope'] == failure.get('label'), f'{module}: wrong original failure scope')
    require(not failure.get('label', '').startswith(module + '_'),
            f'{module}: extraction source records a failure in this module')
    origins[str(path.relative_to(ROOT))] = checksum


def main():
    require(__debug__, 'Finalization requires Python assertions; disable -O/PYTHONOPTIMIZE')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--output', type=Path,
                        default=ROOT / 'translations/validation/top400_after300_batch2_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    output = args.output.resolve()
    started = time.monotonic()
    report = dict(status='in_progress', execution_model='receipts_plus_fresh_combined_runs',
                  execution_note='Module suites and negative fixtures are verified prior executions; '
                                 'only the combined example and compile-only gap check run here.',
                  module_receipts=[], modules=[], commands=[])
    protected = {Path(__file__).resolve(), *(project_path(p) for p in [*BASE_INPUTS, EXAMPLE, GAP, 'v.mod'])}
    protected_roots = [args.source_root.resolve(), ROOT / 'build/toolchain']
    configured = os.environ.get('V_COMPILER')
    if configured:
        protected_roots.append(Path(configured).resolve().parent)
    output_protections_complete = False

    def save():
        require(output_protections_complete,
                'Output protections are incomplete; the existing output has not been overwritten')
        require(output not in protected, f'Refusing to overwrite a validation input: {output}')
        require(not any(output.is_relative_to(path) for path in protected_roots),
                f'Refusing to write a validation report into source/toolchain storage: {output}')
        output.parent.mkdir(parents=True, exist_ok=True)
        temporary = None
        try:
            with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=output.parent,
                                             prefix=output.name + '.', suffix='.tmp', delete=False) as stream:
                temporary = Path(stream.name)
                stream.write(json.dumps(report, indent=2) + '\n')
            os.replace(temporary, output)
        finally:
            if temporary is not None:
                temporary.unlink(missing_ok=True)

    try:
        selection = validator.selection_identity()
        names = [row['module'] for row in selection['modules']]
        require(len(names) == 10 and len(set(names)) == 10, 'Expected ten unique selected modules')
        require(all(re.fullmatch(r'[a-z][a-z0-9_]*', name) for name in names), 'Invalid module name')
        receipt_paths = {name: repo_path(ROOT, f'docs/top400_after300_batch2_{name}_validation.json') for name in names}
        protected.update(receipt_paths.values())
        protected.update(project_path(f'docs/{name}_translation.json') for name in names)
        protected.add(ROOT / 'translations/reports/top400_after300_batch2_selection.json')
        protected_roots.extend(repo_path(ROOT, name) for name in names)
        require(not any(output.is_relative_to(repo_path(ROOT, name)) for name in names),
                'The final report must not be written into a module source directory')
        # Discover all provenance files before writing the in-progress report.
        receipts = {}
        receipt_hashes = {}
        for name, path in receipt_paths.items():
            receipt, checksum = read_json(path)
            receipts[name], receipt_hashes[name] = receipt, checksum
            if origin := receipt.get('extraction_source'):
                protected.add(project_path(origin['file']))
        output_protections_complete = True
        save()

        require(configured, 'Set V_COMPILER to the refreshed unmodified upstream v_ownership executable')
        compiler = Path(configured).resolve()
        env, recorded_env = normalized_environment()
        require(validator.FLAGS[:3] == ['-ownership', '-b', 'c'], 'Validator must explicitly select ownership and C')
        identity = compiler_identity(compiler, env)
        protected.add(compiler)
        source_root = args.source_root.resolve()
        require(not output.is_relative_to(source_root) and not output.is_relative_to(compiler.parent),
                'The report must not overwrite source/toolchain files')
        BUILD.mkdir(parents=True, exist_ok=True)
        Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)
        input_names = [*BASE_INPUTS, *(f'docs/{name}_translation.json' for name in sorted(names)),
                       EXAMPLE, GAP, 'v.mod', str(Path(__file__).resolve().relative_to(ROOT))]
        input_hashes = {name: digest(project_path(name)) for name in input_names}
        source_audit = audit(source_root, set())
        rows = unique_records(source_audit['modules'], 'module', 'source audit')
        require(set(rows) == set(names), 'Source audit does not cover exactly the selected modules')
        dependencies = {name: local_dependencies(name, compiler) for name in names}
        all_modules = sorted({name for closure in dependencies.values() for name in closure})
        for source in [EXAMPLE, GAP]:
            for imported in imported_modules(project_path(source).read_text()):
                candidate = imported.replace('.', '/')
                if (repo_path(ROOT, candidate)).is_dir():
                    require(candidate in all_modules,
                            f'{source}: imported local module lacks a verified receipt/dependency: {imported}')
                else:
                    require((compiler.parent / 'vlib' / candidate).is_dir(),
                            f'{source}: unfingerprinted external import: {imported}')
        sources = {name: fingerprints(name) for name in all_modules}
        rust_sources = {row['source_path']: digest(source_root / row['source_path']) for row in rows.values()}
        origins = {}
        report.update(compiler=identity, flags=validator.FLAGS, normalized_environment=recorded_env,
                      source_revision=source_audit['source_revision'], source_audit=source_audit,
                      selection_identity=selection, validator_sha256=input_hashes[BASE_INPUTS[0]],
                      finalizer_sha256=digest(__file__), validation_input_fingerprints=input_hashes,
                      rust_source_fingerprints=rust_sources, local_dependency_sets=dependencies,
                      fingerprints={path: sha for values in sources.values() for path, sha in values.items()})

        for name in names:
            receipt, row = receipts[name], rows[name]
            require(receipt.get('status') == 'passed', f'{name}: module receipt has not passed')
            for key, expected in [('compiler', identity), ('flags', validator.FLAGS),
                                  ('normalized_environment', recorded_env),
                                  ('validator_sha256', input_hashes[BASE_INPUTS[0]]),
                                  ('source_revision', source_audit['source_revision'])]:
                require(receipt.get(key) == expected, f'{name}: receipt {key} differs')
            require(receipt.get('sanitizers') == dict(enabled=True, leak_detection=False),
                    f'{name}: missing sanitizer evidence or different sanitizer policy')
            records = unique_records(receipt['modules'], 'module', f'{name} receipt modules')
            require(set(records) == {name}, f'{name}: expected a single-module receipt')
            result = records[name]
            require(all(result.get(key) == value for key, value in row.items()),
                    f'{name}: source audit metadata differs')
            require(result.get('production_compile') == 'passed', f'{name}: production compile did not pass')
            expected_audit = dict(source_revision=source_audit['source_revision'], modules=[row],
                                  production_functions=row['production_functions'],
                                  production_comment_tokens=row['production_comment_tokens'], passed=True)
            require(receipt.get('source_audit') == expected_audit, f'{name}: source-audit receipt differs')
            required_inputs = [*BASE_INPUTS, f'docs/{name}_translation.json']
            require(receipt.get('validation_input_fingerprints') ==
                    {path: input_hashes[path] for path in required_inputs},
                    f'{name}: validation input set or hashes differ')
            require(receipt.get('fingerprints') == sources[name], f'{name}: source file set or hashes differ')
            expected_dependencies = {dep: sources[dep] for dep in dependencies[name] if dep != name}
            require(result.get('local_dependency_fingerprints') == expected_dependencies,
                    f'{name}: dependency set, file set, or hashes differ')
            groups, negatives = validate_test_evidence(name, result)
            require(receipt.get('behavior_groups') == groups and receipt.get('ownership_rejections') == negatives,
                    f'{name}: receipt totals are inconsistent')
            validate_extraction(receipt, name, result, selection, origins, output)
            entry = dict(module=name, file=str(receipt_paths[name].relative_to(ROOT)),
                         sha256=receipt_hashes[name], execution_model=receipt['execution_model'],
                         verified_behavior_groups=groups, verified_ownership_rejections=negatives,
                         executed_in_this_finalization=False)
            for key in ['extraction_source', 'extraction_note', 'receipt_scope', 'elapsed_seconds']:
                if key in receipt:
                    entry[key] = copy.deepcopy(receipt[key])
            report['module_receipts'].append(entry)
            recorded_result = copy.deepcopy(result)
            recorded_result.update(evidence='verified_module_receipt', executed_in_this_finalization=False)
            report['modules'].append(recorded_result)
            print(f'{name}: exact-input receipt verified; module tests were not rerun', flush=True)
        report['extraction_source_fingerprints'] = origins
        save()

        def verify_unchanged():
            require(validator.selection_identity() == selection, 'Source selection changed during finalization')
            require({name: digest(project_path(name)) for name in input_names} == input_hashes,
                    'Validation inputs changed during finalization')
            require({name: local_dependencies(name, compiler) for name in names} == dependencies,
                    'Dependency sets changed during finalization')
            require({name: fingerprints(name) for name in all_modules} == sources,
                    'Module/dependency file sets or contents changed during finalization')
            require({path: digest(source_root / path) for path in rust_sources} == rust_sources,
                    'Pinned Rust source files changed during finalization')
            require({name: digest(path) for name, path in receipt_paths.items()} == receipt_hashes,
                    'Module receipts changed during finalization')
            require({path: digest(project_path(path)) for path in origins} == origins,
                    'Extraction source reports changed during finalization')
            require(compiler_identity(compiler, env) == identity, 'Compiler identity or source tree changed')

        def run(command, label, allow_failure=False):
            print(label, flush=True)
            result = subprocess.run(command, cwd=ROOT, env=env, text=True, errors='replace', capture_output=True)
            log = BUILD / (label + '.log')
            text = result.stdout + result.stderr
            log.write_text(text)
            report['commands'].append(dict(label=label, command=command, exit_code=result.returncode,
                                           log=str(log.relative_to(ROOT)), log_sha256=digest(log),
                                           executed_in_this_finalization=True))
            save()
            require(allow_failure or result.returncode == 0, f'{label} failed ({result.returncode}):\n{text}')
            return result.returncode, text

        verify_unchanged()
        combined_started = time.monotonic()
        combined = dict(file=EXAMPLE, executed_in_this_finalization=True,
                        compile='pending', run='pending', asan_ubsan='pending')
        report['combined'] = combined
        for sanitized in [False, True]:
            label = 'combined_sanitizers' if sanitized else 'combined'
            executable = BUILD / label
            executable.unlink(missing_ok=True)
            flags = [*validator.FLAGS]
            if sanitized:
                flags += ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                          '-ldflags', '-fsanitize=address,undefined']
            try:
                run([str(compiler), *flags, '-o', str(executable), str(repo_path(ROOT, EXAMPLE))], label + '_compile')
                require(executable.is_file(), f'{label}: compiler produced no executable')
                _, text = run([str(executable)], label + '_run')
                if sanitized:
                    combined['asan_ubsan'] = 'passed'
                else:
                    combined.update(compile='passed', run='passed', output=text.strip())
            finally:
                executable.unlink(missing_ok=True)
        report['combined_elapsed_seconds'] = round(time.monotonic() - combined_started, 3)

        gap_source = (repo_path(ROOT, GAP)).read_text()
        offending = [line for line, text in enumerate(gap_source.splitlines(), 1)
                     if 'syntax_overrides(&style)' in text and not text.lstrip().startswith('//')]
        require(len(offending) == 1, 'Known-gap source needs one identifiable consumed-owner borrow')
        target = BUILD / 'known_borrow_after_move.v'
        target.write_text(gap_source)
        code, text = run([str(compiler), '-ownership', '-b', 'c', '-check', str(target)],
                         'known_borrow_after_move_compile_only', allow_failure=True)
        clean = ANSI.sub('', text)
        errors = re.findall(r'^.*:\d+:\d+: error: [^\n]*$', clean, re.M)
        if code == 0 and not errors:
            observed = 'accepted'
        else:
            paths = [str(target), str(target.relative_to(ROOT))]
            pattern = (r'(?:' + '|'.join(re.escape(path) for path in paths)
                       + rf'):{offending[0]}:\d+: error: [^\n]*use of moved value[^\n]*')
            require(code == 1 and errors and all(re.fullmatch(pattern, error) for error in errors),
                    f'Unexpected failure in the compile-only known-gap check ({code}):\n{text}')
            observed = 'rejected_by_ownership_checker'
        report['known_compiler_gap'] = dict(file=GAP, sha256=input_hashes[GAP], executed=False,
            compile_checked_in_this_finalization=True, expected_line=offending[0],
            expected_rust_behavior='reject borrow of consumed owner',
            compiler_exit_code=code, observed=observed, output=text)
        verify_unchanged()
        for command in report['commands']:
            require(digest(project_path(command['log'])) == command['log_sha256'],
                    f'Fresh command log changed: {command["log"]}')
        groups = sum(entry['verified_behavior_groups'] for entry in report['module_receipts'])
        negatives = sum(entry['verified_ownership_rejections'] for entry in report['module_receipts'])
        report.update(status='passed', behavior_groups=groups, ownership_rejections=negatives,
                      receipt_behavior_groups=groups, receipt_ownership_rejections=negatives,
                      fresh_module_behavior_groups=0, fresh_ownership_rejections=0,
                      fresh_combined_runs=2, sanitizers=dict(enabled=True, leak_detection=False),
                      finalization_elapsed_seconds=round(time.monotonic() - started, 3))
        save()
        print(json.dumps({key: report[key] for key in ['status', 'execution_model',
              'receipt_behavior_groups', 'receipt_ownership_rejections', 'fresh_combined_runs',
              'finalization_elapsed_seconds']}, indent=2))
    except Exception as error:
        report.update(status='failed', failure=dict(type=type(error).__name__, message=str(error)),
                      finalization_elapsed_seconds=round(time.monotonic() - started, 3))
        try:
            save()
        except Exception as save_error:
            print(f'Could not save failed finalization report: {save_error}', file=sys.stderr)
        raise


if __name__ == '__main__':
    main()
