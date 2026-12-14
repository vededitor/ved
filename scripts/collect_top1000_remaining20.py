#!/usr/bin/env python3
"""Verify current module receipts and freshly run the combined ownership program.

Individual module tests need not be rerun when their exact source, dependency,
compiler and audit inputs match a completed gate. Stale receipts are rejected.
The combined normal and sanitizer executables are always rebuilt and executed.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

from validate_top1000_remaining20 import ROOT, SELECTION, FLAGS, audit, dependency_fingerprints


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def module_files(module):
    return {str(p.relative_to(ROOT)): digest(p)
            for p in sorted((repo_path(ROOT, module)).rglob('*')) if p.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path,
                        default=ROOT / 'build/upstream_top1000_remaining20')
    parser.add_argument('--output', type=Path,
                        default=ROOT / 'translations/validation/top1000_remaining20_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    collector_digest = digest(Path(__file__))
    selection = json.loads(SELECTION.read_text())
    assert selection['requested_source_count'] == selection['selected_source_count'] == 20
    assert len({r['rank'] for r in selection['modules']}) == 20
    compiler = Path(os.environ.get('V_COMPILER', ROOT / 'build/toolchain/v/v')).resolve()
    version = subprocess.check_output([str(compiler), '-version'], text=True).strip()
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    compiler_digest = digest(compiler)
    assert revision[:7] in version
    candidates = []
    for path in sorted((ROOT / "translations").rglob('top1000_remaining20_*validation.json'),
                       key=lambda p: p.stat().st_mtime, reverse=True):
        if path.resolve() == args.output.resolve():
            continue
        report = json.loads(path.read_text())
        if report.get('status') != 'passed' or report.get('flags') != FLAGS:
            continue
        info = report.get('compiler', {})
        if (info.get('revision') != revision or info.get('executable_sha256') != compiler_digest
                or info.get('upstream_modified') is not False):
            continue
        candidates.append((path, report))

    modules = []
    validation_inputs = {}
    source_file_sha256 = {}
    for row in selection['modules']:
        module = row['module']
        source_audit = audit(row, selection, args.source_root)
        source_file_sha256[row['source_path']] = digest(args.source_root / row['source_path'])
        current = module_files(module)
        dependencies = dependency_fingerprints(module)
        matched = None
        for path, report in candidates:
            for receipt in report.get('modules', []):
                if (receipt.get('module') != module or receipt.get('status') != 'passed'
                        or receipt.get('file_sha256') != current
                        or receipt.get('local_dependency_sha256') != dependencies):
                    continue
                relevant = {}
                for name, expected in report['validation_inputs'].items():
                    if name.startswith('docs/') and name.endswith('_translation.json') and name != row['translation_map']:
                        continue
                    relevant[name] = expected
                if any(digest(repo_path(ROOT, name)) != expected for name, expected in relevant.items()):
                    continue
                checks = receipt['checks']
                assert all((c['exit_code'] != 0 if c.get('expected_ownership_diagnostic')
                            else c['exit_code'] == 0) for c in checks)
                assert any(c['label'].endswith('_asan_run') for c in checks)
                assert receipt['ownership_positive_controls'] > 0 and receipt['ownership_rejections'] > 0
                for name, expected in relevant.items():
                    assert validation_inputs.get(name, expected) == expected
                    validation_inputs[name] = expected
                matched = dict(source_audit, status='passed',
                               receipt=str(path.relative_to(ROOT)), receipt_sha256=digest(path),
                               file_sha256=current, local_dependency_sha256=dependencies,
                               behavior_groups=receipt['behavior_groups'],
                               ownership_positive_controls=receipt['ownership_positive_controls'],
                               ownership_rejections=receipt['ownership_rejections'],
                               completed_checks=len(checks))
                break
            if matched:
                break
        assert matched, f'{module}: no completed receipt matches all current inputs; run its module gate'
        modules.append(matched)
        print(f'{row["rank"]} {module}: exact current receipt verified', flush=True)

    build = Path(os.environ.get('TRANSLATION_BUILD_ROOT', ROOT / 'build/top1000_remaining20_validation')) / 'combined_final'
    (build / 'tmp').mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1', VJOBS='1',
               ASAN_OPTIONS='detect_leaks=0:halt_on_error=1', UBSAN_OPTIONS='halt_on_error=1')
    for key in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']:
        env[key] = ''
    example = ROOT / 'examples/top1000_remaining20/main.v'
    example_hash = digest(example)
    checks = []

    def run(command, label):
        start = time.monotonic()
        result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True, timeout=300)
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        assert result.returncode == 0, label + '\n' + output[-10000:]
        assert 'ERROR: AddressSanitizer' not in output and 'runtime error:' not in output
        checks.append(dict(label=label, command=command, exit_code=result.returncode,
                           seconds=round(time.monotonic() - start, 3),
                           output=output, log_sha256=hashlib.sha256(output.encode()).hexdigest()))
        print(label + ': passed', flush=True)

    binary = build / 'combined'
    run([str(compiler), *FLAGS, '-o', str(binary), str(example)], 'combined_compile')
    run([str(binary)], 'combined_run')
    asan_binary = build / 'combined_asan'
    run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
         '-ldflags', '-fsanitize=address,undefined', '-o', str(asan_binary), str(example)], 'combined_asan_compile')
    run([str(asan_binary)], 'combined_asan_run')
    assert digest(example) == example_hash, 'combined example changed during validation'
    for module in modules:
        assert module_files(module['module']) == module['file_sha256']
        assert dependency_fingerprints(module['module']) == module['local_dependency_sha256']
        assert digest(repo_path(ROOT, module['receipt'])) == module['receipt_sha256']
    assert validation_inputs == {name: digest(repo_path(ROOT, name)) for name in validation_inputs}, \
        'validation inputs changed during collection'
    assert source_file_sha256 == {name: digest(args.source_root / name) for name in source_file_sha256}, \
        'upstream source inputs changed during collection'
    assert digest(compiler) == compiler_digest, 'compiler executable changed during collection'
    assert digest(Path(__file__)) == collector_digest, 'collector changed during execution'
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    result = dict(status='passed', source_revision=selection['source_revision'],
                  selection_baseline=selection['selection_baseline'],
                  execution_model='exact-current-module-receipts-and-fresh-combined-builds',
                  compiler=dict(version=version, revision=revision, executable_sha256=compiler_digest,
                                upstream_modified=False), flags=FLAGS, sanitizer_leak_detection=False,
                  modules=modules, validation_inputs=validation_inputs,
                  source_file_sha256=source_file_sha256,
                  totals=dict(modules=len(modules),
                              production_functions=sum(m['production_functions'] for m in modules),
                              production_comments=sum(m['production_comments'] for m in modules),
                              production_lines=sum(m['production_lines'] for m in modules),
                              behavior_groups=sum(m['behavior_groups'] for m in modules),
                              ownership_positive_controls=sum(m['ownership_positive_controls'] for m in modules),
                              ownership_rejections=sum(m['ownership_rejections'] for m in modules)),
                  combined=dict(status='passed', source_sha256=example_hash, checks=checks),
                  collector_sha256=collector_digest)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result['totals'], indent=2))


if __name__ == '__main__':
    main()
