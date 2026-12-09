#!/usr/bin/env python3
"""Record completed translations and a disk-blocked combined sanitizer build.

This does not run tests or compiler builds, and does not convert a failed check
to a pass. It requires exact current evidence for all twenty module gates, the
successful normal combined build/run, and an ENOSPC sanitizer compile failure.
"""
from __future__ import annotations

import argparse
import copy
import json
import os
from pathlib import Path

import collect_top1000_tail20_validation as collector


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--report', type=Path,
                        default=collector.ROOT / 'docs/top1000_tail20_validation.json')
    parser.add_argument('--source-root', type=Path,
                        default=collector.ROOT / 'build/upstream_top1000_tail')
    args = parser.parse_args()
    os.chdir(collector.ROOT)
    check = collector.require
    check(__debug__, 'Run without Python -O: the shared source auditor uses assertions')
    report_path = args.report.resolve()
    prior_report_bytes = report_path.read_bytes()
    report = json.loads(prior_report_bytes)
    check(report['status'] in ('failed', 'partial'), 'Expected a failed or partially finalized aggregate')
    check(report['flags'] == collector.FLAGS, 'Aggregate ownership flags differ')
    check(report['individual_gates_rerun'] is False, 'Expected reuse of individual module gates')
    check(report['sanitizer_leak_detection'] is False, 'Unexpected sanitizer leak-detection policy')

    documents = {path: json.loads((collector.ROOT / path).read_bytes())
                 for path, _ in collector.RECEIPTS}
    check(collector.GATE_SELECTION.is_file(), 'Immutable original gate selection is missing')
    original, current = collector.preserve_gate_selection(documents)
    selection_before = collector.SELECTION.read_bytes()
    selection_before_hash = collector.sha256(selection_before)
    recorded_selection_hash = (report['selection']['sha256'] if report['status'] == 'partial'
                               else report['selection']['before_sha256'])
    check(selection_before_hash == recorded_selection_hash, 'Current selection fingerprint differs')
    check(report['gate_selection'] == dict(path=collector.relative(collector.GATE_SELECTION),
          sha256=collector.digest(collector.GATE_SELECTION)), 'Original selection fingerprint differs')

    compiler = Path(os.environ.get('V_COMPILER', collector.ROOT / 'build/toolchain/v/v')).resolve()
    compiler_info = collector.compiler_identity(compiler)
    check(report['compiler'] == compiler_info, 'Compiler binary, source identity or clean state changed')
    check(report['source_revision'] == original['source_revision'], 'Pinned Rust revision differs')
    records, receipts = collector.verify_receipts(documents, original, compiler_info, args.source_root)
    check(records == report['modules'], 'Module files, dependencies, mappings or source audits differ')
    check(receipts == report['receipts'], 'Historical receipt inputs or hashes differ')

    example_files = {collector.relative(path): collector.digest(path)
                     for path in sorted(collector.EXAMPLE.parent.rglob('*')) if path.is_file()}
    combined = report['combined']
    check(combined['source_path'] == collector.relative(collector.EXAMPLE)
          and combined['source_sha256'] == collector.digest(collector.EXAMPLE)
          and combined['source_files_sha256'] == example_files, 'Combined example sources changed')
    expected_inputs = (collector.SHARED_INPUTS - {collector.relative(collector.SELECTION)}) | {
        row['translation_map'] for row in original['modules']
    } | {collector.relative(Path(collector.__file__)), collector.relative(collector.GATE_SELECTION)} | set(example_files)
    if report['status'] == 'partial':
        expected_inputs.add(collector.relative(collector.SELECTION))
    check(set(report['validation_inputs']) == expected_inputs, 'Aggregate shared-input set differs')
    for path, expected_hash in report['validation_inputs'].items():
        check(collector.digest(collector.ROOT / path) == expected_hash, 'Changed aggregate input: ' + path)

    checks = {item['label']: item for item in combined['checks']}
    check(len(checks) == len(combined['checks']) and set(checks) == {
        'combined_compile', 'combined_run', 'combined_asan_compile'},
        'Expected successful normal checks and one blocked sanitizer compile, without a sanitizer run')
    build = collector.ROOT / 'build/top1000_tail20_validation/aggregate'
    binary = build / 'combined'
    expected_commands = {
        'combined_compile': [str(compiler), *collector.FLAGS, '-o', str(binary), str(collector.EXAMPLE)],
        'combined_run': [str(binary)],
        'combined_asan_compile': [str(compiler), *collector.FLAGS, '-Os', '-cflags',
            '-fsanitize=address,undefined -fno-omit-frame-pointer', '-ldflags',
            '-fsanitize=address,undefined', '-o', str(binary) + '_asan', str(collector.EXAMPLE)],
    }
    log_hashes = {}
    for label, item in checks.items():
        check(item['command'] == expected_commands[label], 'Unexpected recorded command: ' + label)
        log_path = build / (label + '.log')
        check(item['log_path'] == collector.relative(log_path), 'Unexpected log path: ' + label)
        log_hashes[collector.relative(log_path)] = collector.digest(log_path)
        check(log_hashes[collector.relative(log_path)] == item['log_sha256'], 'Changed check log: ' + label)
    check(checks['combined_compile']['exit_code'] == 0 and checks['combined_run']['exit_code'] == 0,
          'Normal combined ownership build/run did not pass')
    failed = checks['combined_asan_compile']
    failure_text = (collector.ROOT / failed['log_path']).read_text()
    check(failed['exit_code'] != 0 and 'No space left on device' in failure_text,
          'Sanitizer compile failure is not the required ENOSPC environment block')
    check(report['failure']['label'] == 'combined_asan_compile'
          and report['failure']['output'] == failure_text[-16000:], 'Recorded failure diagnostics changed')
    check(combined['sanitizer_leak_detection'] is False
          and combined['sanitizer_c_optimization'] == '-Os', 'Sanitizer configuration differs')

    # Nothing above re-executes a compile or a test. Keep every original check,
    # including its nonzero status, full log hash, command and diagnostic text.
    finalizer_path = collector.relative(Path(__file__))
    finalizer_hash = collector.digest(__file__)
    completed = copy.deepcopy(current)
    for row in completed['modules']:
        row['status'] = 'completed'
    check(collector.without_status(completed) == collector.without_status(original),
          'Translation completion must change only module status fields')
    completed_bytes = collector.json_bytes(completed)
    report.update(status='partial', phase='translations_completed_with_sanitizer_environment_block',
                  translation_status='completed')
    combined.update(status='partial', normal_status='passed', sanitizer_status='environment_blocked',
                    sanitizer_blocker=dict(kind='ENOSPC', check='combined_asan_compile',
                        log_path=failed['log_path'], log_sha256=failed['log_sha256'],
                        detail='Assembler could not write the instrumented object because the filesystem was full.'),
                    not_run=['combined_asan_run'])
    report['selection'].update(sha256=collector.sha256(completed_bytes), status='completed',
        only_module_status_fields_changed=True,
        completion_basis='All 20 translation ownership module gates and the normal combined smoke passed. '
                         'The additional combined sanitizer build is separately recorded as environment-blocked.')
    report['validation_inputs'][collector.relative(collector.SELECTION)] = collector.sha256(completed_bytes)
    report['totals'] = dict(
        modules=len(records), production_functions=sum(m['production_functions'] for m in records),
        production_comments=sum(m['production_comments'] for m in records),
        behavior_groups=sum(m['behavior_groups'] for m in records),
        reused_module_checks=sum(len(m['checks']) for m in records),
        combined_checks=len(checks), combined_checks_passed=2, combined_checks_environment_blocked=1,
        ownership_positive_controls=sum(m['ownership_positive_controls'] for m in records),
        ownership_rejections=sum(m['ownership_rejections'] for m in records),
        individually_sanitized_modules=sum(m['individual_sanitizers'] for m in records),
        individually_sanitized_behavior_groups=sum(m['behavior_groups'] for m in records if m['individual_sanitizers']))
    report['environment_block_finalization'] = dict(
        script=finalizer_path, script_sha256=finalizer_hash,
        prior_report_sha256=collector.sha256(prior_report_bytes),
        selection_before_sha256=selection_before_hash, original_selection_sha256=collector.digest(collector.GATE_SELECTION),
        input_verification='passed', tests_or_compiler_builds_rerun=False, verified_check_log_sha256=log_hashes)

    check(report_path.read_bytes() == prior_report_bytes, 'Aggregate changed during finalization')
    check(collector.SELECTION.read_bytes() == selection_before, 'Selection changed during finalization')
    check(collector.digest(__file__) == finalizer_hash, 'Finalizer changed during verification')
    for path, expected_hash in log_hashes.items():
        check(collector.digest(collector.ROOT / path) == expected_hash, 'Check log changed during finalization: ' + path)
    collector.atomic_write(collector.SELECTION, completed_bytes)
    try:
        collector.atomic_write(report_path, collector.json_bytes(report))
    except Exception:
        collector.atomic_write(collector.SELECTION, selection_before)
        raise
    print(json.dumps(dict(status=report['status'], translation_status=report['translation_status'],
                         sanitizer_status=combined['sanitizer_status'], report=collector.relative(report_path),
                         **report['totals']), indent=2))


if __name__ == '__main__':
    main()
