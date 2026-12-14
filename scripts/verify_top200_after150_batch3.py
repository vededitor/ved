#!/usr/bin/env python3
"""Compile all production bodies, run behavior suites, and record exact evidence.

Use build_top200_after150_batch3.sh to refresh/build upstream V automatically.
V_COMPILER may instead point to an already prepared ownership-enabled compiler.
ZED_SOURCE_DIR selects the pinned Rust checkout used by the source audit.
Full-batch runs write results.json. Focused reports and audit logs include the
selected module names in canonical batch order to preserve other selections.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "top200_after150_batch3"
MODULES = ['sumtree', 'contextserverstore', 'directwrite', 'debuggerrunning', 'picker', 'bufferstore', 'metalrenderer', 'callroom', 'windowsevents', 'vimstate']


def main():
    selected = sys.argv[1:] or MODULES
    selected_set = set(selected)
    unknown = sorted(selected_set - set(MODULES))
    if unknown:
        raise SystemExit(f"Unknown batch modules: {', '.join(unknown)}")
    duplicates = sorted(module for module in selected_set if selected.count(module) > 1)
    if duplicates:
        raise SystemExit(f"Duplicate batch modules: {', '.join(duplicates)}")
    full_batch = selected_set == set(MODULES)
    selection_tag = "__".join(module for module in MODULES if module in selected_set)
    audit_log_name = "source_audit_full.log" if full_batch else f"source_audit_focused_{selection_tag}.log"
    compiler_name = os.environ.get("V_COMPILER", "v")
    compiler = Path(shutil.which(compiler_name) or compiler_name).resolve()
    if not compiler.is_file():
        raise SystemExit(f"Compiler not found: {compiler}")
    source = Path(os.environ.get("V_SOURCE_ROOT", str(compiler.parent))).resolve()
    environment = os.environ.copy()
    temporary = Path(environment.get("TMPDIR", "/tmp"))
    if not temporary.is_dir() or not os.access(temporary, os.W_OK):
        temporary = OUT / "tmp"
        temporary.mkdir(parents=True, exist_ok=True)
        environment["TMPDIR"] = str(temporary)
    environment["V_COMPILER"] = str(compiler)
    OUT.mkdir(parents=True, exist_ok=True)

    def git(*args):
        return subprocess.check_output(
            ["git", "-C", str(source), *args], text=True
        ).strip()

    revision = git("rev-parse", "HEAD")
    modified = bool(git("diff", "HEAD", "--name-only"))
    if modified:
        raise SystemExit("The compiler source has tracked modifications")
    version = subprocess.check_output(
        [str(compiler), "-version"], env=environment, text=True
    ).strip()
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals",
             "-cc", "gcc", "-no-parallel", "-path", f"{ROOT}|@vlib|@vmodules"]
    report = {
        "compiler": {"version": version, "revision": revision,
                     "source_modified": modified, "ownership_enabled": True},
        "modules": [], "steps": [], "passed": False,
    }
    report_path = OUT / ("results.json" if full_batch else f"focused_results_{selection_tag}.json")

    def save():
        report_path.write_text(json.dumps(report, indent=2) + "\n")

    def step(label, command, log_name=None):
        log = OUT / (log_name or f"{label}.log")
        run = subprocess.run(command, cwd=ROOT, env=environment, text=True,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        log.write_text(run.stdout)
        # Some generated runtime diagnostics currently exit zero. Treat these
        # as failures rather than recording a misleading green result.
        diagnostic = bool(re.search(
            r"double string\.free\(\) detected|AddressSanitizer|runtime error:|"
            r"V panic:|FAIL\s+\[", run.stdout
        ))
        record = {"label": label, "command": command, "exit_code": run.returncode,
                  "runtime_failure_diagnostic": diagnostic,
                  "log": str(log.relative_to(ROOT)),
                  "passed": run.returncode == 0 and not diagnostic}
        report["steps"].append(record)
        save()
        if not record["passed"]:
            print(run.stdout, end="", flush=True)
            raise RuntimeError(f"{label} failed; see {log}")
        print(f"PASS {label}", flush=True)
        return run.stdout

    print(f"Compiler: {version} ({revision}), unmodified", flush=True)
    for module in selected:
        meta_path = repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))
        metadata = json.loads(meta_path.read_text())
        files = sorted([*(repo_path(ROOT, module)).rglob("*.v"),
                        *(repo_path(ROOT, module)).rglob("*.sql")])
        hashes = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in files}
        for path, expected in metadata.get("validated_files_sha256", {}).items():
            # Some modules also bind their typed adapter contract to the run.
            # Verify those declared documents alongside V and SQL sources.
            if path not in hashes:
                hashes[path] = hashlib.sha256((repo_path(ROOT, path)).read_bytes()).hexdigest()
            if hashes.get(path) != expected:
                raise RuntimeError(f"Source changed after module validation: {path}")
        step(f"{module}_production", [str(compiler), *flags, "-no-skip-unused",
             "-shared", "-o", str(OUT / f"lib{module}.so"), repo_path(ROOT, module).as_posix()])
        tests = []
        for test in sorted((repo_path(ROOT, module)).glob("*_test.v")):
            binary = OUT / f"{module}_{test.stem}"
            step(f"{module}_{test.stem}_build", [str(compiler), *flags,
                 "-o", str(binary), str(test)])
            step(f"{module}_{test.stem}_run", [str(binary)])
            tests.extend(re.findall(r"^fn (test_\w+)\(", test.read_text(), re.M))
        report["modules"].append({
            "rank": metadata["rank"], "module": module,
            "source_path": metadata["source_path"],
            "production_passed": True, "behavior_passed": True,
            "behavior_groups": len(tests), "behavior_cases": tests,
            "validated_files_sha256": hashes,
        })
        save()

    if full_batch:
        combined = OUT / "combined"
        step("combined_build", [str(compiler), *flags, "-no-skip-unused", "-o",
             str(combined), "examples/top200_after150_batch3"])
        report["combined_output"] = step("combined_run", [str(combined)]).strip()
    source_dir = Path(os.environ.get("ZED_SOURCE_DIR", str(ROOT.parent / "zed-upstream")))
    audit_command = [sys.executable, "scripts/audit_top200_after150_batch3.py",
                     str(source_dir)]
    for module in selected:
        audit_command.extend(["--module", module])
    report["source_audit"] = json.loads(step("source_audit", audit_command, audit_log_name))
    if full_batch:
        report["ownership_rejections"] = json.loads(step("ownership_rejections", [
            sys.executable, "scripts/check_top200_after150_batch3_ownership.py"
        ]))
    report["passed"] = True
    save()
    print(f"Results: {report_path}", flush=True)


if __name__ == "__main__":
    main()
