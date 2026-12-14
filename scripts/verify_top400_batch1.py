#!/usr/bin/env python3
"""Validate the ten selected ranked sources from top400 using unmodified upstream V.

The shell entry point refreshes upstream unless V_COMPILER is supplied. Set
V_SOURCE_ROOT to the matching compiler checkout and ZED_SOURCE_DIR to the pinned
Rust checkout. --plan performs no builds. Native fixtures exercise typed adapters;
these gates do not claim live native GPUI, service or platform integration.
"""
from repository_layout import repo_path
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "top400_batch1"
MODULES = ['linuxsandbox', 'predictioncli', 'uiscrollbar', 'acpconnection', 'devcontainerclient', 'vimsearch', 'openairesponses', 'threadworktreearchive', 'commandpalette', 'workspacedock']
SOURCE_REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
SOURCE_SUFFIXES = {".v", ".sql", ".hlsl", ".metal", ".wgsl", ".c", ".h", ".m", ".mm"}
SANITIZER_ENV = {"ASAN_OPTIONS": "detect_leaks=0:halt_on_error=1", "UBSAN_OPTIONS": "halt_on_error=1"}
FAILURE_PATTERN = re.compile(
    r"double string\.free\(\) detected|AddressSanitizer|UndefinedBehaviorSanitizer|"
    r"runtime error:|V panic:|FAIL\s+\[|(?m:^.*:\d+:\d+: (?:error|warning|notice):)"
)
SMOKE_SOURCE = "module main\nimport modules.sandbox.linuxsandbox\nimport modules.agent.edit_prediction.predictioncli\nimport modules.ui.uiscrollbar\nimport modules.agent.acp.acpconnection\nimport modules.project.devcontainerclient\nimport modules.vim.vimsearch\nimport modules.llm.providers.openairesponses\nimport modules.agent.threadworktreearchive\nimport modules.ui.commandpalette\nimport modules.workspace.workspacedock\nfn main() {\n    absent := linuxsandbox.optional_field('-'.to_owned())\n    assert absent.len == 0\n    assert predictioncli.TeacherBackend.gpt55.model_name() == 'gpt-5.5'\n    assert uiscrollbar.visibility_for_autohide().set_delta(1, false).kind == .hidden\n    models := acpconnection.AgentModelList{}\n    assert models.is_empty()\n    content := devcontainerclient.SettingsContent{}\n    settings := devcontainerclient.settings_from_content(&content)\n    assert !settings.use_podman\n    assert vimsearch.Direction.next.opposite() == .previous\n    text := openairesponses.shared_text('owned'.to_owned())\n    assert *text.get() == 'owned'\n    drop_owned(text)\n    assert threadworktreearchive.archived_worktree_ref_name(7) == 'refs/archived-worktrees/7'\n    assert commandpalette.placeholder_text() == 'Execute a command...'\n    assert workspacedock.DockPosition.bottom.axis() == .vertical\n    assert workspacedock.DockPosition.bottom.label() == 'Bottom'\n    println('top400 batch1 smoke passed')\n}\n"


def selected_modules(values):
    unknown = sorted(set(values) - set(MODULES))
    if unknown:
        raise ValueError(f"Unknown batch modules: {', '.join(unknown)}")
    duplicates = sorted(module for module in set(values) if values.count(module) > 1)
    if duplicates:
        raise ValueError(f"Duplicate batch modules: {', '.join(duplicates)}")
    return [module for module in MODULES if not values or module in values]


def module_hashes(module, declared):
    files = [path for path in (repo_path(ROOT, module)).rglob("*")
             if path.is_file() and path.suffix in SOURCE_SUFFIXES]
    for relative in declared:
        path = (repo_path(ROOT, relative)).resolve()
        if not path.is_relative_to(ROOT):
            raise RuntimeError(f"Manifest path is outside repository: {relative}")
        files.append(path)
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(set(files))}


def frozen_module_snapshot(module):
    metadata = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
    if metadata["source_revision"] != SOURCE_REVISION:
        raise RuntimeError(f"Unexpected Rust revision for {module}")
    declared = metadata.get("validated_files_sha256", {})
    hashes = module_hashes(module, declared)
    for relative, expected in declared.items():
        if hashes.get(relative) != expected:
            raise RuntimeError(f"Source changed after module validation: {relative}")
    return metadata, hashes, declared


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("modules", nargs="*", help="Optional module subset; default is all ten")
    parser.add_argument("--plan", action="store_true", help="Print the gate plan without building or refreshing V")
    parser.add_argument("--resume", action="store_true", help="Reuse completed module gates only when all source and compiler hashes still match")
    parser.add_argument("--allow-pending", action="store_true", help="Checkpoint gates for frozen modules while other selected modules are still being translated; never marks the batch passed")
    args = parser.parse_args()
    try:
        selected = selected_modules(args.modules)
    except ValueError as error:
        parser.error(str(error))
    full_batch = set(selected) == set(MODULES)
    tag = "__".join(selected)
    if args.plan:
        print(json.dumps({"modules": selected, "full_batch": full_batch,
                          "per_module": ["production_no_skip_unused_shared", "normal_behavior", "asan_ubsan_behavior", "frozen_hash_check"],
                          "combined_native_and_asan_ubsan": full_batch,
                          "source_audit": True, "ownership_cases": 2 * len(selected),
                          "positive_native_controls": len(selected)}, indent=2))
        return
    compiler_name = os.environ.get("V_COMPILER", "v")
    compiler = Path(shutil.which(compiler_name) or compiler_name).resolve()
    if not compiler.is_file():
        raise SystemExit(f"Compiler not found: {compiler}; use scripts/build_top400_batch1.sh")
    source = Path(os.environ.get("V_SOURCE_ROOT", str(compiler.parent))).resolve()
    environment = os.environ.copy()
    temporary = Path(environment.get("TMPDIR", str(OUT / "tmp"))).resolve()
    if not temporary.is_dir() or not os.access(temporary, os.W_OK):
        temporary = OUT / "tmp"
        temporary.mkdir(parents=True, exist_ok=True)
    environment.update(TMPDIR=str(temporary), V_COMPILER=str(compiler), V_SOURCE_ROOT=str(source))
    OUT.mkdir(parents=True, exist_ok=True)

    def compiler_git(*arguments):
        return subprocess.check_output(["git", "-C", str(source), *arguments], text=True).strip()

    revision = compiler_git("rev-parse", "HEAD")
    modified = bool(compiler_git("diff", "HEAD", "--name-only"))
    if modified:
        raise SystemExit("The compiler source has tracked modifications")
    version = subprocess.check_output([str(compiler), "-version"], env=environment, text=True).strip()
    reported_hash = re.search(r"\b([0-9a-f]{7,40})\s*$", version)
    if reported_hash and not revision.startswith(reported_hash.group(1)):
        raise SystemExit(f"Compiler version {version!r} does not match V_SOURCE_ROOT {revision}")
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals", "-cc", "gcc", "-no-parallel", "-path", f"{ROOT}|@vlib|@vmodules"]
    sanitized = ["-g", "-cflags", "-fsanitize=address,undefined -fno-omit-frame-pointer", "-ldflags", "-fsanitize=address,undefined"]
    report = {"compiler": {"version": version, "revision": revision, "source_modified": modified,
                           "ownership_enabled": True, "path": str(compiler), "source_root": str(source),
                           "binary_sha256": hashlib.sha256(compiler.read_bytes()).hexdigest()},
              "source_revision": SOURCE_REVISION, "selection": selected, "full_batch": full_batch,
              "sanitizer_environment": SANITIZER_ENV, "leak_detection": False,
              "modules": [], "steps": [], "passed": False}
    report_path = OUT / ("results.json" if full_batch else f"focused_results_{tag}.json")
    completed = {}
    frozen = {}
    if args.resume:
        if not report_path.is_file():
            raise RuntimeError("No previous validation report to resume")
        previous = json.loads(report_path.read_text())
        if previous.get("selection") != selected or previous.get("source_revision") != SOURCE_REVISION:
            raise RuntimeError("Previous validation used a different source selection")
        if previous.get("compiler") != report["compiler"]:
            raise RuntimeError("Previous validation used a different compiler or compiler binary")
        if previous.get("sanitizer_environment") != SANITIZER_ENV:
            raise RuntimeError("Previous validation used different sanitizer settings")
        archive = OUT / ("previous_attempt_" + hashlib.sha256(report_path.read_bytes()).hexdigest()[:12] + ".json")
        archive.write_bytes(report_path.read_bytes())
        for item in previous.get("modules", []):
            module = item["module"]
            labels = [f"{module}_production", f"{module}_behavior_test_build", f"{module}_behavior_test_run",
                      f"{module}_behavior_test_sanitizer_build", f"{module}_behavior_test_sanitizer_run"]
            verified = [step for step in previous.get("steps", []) if step["label"] in labels and step.get("passed")]
            if len(verified) == len(labels) and all(item.get(key) for key in
                    ("production_passed", "behavior_passed", "address_sanitizer_passed", "undefined_behavior_sanitizer_passed")):
                _, hashes, declared = frozen_module_snapshot(module)
                if item["validated_files_sha256"] != hashes:
                    raise RuntimeError(f"Cannot resume changed module sources: {module}")
                completed[module] = item
                frozen[module] = (hashes, declared)
                # Preserve every verified record before a new gate can fail,
                # including modules later than the failing module in selection.
                report["modules"].append(item)
                report["steps"].extend(verified)
        report["resumed_from"] = str(archive.relative_to(ROOT))
        report["previous_failed_steps"] = [step for step in previous.get("steps", []) if not step.get("passed")]
        report["reuse_policy"] = "Only completed native module gates; exact module, compiler source and compiler binary hashes are checked before reuse. Combined imports, source audit and ownership controls run again."

    def save():
        report["modules"].sort(key=lambda item: selected.index(item["module"]))
        report_path.write_text(json.dumps(report, indent=2) + "\n")

    def step(label, command, *, log_name=None, extra_env=None, timeout=600, expected_diagnostic_json=False):
        log = OUT / (log_name or f"{label}.log")
        actual_env = dict(environment, **(extra_env or {}))
        start = time.monotonic()
        timed_out = False
        try:
            run = subprocess.run(command, cwd=ROOT, env=actual_env, text=True,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
            output, code = run.stdout, run.returncode
        except subprocess.TimeoutExpired as error:
            output = error.stdout or ""
            if isinstance(output, bytes):
                output = output.decode(errors="replace")
            output += f"\nGate timed out after {timeout} seconds\n"
            code, timed_out = 124, True
        log.write_text(output)
        diagnostic = bool(FAILURE_PATTERN.search(output)) and not expected_diagnostic_json
        record = {"label": label, "command": command, "environment": {"TMPDIR": str(temporary), **(extra_env or {})},
                  "exit_code": code, "timed_out": timed_out, "duration_seconds": round(time.monotonic()-start, 3),
                  "runtime_failure_diagnostic": diagnostic, "log": str(log.relative_to(ROOT)),
                  "passed": code == 0 and not diagnostic}
        report["steps"].append(record)
        save()
        if not record["passed"]:
            print(output, end="", flush=True)
            raise RuntimeError(f"{label} failed; see {log}")
        print(f"PASS {label}", flush=True)
        return output

    save()
    print(f"Compiler: {version} ({revision}), unmodified", flush=True)
    pending = []
    for module in selected:
        metadata_path = repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))
        if args.allow_pending and (not metadata_path.is_file() or json.loads(metadata_path.read_text()).get("validation", {}).get("status") != "passed"):
            pending.append(module)
            print(f"PENDING {module}: no frozen passed module manifest", flush=True)
            continue
        metadata, hashes, declared = frozen_module_snapshot(module)
        frozen[module] = (hashes, declared)
        if module in completed:
            if completed[module]["validated_files_sha256"] != hashes:
                raise RuntimeError(f"Cannot resume changed module sources: {module}")
            save()
            print(f"REUSE {module}: native gates passed with identical source/compiler hashes", flush=True)
            continue
        step(f"{module}_production", [str(compiler), *flags, "-no-skip-unused", "-shared", "-o", str(OUT / f"lib{module}.so"), repo_path(ROOT, module).as_posix()])
        test_files = sorted((repo_path(ROOT, module)).glob("*_test.v"))
        if not test_files:
            raise RuntimeError(f"No focused behavior tests for {module}")
        tests = []
        for test in test_files:
            label = f"{module}_{test.stem}"
            binary = OUT / label
            step(f"{label}_build", [str(compiler), *flags, "-o", str(binary), str(test)])
            step(f"{label}_run", [str(binary)], timeout=60)
            sanitizer_binary = OUT / f"{label}_sanitized"
            step(f"{label}_sanitizer_build", [str(compiler), *flags, *sanitized, "-o", str(sanitizer_binary), str(test)])
            step(f"{label}_sanitizer_run", [str(sanitizer_binary)], extra_env=SANITIZER_ENV, timeout=60)
            tests.extend(re.findall(r"^fn (test_\w+)\(", test.read_text(), re.M))
        if not tests or len(tests) != len(set(tests)):
            raise RuntimeError(f"Missing or duplicate focused test names in {module}")
        report["modules"].append({"rank": metadata["rank"], "module": module, "source_path": metadata["source_path"],
                                  "production_passed": True, "behavior_passed": True,
                                  "address_sanitizer_passed": True, "undefined_behavior_sanitizer_passed": True,
                                  "behavior_groups": len(tests), "address_sanitizer_groups": len(tests),
                                  "undefined_behavior_sanitizer_groups": len(tests), "behavior_cases": tests,
                                  "validated_files_sha256": hashes})
        save()
    if pending:
        for module, (before, declared) in frozen.items():
            if module_hashes(module, declared) != before:
                raise RuntimeError(f"Module source changed while gates ran: {module}")
        if compiler_git("rev-parse", "HEAD") != revision or compiler_git("diff", "HEAD", "--name-only"):
            raise RuntimeError("Compiler source changed while checkpoint gates ran")
        if hashlib.sha256(compiler.read_bytes()).hexdigest() != report["compiler"]["binary_sha256"]:
            raise RuntimeError("Compiler binary changed while checkpoint gates ran")
        report["pending_modules"] = pending
        report["checkpoint_only"] = True
        report["frozen_hashes_verified"] = True
        save()
        print(f"Checkpoint saved; batch remains incomplete: {', '.join(pending)}", flush=True)
        return
    if full_batch:
        smoke = OUT / "smoke"
        smoke.mkdir(exist_ok=True)
        (smoke / "main.v").write_text(SMOKE_SOURCE)
        report["combined_source_sha256"] = hashlib.sha256(SMOKE_SOURCE.encode()).hexdigest()
        combined = OUT / "combined"
        step("combined_build", [str(compiler), *flags, "-no-skip-unused", "-o", str(combined), str(smoke)])
        report["combined_output"] = step("combined_run", [str(combined)], timeout=60).strip()
        combined_sanitized = OUT / "combined_sanitized"
        step("combined_sanitizer_build", [str(compiler), *flags, *sanitized, "-no-skip-unused", "-o", str(combined_sanitized), str(smoke)])
        report["combined_sanitizer_output"] = step("combined_sanitizer_run", [str(combined_sanitized)], extra_env=SANITIZER_ENV, timeout=60).strip()
    source_dir = Path(os.environ.get("ZED_SOURCE_DIR", str(ROOT.parent / "zed-upstream"))).resolve()
    audit = [sys.executable, "scripts/audit_top400_batch1.py", str(source_dir)]
    for module in selected:
        audit.extend(["--module", module])
    audit_log = "source_audit_full.log" if full_batch else f"source_audit_focused_{tag}.log"
    report["source_audit"] = json.loads(step("source_audit", audit, log_name=audit_log))
    if not report["source_audit"].get("passed"):
        raise RuntimeError("Source audit reported failure")
    ownership_log = "ownership_rejections_full.log" if full_batch else f"ownership_rejections_focused_{tag}.log"
    report["ownership_rejections"] = json.loads(step("ownership_rejections", [sys.executable, "scripts/check_top400_batch1_ownership.py", *selected], log_name=ownership_log, timeout=1200, expected_diagnostic_json=True))
    if not report["ownership_rejections"].get("passed"):
        raise RuntimeError("Ownership checks reported failure")
    for module, (before, declared) in frozen.items():
        if module_hashes(module, declared) != before:
            raise RuntimeError(f"Module source changed while gates ran: {module}")
    if compiler_git("rev-parse", "HEAD") != revision or compiler_git("diff", "HEAD", "--name-only"):
        raise RuntimeError("Compiler source changed while gates ran")
    if hashlib.sha256(compiler.read_bytes()).hexdigest() != report["compiler"]["binary_sha256"]:
        raise RuntimeError("Compiler binary changed while gates ran")
    report["frozen_hashes_verified"] = True
    report["normal_behavior_groups"] = sum(item["behavior_groups"] for item in report["modules"])
    report["address_sanitizer_groups"] = sum(item["address_sanitizer_groups"] for item in report["modules"])
    report["undefined_behavior_sanitizer_groups"] = sum(item["undefined_behavior_sanitizer_groups"] for item in report["modules"])
    report["passed"] = True
    save()
    print(f"Results: {report_path}", flush=True)


if __name__ == "__main__":
    main()
