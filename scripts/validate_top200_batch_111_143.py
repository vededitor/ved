#!/usr/bin/env python3
"""Build all declarations, run behavior tests, and check ownership diagnostics.

Refresh the unmodified compiler with bash scripts/update_v.sh before running.
Use --module to validate completed modules independently.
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
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build/top200_batch_111_143"
MANIFEST = ROOT / 'translations/reports/top200_batch_111_143/source_manifest.json'
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")
ERROR = re.compile(r"^(.+?\.v):(\d+):(\d+): error: (.+)$", re.M)
RUNTIME_FAILURE = re.compile(r"AddressSanitizer:|ERROR: AddressSanitizer|runtime error:|double .*free\(\) detected")


def fingerprint(module: str) -> str:
    digest = hashlib.sha256()
    for path in sorted((repo_path(ROOT, module)).rglob("*")):
        if path.is_file():
            digest.update(str(path.relative_to(repo_path(ROOT, module))).encode() + b"\0")
            digest.update(path.read_bytes() + b"\0")
    return digest.hexdigest()


def run_command(command: list[str], log: Path, env: dict[str, str]) -> tuple[int, str]:
    try:
        # Different compilation modes can reuse a malformed generic Arc module
        # header in current V. Keep each invocation's compiler caches separate.
        with tempfile.TemporaryDirectory(prefix=f"{log.stem}_", dir=env["TMPDIR"]) as temporary:
            command_env = dict(env, TMPDIR=temporary)
            completed = subprocess.run(command, cwd=ROOT, env=command_env, text=True,
                                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600)
        code, output = completed.returncode, ANSI.sub("", completed.stdout)
    except subprocess.TimeoutExpired as error:
        output = error.stdout or ""
        if isinstance(output, bytes):
            output = output.decode(errors="replace")
        code, output = 124, output + "\nCompiler/run exceeded 600 seconds.\n"
    log.write_text(output)
    return code, output


def validate(module: str, compiler: str, env: dict[str, str], sanitize: bool) -> dict:
    destination = BUILD / module
    destination.mkdir(parents=True, exist_ok=True)
    temporary = destination / "tmp"
    temporary.mkdir(exist_ok=True)
    env = dict(env, TMPDIR=str(temporary))
    flags = ["-ownership", "-W", "-gc", "none", "-no-parallel", "-cc", "gcc",
             "-path", f"{ROOT}|@vlib|@vmodules"]
    sanitizers = ["-cflags", "-pipe -fsanitize=address,undefined -fno-omit-frame-pointer",
                  "-ldflags", "-fsanitize=address,undefined"] if sanitize else []
    result = {"module": module, "fingerprint": fingerprint(module), "production": {},
              "behavior": [], "ownership": [], "passed": True}
    command = [compiler, *flags, "-no-skip-unused", "-shared", "-o",
               str(destination / f"{module}.so"), repo_path(ROOT, module).as_posix()]
    code, output = run_command(command, destination / "production.log", env)
    result["production"] = {"command": command, "exit_code": code, "passed": code == 0}
    if code:
        print(output, flush=True)
        result["passed"] = False
        return result
    print(f"PRODUCTION_PASS {module}", flush=True)
    tests = sorted((repo_path(ROOT, module)).glob("*_test.v"))
    for source in tests:
        binary = destination / source.stem
        command = [compiler, *flags, *sanitizers, "-o", str(binary), str(source)]
        code, output = run_command(command, destination / f"{source.stem}_compile.log", env)
        item = {"file": str(source.relative_to(ROOT)), "compile_exit_code": code,
                "sanitizers": sanitize, "passed": False}
        if code == 0:
            code, output = run_command([str(binary)], destination / f"{source.stem}_run.log", env)
            item.update(run_exit_code=code, passed=code == 0 and not RUNTIME_FAILURE.search(output))
        result["behavior"].append(item)
        print(f"BEHAVIOR_{'PASS' if item['passed'] else 'FAIL'} {module} {source.name}", flush=True)
        if not item["passed"]:
            result["passed"] = False
            print(output, flush=True)
    fixtures = sorted((repo_path(ROOT, module) / "ownership_fixtures").glob("*.v.txt"))
    positives = negatives = 0
    for fixture in fixtures:
        text = fixture.read_text()
        markers = []
        for index, line in enumerate(text.splitlines(), 1):
            if "// expected-error:" in line:
                markers.append((index, line.split("expected-error:", 1)[1].strip()))
            elif "// ownership-error" in line:
                reason = "cannot return" if "escape" in fixture.stem else "use of moved value"
                markers.append((index, reason))
        target = destination / fixture.name.removesuffix(".txt")
        target.write_text(text)
        command = [compiler, *flags, "-check", str(target)]
        code, output = run_command(command, target.with_suffix(".log"), env)
        diagnostics = ERROR.findall(output)
        item = {"file": str(fixture.relative_to(ROOT)), "exit_code": code,
                "expected_diagnostics": markers, "diagnostics": diagnostics}
        if markers:
            negatives += 1
            expected = [entry for entry in diagnostics if Path(entry[0]).name == target.name
                        and any(int(entry[1]) == line and reason in entry[3]
                                for line, reason in markers)]
            all_markers_matched = all(
                any(int(entry[1]) == line and reason in entry[3] for entry in expected)
                for line, reason in markers
            )
            item["passed"] = (code not in (0, 124) and all_markers_matched
                              and len(expected) == len(diagnostics))
        else:
            positives += 1
            item["passed"] = code == 0
            # A successful ownership check alone cannot detect invalid C or
            # premature cleanup. Exercise the positive control natively too.
            if item["passed"]:
                binary = destination / f"{target.stem}_positive"
                native = [compiler, *flags, *sanitizers, "-o", str(binary), str(target)]
                code, output = run_command(native, destination / f"{target.stem}_native_compile.log", env)
                item.update(native_compile_exit_code=code, native_sanitizers=sanitize,
                            native_command=native, passed=code == 0)
                if item["passed"]:
                    code, output = run_command([str(binary)], destination / f"{target.stem}_native_run.log", env)
                    item.update(native_run_exit_code=code,
                                passed=code == 0 and not RUNTIME_FAILURE.search(output))
        result["ownership"].append(item)
        print(f"OWNERSHIP_{'PASS' if item['passed'] else 'FAIL'} {module} {fixture.name}", flush=True)
        if not item["passed"]:
            result["passed"] = False
            print(output, flush=True)
    if not tests or not positives or not negatives:
        result["passed"] = False
        result["missing_gate"] = {"behavior_suites": len(tests),
                                  "positive_controls": positives, "negative_cases": negatives}
    return result


def validate_combined(compiler: str, env: dict[str, str], sanitize: bool,
                     modules: list[str]) -> dict:
    destination = BUILD / "combined"
    temporary = destination / "tmp"
    temporary.mkdir(parents=True, exist_ok=True)
    env = dict(env, TMPDIR=str(temporary))
    source = ROOT / "examples/top200_batch_111_143/main.v"
    binary = destination / ("combined_asan" if sanitize else "combined")
    flags = ["-ownership", "-W", "-gc", "none", "-no-parallel", "-cc", "gcc",
             "-path", f"{ROOT}|@vlib|@vmodules", "-no-skip-unused"]
    # Stream GCC assembly to the assembler: all ten modules with debug and
    # sanitizers otherwise need a large temporary assembly file.
    if sanitize:
        flags += ["-g", "-cflags", "-pipe -fsanitize=address,undefined -fno-omit-frame-pointer",
                  "-ldflags", "-fsanitize=address,undefined"]
    command = [compiler, *flags, "-o", str(binary), str(source)]
    code, output = run_command(command, destination / "compile.log", env)
    result = {"source": str(source.relative_to(ROOT)), "command": command,
              "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
              "module_fingerprints": {module: fingerprint(module) for module in modules},
              "compile_exit_code": code, "sanitizers": sanitize,
              "leak_detection": False, "passed": False}
    if code == 0:
        code, output = run_command([str(binary)], destination / "run.log", env)
        result.update(run_exit_code=code, passed=code == 0 and not RUNTIME_FAILURE.search(output))
    print(f"COMBINED_{'PASS' if result['passed'] else 'FAIL'}", flush=True)
    if not result["passed"]:
        print(output, flush=True)
    (destination / "validation.json").write_text(json.dumps(result, indent=2) + "\n")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--module", action="append", help="One batch module; repeatable.")
    parser.add_argument("--sanitizers", action="store_true", help="Run focused tests with ASan and UBSan.")
    parser.add_argument("--combined-only", action="store_true",
                        help="Only link and run the executable importing all ten modules.")
    args = parser.parse_args()
    available = [entry["module"] for entry in json.loads(MANIFEST.read_text())["modules"]]
    if args.combined_only and args.module:
        parser.error("--combined-only cannot be combined with --module")
    selected = [] if args.combined_only else list(dict.fromkeys(args.module or available))
    if any(module not in available for module in selected):
        parser.error("Every --module must be in this batch's source manifest")
    compiler = os.environ.get("V_COMPILER", str(ROOT / "build/toolchain/v/v"))
    BUILD.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/tmp").mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(ROOT / "build/tmp"), NO_COLOR="1",
               ASAN_OPTIONS="detect_leaks=0:abort_on_error=1",
               UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
    version = subprocess.check_output([compiler, "-version"], text=True, env=env).strip()
    source = Path(compiler).resolve().parent
    revision = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    clean = subprocess.run(["git", "-C", str(source), "diff", "--quiet"]).returncode == 0
    clean = clean and subprocess.run(["git", "-C", str(source), "diff", "--cached", "--quiet"]).returncode == 0
    if not clean:
        parser.error("The V compiler checkout has modifications; use unmodified upstream V.")
    results = []
    for module in selected:
        result = validate(module, compiler, env, args.sanitizers)
        results.append(result)
        (BUILD / f"{module}_validation.json").write_text(json.dumps(
            {"compiler_version": version, "compiler_source_revision": revision,
             "compiler_unmodified": clean, **result}, indent=2) + "\n")
    report = {"compiler_version": version, "compiler_source_revision": revision,
              "compiler_unmodified": clean, "selected_modules": selected,
              "sanitizers": args.sanitizers, "results": results,
              "passed": all(item["passed"] for item in results)}
    if not args.module:
        report["combined"] = validate_combined(compiler, env, args.sanitizers, available)
        report["passed"] = report["passed"] and report["combined"]["passed"]
    (BUILD / "validation.json").write_text(json.dumps(report, indent=2) + "\n")
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
