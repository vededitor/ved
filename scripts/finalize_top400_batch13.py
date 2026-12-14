#!/usr/bin/env python3
"""Verify frozen batch13 receipts and link/run the four complete ports and the explicitly partial harness together.

Run validate_top400_batch13.py --sanitizers first, publish its module receipts
under docs/, and then run this script with V_COMPILER pointing to that same
unmodified upstream V compiler. No previously recorded success is trusted
without comparing its complete inputs, source map, and compiler identity.
"""
from __future__ import annotations

from repository_layout import in_module, repo_path
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

from validate_top400_batch13 import (
    ROOT, OUT, SANITIZER_FLAGS, SUPPORT_FILES, audit, compiler_identity,
    run, sha256, validation_inputs,
)


def files_in(directory: Path) -> dict[str, str]:
    return {
        str(path.relative_to(ROOT)): sha256(path)
        for path in sorted(directory.rglob("*"))
        if path.is_file() and path.name != ".DS_Store" and "__pycache__" not in path.parts
    }


def verify_receipts(manifest: dict, compiler: dict) -> tuple[list[dict], dict[str, str]]:
    receipts = []
    all_inputs = {}
    for row in manifest["modules"]:
        name = row["module"]
        receipt_path = repo_path(ROOT, f"docs/top400_batch13_{name}_validation.json")
        receipt = json.loads(receipt_path.read_text())
        assert receipt["module"] == name and receipt["rank"] == row["rank"]
        assert receipt["passed"] and all(check["passed"] for check in receipt["checks"]), name
        assert receipt["source_map_completed"], name
        assert receipt["behavior_groups"] > 0, name
        assert receipt["sanitized_behavior_groups"] == receipt["behavior_groups"], name
        assert receipt["negative_ownership_fixtures"] > 0, name
        assert receipt["positive_ownership_fixtures"] > 0, name
        assert receipt["sanitized_positive_ownership_fixtures"] == receipt["positive_ownership_fixtures"], name
        assert receipt.get("sanitized_runtime_ownership_guards", 0) == receipt.get("runtime_ownership_guards", 0), name
        for key, value in compiler.items():
            assert receipt[key] == value, (name, key)
        current = files_in(repo_path(ROOT, name))
        assert current == receipt["files_sha256"], (name, "module files changed after validation")
        mapping = repo_path(ROOT, f"docs/{name}_translation.json")
        assert sha256(mapping) == receipt["source_map_sha256"], name
        spec = json.loads(mapping.read_text())
        assert spec["status"] == "completed", name
        assert spec["native_lifetime_tests"] == receipt["native_lifetime_tests"], name
        inputs = validation_inputs(row)
        for key, value in inputs.items():
            assert receipt[key] == value, (name, key, "changed validation inputs")
        assert audit(row, manifest["source_revision"]) == receipt["audit"], name
        for values in [current, inputs["local_dependency_files_sha256"], inputs["validation_support_sha256"]]:
            for path, digest in values.items():
                assert path not in all_inputs or all_inputs[path] == digest, path
                all_inputs[path] = digest
        all_inputs[str(mapping.relative_to(ROOT))] = sha256(mapping)
        all_inputs[str(receipt_path.relative_to(ROOT))] = sha256(receipt_path)
        receipts.append(receipt)
        print(f"{name}: frozen module, dependency, support, compiler and source identities verified", flush=True)
    return receipts, all_inputs


def combined_gate(compiler: Path, identity: dict, manifest: dict, input_hashes: dict,
                  input_directories: set[str]) -> dict:
    source = ROOT / "examples/top400_batch13"
    source_files = files_in(source)
    assert source_files, "missing combined executable"
    imports = set()
    for path in source.glob("*.v"):
        imports.update(re.findall(r"(?m)^import\s+([a-z_]\w*)\b", path.read_text()))
    assert {row["module"] for row in manifest["modules"]} <= imports, "combined executable must import all four complete ports and the explicitly partial harness"
    all_inputs = dict(input_hashes, **source_files)
    for path in ["docs/top400_batch13_selection.json", "scripts/finalize_top400_batch13.py"]:
        all_inputs[path] = sha256(repo_path(ROOT, path))
    directory_files = {
        name: {path: digest for path, digest in all_inputs.items() if in_module(path, name)}
        for name in input_directories | {"examples/top400_batch13"}
    }
    assert all(files_in(repo_path(ROOT, name)) == files for name, files in directory_files.items()), \
        "input directory changed before combined compilation"

    out = OUT / "combined"
    (out / "tmp").mkdir(parents=True, exist_ok=True)
    environment = dict(os.environ, TMPDIR=str(out / "tmp"))
    flags = [compiler, "-ownership", "-no-skip-unused", "-enable-globals", "-no-parallel",
             "-cc", "gcc", "-gc", "none", "-nocache", "-path", f"{ROOT}|@vlib|@vmodules"]
    result = {
        "compiler_revision": identity["compiler_revision"],
        "native_adapters_invoked": False,
        "all_production_declarations_linked": False,
        "smoke_ran": False,
        "asan_ubsan_passed": False,
        "files_sha256": all_inputs,
    }
    for sanitized in [False, True]:
        suffix = "_sanitized" if sanitized else ""
        executable = out / ("smoke" + suffix)
        env = dict(environment)
        if sanitized:
            env.update(ASAN_OPTIONS="detect_leaks=0:halt_on_error=1",
                       UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
        code, _ = run(flags + (SANITIZER_FLAGS if sanitized else []) + ["-o", executable, source],
                      out / ("build" + suffix + ".log"), env)
        if code == 0:
            if not sanitized:
                result["all_production_declarations_linked"] = True
            code, _ = run([executable], out / ("run" + suffix + ".log"), env)
        result["asan_ubsan_passed" if sanitized else "smoke_ran"] = code == 0
        if code:
            break
    result["unchanged_validation_inputs"] = all(sha256(repo_path(ROOT, path)) == digest for path, digest in all_inputs.items())
    result["unchanged_input_file_sets"] = all(files_in(repo_path(ROOT, name)) == files for name, files in directory_files.items())
    result["unchanged_unmodified_compiler"] = compiler_identity(compiler) == identity
    result["passed"] = all(result[key] for key in [
        "all_production_declarations_linked", "smoke_ran", "asan_ubsan_passed",
        "unchanged_validation_inputs", "unchanged_input_file_sets", "unchanged_unmodified_compiler",
    ])
    (out / "validation.json").write_text(json.dumps(result, indent=2) + "\n")
    assert result["passed"], "combined executable failed; inspect build/top400_batch13/combined logs"
    return result


def verify_partial_receipt(manifest: dict, compiler: dict) -> tuple[dict, dict[str, str]]:
    from validate_top400_batch13_partial import audit as audit_partial
    from validate_top400_batch13_partial import validation_inputs as partial_inputs

    row, = manifest['partial_sources']
    name = row['module']
    receipt_path = repo_path(ROOT, f'docs/top400_batch13_{name}_validation.json')
    receipt = json.loads(receipt_path.read_text())
    assert receipt['module'] == name and receipt['rank'] == row['rank'] == 128
    assert receipt['passed'] and all(check['passed'] for check in receipt['checks'])
    assert receipt['source_status'] == 'incomplete' and not receipt['full_source_coverage']
    assert not receipt['source_map_completed']
    assert receipt['behavior_groups'] > 0
    assert receipt['sanitized_behavior_groups'] == receipt['behavior_groups']
    assert receipt['negative_ownership_fixtures'] > 0
    assert receipt['positive_ownership_fixtures'] > 0
    assert receipt['sanitized_positive_ownership_fixtures'] == receipt['positive_ownership_fixtures']
    assert receipt['native_lifetime_tests']
    assert all(receipt[key] == value for key, value in compiler.items())
    current = files_in(repo_path(ROOT, name))
    assert current == receipt['files_sha256']
    mapping = repo_path(ROOT, f'docs/{name}_translation.json')
    assert sha256(mapping) == receipt['source_map_sha256']
    spec = json.loads(mapping.read_text())
    assert spec['status'] == 'incomplete'
    assert spec['native_lifetime_tests'] == receipt['native_lifetime_tests']
    inputs = partial_inputs()
    assert all(receipt[key] == value for key, value in inputs.items())
    assert audit_partial(row, manifest['source_revision']) == receipt['audit']
    all_inputs = {}
    for values in [current, inputs['local_dependency_files_sha256'], inputs['validation_support_sha256']]:
        for path, digest in values.items():
            assert path not in all_inputs or all_inputs[path] == digest
            all_inputs[path] = digest
    all_inputs[str(mapping.relative_to(ROOT))] = sha256(mapping)
    all_inputs[str(receipt_path.relative_to(ROOT))] = sha256(receipt_path)
    print(f'{name}: explicitly partial source scope and frozen validation inputs verified', flush=True)
    return receipt, all_inputs


def main() -> None:
    if not __debug__:
        raise RuntimeError("Validation requires Python assertions.")
    os.chdir(ROOT)
    manifest = json.loads((ROOT / 'translations/reports/top400_batch13_selection.json').read_text())
    assert manifest["status"] == "completed"
    assert manifest["completed_source_count"] == manifest["selected_source_count"] == 4
    assert len(manifest["modules"]) == 4
    assert len({row["source_path"] for row in manifest["modules"]}) == 4
    assert all(row["status"] == "completed" and 1 <= row["rank"] <= 300 for row in manifest["modules"])
    assert manifest['remaining_source_count'] == 5
    assert not manifest['full_remaining_scope_completed']
    compiler = Path(os.environ.get("V_COMPILER", str(ROOT / "build/toolchain/v/v"))).resolve()
    identity = compiler_identity(compiler)
    assert identity["compiler_source_unmodified"]
    receipts, inputs = verify_receipts(manifest, identity)
    partial, partial_hashes = verify_partial_receipt(manifest, identity)
    for path, digest in partial_hashes.items():
        assert path not in inputs or inputs[path] == digest
        inputs[path] = digest
    directories = {row["module"] for row in manifest["modules"]}
    directories.update(name for receipt in receipts for name in receipt["local_dependencies"])
    directories.add(partial['module'])
    directories.update(partial['local_dependencies'])
    combined_manifest = dict(manifest, modules=[*manifest['modules'], *manifest['partial_sources']])
    combined = combined_gate(compiler, identity, combined_manifest, inputs, directories)
    totals = {
        "modules": len(receipts),
        "production_functions": sum(receipt["audit"]["functions"] for receipt in receipts),
        "comment_tokens": sum(receipt["audit"]["comments"] for receipt in receipts),
        "production_section_lines": sum(row["production_lines"] for row in manifest["modules"]),
        "named_native_lifetime_tests": sum(len(receipt["native_lifetime_tests"]) for receipt in receipts),
    }
    for key in ["behavior_groups", "sanitized_behavior_groups", "negative_ownership_fixtures",
                "positive_ownership_fixtures", "sanitized_positive_ownership_fixtures",
                "runtime_ownership_guards", "sanitized_runtime_ownership_guards"]:
        totals[key] = sum(receipt.get(key, 0) for receipt in receipts)
    report = {
        **identity,
        "source_revision": manifest["source_revision"],
        "validation_mode": "frozen-input per-module gates followed by a combined ownership executable",
        "sanitizers": {"enabled": True, "leak_detection": False,
                       "native_lifetime_tests": "explicitly named and counted in each module receipt"},
        "local_dependencies": sorted({name for receipt in receipts for name in receipt["local_dependencies"]}),
        "modules": receipts,
        "partial_modules": [partial],
        "complete_source_count": 4,
        "partial_source_count": 1,
        "full_remaining_scope_completed": False,
        "completion_scope": "Four existing ports completed; the sandbox harness remains explicitly incomplete",
        "combined": combined,
        "totals": totals,
        "passed": True,
    }
    target = ROOT / 'translations/validation/top400_batch13_validation.json'
    target.write_text(json.dumps(report, indent=2) + "\n")
    (OUT / "validation.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({"passed": True, "totals": totals, "partial_source_count": 1,
                      "full_remaining_scope_completed": False,
                      "report": str(target.relative_to(ROOT))}, indent=2))


if __name__ == "__main__":
    main()
