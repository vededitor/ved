#!/usr/bin/env python3
"""Verify existing module gates and run the twenty-module ownership smoke.

Individual compiles/tests are reused only when their exact inputs still match.
The original selection bytes remain immutable; completion changes only module
status fields in the current selection, after all aggregate checks succeed.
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
import tempfile
import time

from validate_top1000_gaps20 import FLAGS, ROOT, audit, dependency_fingerprints, digest


SELECTION = ROOT / 'translations/reports/top1000_gaps20_selection.json'
GATE_SELECTION = ROOT / 'translations/reports/top1000_gaps20_gate_selection.json'
EXAMPLE = ROOT / 'examples/top1000_gaps20/main.v'
RECEIPTS = (
    ('docs/top1000_gaps20_remotemock_validation.json', ('remotemock',)),
    ('docs/top1000_gaps20_bedrockcatalog_validation.json', ('bedrockcatalog',)),
    ('docs/top1000_gaps20_utilprocess_validation.json', ('utilprocess',)),
    ('docs/top1000_gaps20_highlightcache_validation.json', ('highlightcache',)),
    ('docs/top1000_gaps20_cloudllmclient_validation.json', ('cloudllmclient',)),
    ('docs/top1000_gaps20_predictionloadproject_validation.json', ('predictionloadproject',)),
    ('docs/top1000_gaps20_editorconfig_validation.json', ('editorconfig',)),
    ('docs/top1000_gaps20_windowsclipboard_validation.json', ('windowsclipboard',)),
    ('docs/top1000_gaps20_gitcore_validation.json', ('gitcore',)),
    ('docs/top1000_gaps20_appdatabase_validation.json', ('appdatabase',)),
    ('docs/top1000_gaps20_dbquery_validation.json', ('dbquery',)),
    ('docs/top1000_gaps20_acpruntime_validation.json', ('acpruntime',)),
    ('docs/top1000_gaps20_collabcontacts_validation.json', ('collabcontacts',)),
    ('docs/top1000_gaps20_svgpreviewview_validation.json', ('svgpreviewview',)),
    ('docs/top1000_gaps20_keycontextview_validation.json', ('keycontextview',)),
    ('docs/top1000_gaps20_mentioncrease_validation.json', ('mentioncrease',)),
    ('docs/top1000_gaps20_scapcapture_validation.json', ('scapcapture',)),
    ('docs/top1000_gaps20_assetcache_validation.json', ('assetcache',)),
    ('docs/top1000_gaps20_editpredictiontypes_validation.json', ('editpredictiontypes',)),
    ('docs/top1000_gaps20_controlcharacters_validation.json', ('controlcharacters',)),
)

SHARED_INPUTS = {
    'scripts/validate_top1000_gaps20.py', 'scripts/source_inventory.py',
    'v.mod', 'top1000.txt', 'docs/top1000_gaps20_selection.json',
}
OWNERSHIP_DIAGNOSTIC = re.compile(
    r'use of moved value|because it is borrowed|cannot .*borrow|cannot return .*local|outlive|lifetime',
    re.I,
)


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha256(raw):
    return hashlib.sha256(raw).hexdigest()


def relative(path):
    return str(Path(path).resolve().relative_to(ROOT))


def atomic_write(path, raw):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, prefix=path.name + '.', delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(raw)
            stream.flush()
            os.fsync(stream.fileno())
        temporary.replace(path)
    finally:
        if temporary is not None and temporary.exists():
            temporary.unlink()


def json_bytes(value):
    return (json.dumps(value, indent=2) + '\n').encode()


def without_status(selection):
    result = copy.deepcopy(selection)
    for row in result['modules']:
        require(row.get('status') in ('in_progress', 'completed'),
                f"Unexpected selection status for {row['module']}")
        del row['status']
    return result


def preserve_gate_selection(receipt_documents):
    historical_hashes = {
        document['validation_inputs']['docs/top1000_gaps20_selection.json']
        for document in receipt_documents.values()
    }
    require(len(historical_hashes) == 1, 'Module receipts used different gate selections')
    historical_hash = next(iter(historical_hashes))
    if not GATE_SELECTION.exists():
        raw = SELECTION.read_bytes()
        require(sha256(raw) == historical_hash,
                'Original selection bytes are missing; current selection is not the gate input')
        # Exclusive creation prevents an existing immutable snapshot being replaced.
        with GATE_SELECTION.open('xb') as stream:
            stream.write(raw)
    require(digest(GATE_SELECTION) == historical_hash, 'Immutable gate selection changed')
    original = json.loads(GATE_SELECTION.read_bytes())
    current = json.loads(SELECTION.read_bytes())
    require(without_status(current) == without_status(original),
            'Current selection differs from gate selection beyond module status fields')
    return original, current


def compiler_identity(compiler):
    version = subprocess.check_output([str(compiler), '-version'], text=True).strip()
    revision = subprocess.check_output(
        ['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    require(revision[:7] in version, 'Compiler version does not match its source revision')
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    return dict(version=version, revision=revision, upstream_modified=False,
                executable_sha256=digest(compiler))


def module_files(module):
    return {relative(path): digest(path)
            for path in sorted((repo_path(ROOT, module)).rglob('*')) if path.is_file()}


def verify_check_coverage(record, sanitized):
    module = record['module']
    expected = {module + '_production': False}
    tests = sorted((repo_path(ROOT, module)).glob('*_test.v'))
    require(bool(tests), f'{module}: no behavior test files')
    groups = 0
    for test in tests:
        groups += len(re.findall(r'^fn test_\w+\(', test.read_text(), re.M))
        label = module + '_' + test.stem
        for suffix in ('_compile', '_run') + (('_asan_compile', '_asan_run') if sanitized else ()):
            expected[label + suffix] = False
    positive_count = rejection_count = 0
    for fixture in sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt')):
        label = module + '_' + fixture.name.removesuffix('.v.txt')
        positive = 'positive' in fixture.name
        expected[label + '_compile'] = not positive
        if positive:
            positive_count += 1
            expected[label + '_run'] = False
        else:
            rejection_count += 1
    require(record['behavior_groups'] == groups, f'{module}: behavior group count changed')
    require(record['ownership_positive_controls'] == positive_count,
            f'{module}: positive ownership fixture count changed')
    require(record['ownership_rejections'] == rejection_count,
            f'{module}: negative ownership fixture count changed')
    require(not (positive_count or rejection_count) or (positive_count and rejection_count),
            f'{module}: ownership fixtures lack a positive or negative control')
    checks = {check['label']: check for check in record['checks']}
    require(len(checks) == len(record['checks']) and checks.keys() == expected.keys(),
            f'{module}: receipt check coverage differs from current tests/fixtures')
    for label, rejected in expected.items():
        check = checks[label]
        require(bool(re.fullmatch(r'[0-9a-f]{64}', check['log_sha256'])),
                f'{label}: invalid historical log fingerprint')
        if rejected:
            require(check['exit_code'] != 0 and bool(OWNERSHIP_DIAGNOSTIC.search(
                check.get('expected_ownership_diagnostic', ''))),
                f'{label}: missing required ownership rejection')
        else:
            require(check['exit_code'] == 0, f'{label}: receipt contains a failed check')


def verify_receipts(documents, original, compiler_info, source_root):
    rows = {row['module']: row for row in original['modules']}
    selected_names = [name for _, names in RECEIPTS for name in names]
    require(len(rows) == 20 and len(selected_names) == len(set(selected_names)) == 20
            and set(selected_names) == rows.keys(), 'Receipt selection must cover exactly all 20 modules')
    require(sorted(row['rank'] for row in rows.values()) == [620, 674, 779, 815, 818, 822, 823, 824, 826, 830, 832, 835, 836, 837, 839, 841, 876, 884, 886, 959],
            'Unexpected source ranks')
    ranks = {int(rank): (int(size), int(lines), path) for rank, size, lines, path in re.findall(
        r'^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s*$',
        (ROOT / 'translations/rankings/top1000.txt').read_text(), re.M)}
    audits = {}
    for module, row in rows.items():
        require(ranks.get(row['rank']) == (row['source_bytes'], row['source_lines'], row['source_path']),
                f'{module}: source rank differs from top1000.txt')
        require(digest(source_root / row['source_path']) == row['source_sha256'],
                f'{module}: pinned Rust source SHA-256 changed')
        audits[module] = audit(row, original, source_root)
    result = []
    receipt_records = []
    for path, chosen in RECEIPTS:
        document = documents[path]
        receipt_raw = (repo_path(ROOT, path)).read_bytes()
        require(json.loads(receipt_raw) == document, f'{path}: receipt changed after it was read')
        require(document['status'] == 'passed', f'{path}: receipt is not passing')
        require(document['source_revision'] == original['source_revision'], f'{path}: Rust revision differs')
        require(document['compiler'] == compiler_info, f'{path}: compiler identity differs')
        require(document['flags'] == FLAGS, f'{path}: ownership build flags differ')
        require(document.get('sanitizer_leak_detection') is None
                or document.get('sanitizer_leak_detection') is False,
                f'{path}: unexpected sanitizer policy')
        sanitized = document.get('sanitizer_leak_detection') is False
        records = {record['module']: record for record in document['modules']}
        require(len(records) == len(document['modules']) and set(chosen) <= records.keys(),
                f'{path}: duplicate or missing module records')
        require(records.keys() <= rows.keys(), f'{path}: unknown module in receipt')
        all_maps = {rows[name]['translation_map'] for name in records}
        chosen_maps = {rows[name]['translation_map'] for name in chosen}
        inputs = document['validation_inputs']
        require(inputs.keys() == SHARED_INPUTS | all_maps, f'{path}: receipt input set differs')
        verified_inputs = {}
        excluded_inputs = {}
        for input_path, expected_hash in inputs.items():
            if input_path in all_maps - chosen_maps:
                # The replaced systemspecs record is retained as historical evidence only.
                excluded_inputs[input_path] = expected_hash
                continue
            actual_path = GATE_SELECTION if input_path == relative(SELECTION) else repo_path(ROOT, input_path)
            require(digest(actual_path) == expected_hash, f'{path}: changed input {input_path}')
            verified_inputs[input_path] = expected_hash
        receipt_hash = sha256(receipt_raw)
        receipt_records.append(dict(path=path, sha256=receipt_hash,
            selected_modules=list(chosen), excluded_modules=sorted(records.keys() - set(chosen)),
            verified_input_sha256=verified_inputs, historical_excluded_input_sha256=excluded_inputs))
        for module in chosen:
            record = records[module]
            require(record['status'] == 'passed', f'{module}: module gate is not passing')
            for key, expected in audits[module].items():
                require(record[key] == expected, f'{module}: changed source audit field {key}')
            require(record['file_sha256'] == module_files(module), f'{module}: module files changed')
            require(record['local_dependency_sha256'] == dependency_fingerprints(module),
                    f'{module}: local dependency files changed')
            verify_check_coverage(record, sanitized)
            current = copy.deepcopy(record)
            current.update(receipt_path=path, receipt_sha256=receipt_hash,
                           individual_sanitizers=sanitized, gate_reused=True)
            result.append(current)
    return sorted(result, key=lambda item: item['rank']), receipt_records


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source-root', type=Path, default=ROOT / 'build/upstream')
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/top1000_gaps20_validation.json')
    parser.add_argument('--sanitizers', action='store_true')
    args = parser.parse_args()
    os.chdir(ROOT)
    require(__debug__, 'Run without Python -O: the shared source auditor uses assertions')
    output = args.output.resolve()
    report = dict(status='in_progress', validation_kind='verified_module_receipts_and_combined_smoke',
                  phase='receipt_verification', flags=FLAGS,
                  sanitizer_leak_detection=False if args.sanitizers else None,
                  individual_gates_rerun=False, modules=[], receipts=[], combined=None)

    def save():
        atomic_write(output, json_bytes(report))

    try:
        documents = {path: json.loads((repo_path(ROOT, path)).read_bytes()) for path, _ in RECEIPTS}
        original, current = preserve_gate_selection(documents)
        selection_before = SELECTION.read_bytes()
        compiler = Path(os.environ.get('V_COMPILER', ROOT / 'build/toolchain/v/v')).resolve()
        compiler_info = compiler_identity(compiler)
        records, receipts = verify_receipts(documents, original, compiler_info, args.source_root)
        require(EXAMPLE.is_file(), 'Combined smoke source is missing')
        example_files = {relative(path): digest(path)
                         for path in sorted(EXAMPLE.parent.rglob('*')) if path.is_file()}
        shared_inputs = {path: digest(repo_path(ROOT, path)) for path in SHARED_INPUTS - {relative(SELECTION)}}
        maps = {row['translation_map']: digest(repo_path(ROOT, row['translation_map'])) for row in original['modules']}
        collector_path = relative(Path(__file__))
        inputs = {**shared_inputs, **maps, collector_path: digest(__file__),
                  relative(GATE_SELECTION): digest(GATE_SELECTION), **example_files,
                  **{path: digest(repo_path(ROOT, path)) for path in (
                      'docs/top1000_gaps20_selection_proof.json',
                      'docs/top1000_gaps20_toolchain.json',
                      'docs/top1000_gaps20_licenses.json')}}
        report.update(source_revision=original['source_revision'], compiler=compiler_info,
            modules=records, receipts=receipts, validation_inputs=inputs,
            gate_selection=dict(path=relative(GATE_SELECTION), sha256=digest(GATE_SELECTION)),
            selection=dict(path=relative(SELECTION), before_sha256=sha256(selection_before)),
            phase='combined_smoke')
        save()
        build = ROOT / 'build/top1000_gaps20_validation/aggregate'
        (build / 'tmp').mkdir(parents=True, exist_ok=True)
        env = dict(os.environ, TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1',
                   V_C_ERROR_BUG_REPORT_DISABLED='1', ASAN_OPTIONS='detect_leaks=0:halt_on_error=1',
                   UBSAN_OPTIONS='halt_on_error=1')
        for key in ('VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                    'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER'):
            env[key] = ''
        checks = []
        report['combined'] = dict(status='in_progress', source_path=relative(EXAMPLE),
                                  source_sha256=digest(EXAMPLE), source_files_sha256=example_files,
                                  sanitizer_leak_detection=False if args.sanitizers else None,
                                  checks=checks)

        def run(command, label):
            started = time.monotonic()
            process = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
            text = process.stdout + process.stderr
            log = build / (label + '.log')
            log.write_text(text)
            bad_memory = re.search(
                r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:', text)
            check = dict(label=label, command=command, exit_code=process.returncode,
                         seconds=round(time.monotonic() - started, 3),
                         log_path=relative(log), log_sha256=sha256(text.encode()))
            checks.append(check)
            if process.returncode != 0 or bad_memory:
                report['failure'] = dict(label=label, output=text[-16000:])
                raise RuntimeError(label + '\n' + text[-16000:])
            save()
            print(label + ': passed', flush=True)

        binary = build / 'combined'
        run([str(compiler), *FLAGS, '-o', str(binary), str(EXAMPLE)], 'combined_compile')
        run([str(binary)], 'combined_run')
        binary.unlink()
        if args.sanitizers:
            sanitized_binary = Path(str(binary) + '_asan')
            run([str(compiler), *FLAGS, '-Os', '-cflags',
                 '-fsanitize=address,undefined -fno-omit-frame-pointer',
                 '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitized_binary),
                 str(EXAMPLE)], 'combined_asan_compile')
            run([str(sanitized_binary)], 'combined_asan_run')
            sanitized_binary.unlink()
        report['combined']['status'] = 'passed'
        report['phase'] = 'final_input_verification'
        require(SELECTION.read_bytes() == selection_before, 'Selection changed during aggregate checks')
        require(inputs == {path: digest(repo_path(ROOT, path)) for path in inputs},
                'Shared, mapping, collector, snapshot, or smoke inputs changed during aggregate checks')
        require(example_files == {relative(path): digest(path)
                                  for path in sorted(EXAMPLE.parent.rglob('*')) if path.is_file()},
                'Combined smoke files changed during aggregate checks')
        require(compiler_identity(compiler) == compiler_info, 'Compiler changed during aggregate checks')
        for receipt in receipts:
            require(digest(repo_path(ROOT, receipt['path'])) == receipt['sha256'],
                    'Historical receipt changed during aggregate checks: ' + receipt['path'])
        final_records, final_receipts = verify_receipts(documents, original, compiler_info, args.source_root)
        require(final_records == records and final_receipts == receipts,
                'Module evidence changed during aggregate checks')
        completed = copy.deepcopy(current)
        for row in completed['modules']:
            row['status'] = 'completed'
        require(without_status(completed) == without_status(original),
                'Completion must change only module status fields')
        completed_bytes = json_bytes(completed)
        report['selection'].update(sha256=sha256(completed_bytes), status='completed',
                                   only_module_status_fields_changed=True)
        report['validation_inputs'][relative(SELECTION)] = sha256(completed_bytes)
        report['totals'] = dict(
            modules=len(records), production_functions=sum(m['production_functions'] for m in records),
            production_comments=sum(m['production_comments'] for m in records),
            behavior_groups=sum(m['behavior_groups'] for m in records),
            reused_module_checks=sum(len(m['checks']) for m in records), combined_checks=len(checks),
            ownership_positive_controls=sum(m['ownership_positive_controls'] for m in records),
            ownership_rejections=sum(m['ownership_rejections'] for m in records),
            individually_sanitized_modules=sum(m['individual_sanitizers'] for m in records))
        report.update(status='passed', phase='completed')
        # All validation has succeeded before the only selection mutation.
        atomic_write(SELECTION, completed_bytes)
        try:
            save()
        except Exception:
            atomic_write(SELECTION, selection_before)
            raise
        print(json.dumps(dict(status='passed', report=relative(output), **report['totals']), indent=2))
    except Exception as error:
        report.update(status='failed', error=str(error))
        save()
        raise


if __name__ == '__main__':
    main()
