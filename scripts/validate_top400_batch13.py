#!/usr/bin/env python3
"""Audit and compile the remaining complete top400 ports (ranks <=300) with unmodified latest V."""
from __future__ import annotations
from repository_layout import repo_path
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import urllib.request
from source_inventory import inventory, mask_rust
from audit_top400_after300_batch9 import declared_symbols

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/top400_batch13"

SUPPORT_FILES = ["scripts/validate_top400_batch13.py", "scripts/source_inventory.py",
                 "scripts/audit_top400_after300_batch9.py", "top400.txt", "v.mod"]
SOURCE_IDENTITY_KEYS = ["rank", "module", "source_path", "source_bytes", "source_lines",
                        "source_blob", "production_ranges", "production_functions",
                        "production_comments", "production_lines"]

def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def compiler_identity(compiler):
    version = subprocess.check_output([str(compiler), "-version"], text=True).strip()
    revision = subprocess.check_output(["git", "-C", str(compiler.parent), "rev-parse", "HEAD"], text=True).strip()
    clean = subprocess.run(["git", "-C", str(compiler.parent), "diff", "--quiet", "HEAD", "--"], check=False).returncode == 0
    assert revision.startswith(version.split()[-1]), ("stale compiler binary", version, revision)
    return {"compiler_version": version, "compiler_revision": revision, "compiler_source_unmodified": clean}

def local_dependencies(module):
    """Find repository-local imports recursively; stdlib is identified by V revision."""
    found = set()
    pending = [module]
    visited = set()
    while pending:
        name = pending.pop()
        if name in visited:
            continue
        visited.add(name)
        for path in sorted((repo_path(ROOT, name)).glob("*.v")):
            if path.name.endswith("_test.v"):
                continue
            code = path.read_text()
            imports = re.findall(r"(?m)^\s*import\s+([A-Za-z_]\w*(?:\.\w+)*)", code)
            for block in re.findall(r"(?ms)^\s*import\s*\((.*?)^\s*\)", code):
                imports.extend(re.findall(r"(?m)^\s*([A-Za-z_]\w*(?:\.\w+)*)", block))
            for imported in imports:
                relative = imported.replace(".", "/")
                if relative != module and (repo_path(ROOT, relative)).is_dir():
                    found.add(relative)
                    pending.append(relative)
    return sorted(found)

def validation_inputs(row):
    dependencies = local_dependencies(row["module"])
    dependency_files = {
        str(path.relative_to(ROOT)): sha256(path)
        for name in dependencies for path in sorted((repo_path(ROOT, name)).rglob("*"))
        if path.is_file() and path.name != ".DS_Store" and "__pycache__" not in path.parts
    }
    identity = {key: row[key] for key in SOURCE_IDENTITY_KEYS}
    return {"local_dependencies": dependencies,
            "local_dependency_files_sha256": dependency_files,
            "validation_support_sha256": {name: sha256(repo_path(ROOT, name)) for name in SUPPORT_FILES},
            "selection_identity_sha256": hashlib.sha256(json.dumps(identity, sort_keys=True).encode()).hexdigest()}

def expected_error(output, expected):
    plain = re.sub(r"\x1b\[[0-9;]*m", "", output)
    diagnostics = re.findall(
        r"(?m)^(?:[^\n|]*:\d+:\d+:[ \t]*)?error:[ \t]*([^\n]*)$", plain)
    return any(expected in message for message in diagnostics)

def run(command, log, environment=None):
    result = subprocess.run([str(arg) for arg in command], cwd=ROOT,
                            env=environment or os.environ.copy(), text=True, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT)
    log.parent.mkdir(parents=True, exist_ok=True)
    log.write_text(result.stdout)
    print(result.stdout, end="", flush=True)
    # Upstream string.free() reports a repeated destruction and returns rather
    # than terminating the process. A zero exit status must not hide that error.
    plain = re.sub(r"\x1b\[[0-9;]*m", "", result.stdout)
    repeated_free = re.search(r"double (?:string|array|map)\.free\(\) detected", plain)
    if result.returncode == 0 and repeated_free:
        print("Validation failed: runtime reported repeated destruction.", flush=True)
        return 1, result.stdout
    return result.returncode, result.stdout

def audit(row, revision):
    if not __debug__:
        raise RuntimeError('Source auditing requires Python assertions.')
    module = row["module"]
    spec = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
    assert spec["rank"] == row["rank"]
    assert spec["source_path"] == row["source_path"]
    assert spec["source_revision"] == revision
    assert spec["source_blob"] == row["source_blob"]
    assert spec["production_ranges"] == row["production_ranges"]
    source = OUT / "source" / row["source_path"]
    source.parent.mkdir(parents=True, exist_ok=True)
    if source.exists():
        raw = source.read_bytes()
    else:
        raw = urllib.request.urlopen(
            f"https://raw.githubusercontent.com/zed-industries/zed/{revision}/{row['source_path']}",
            timeout=60).read()
        source.write_bytes(raw)
    blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
    assert blob == row["source_blob"], (module, "source identity")
    assert len(raw) == row["source_bytes"]
    actual = inventory(source, True, True, True, True, True)
    required_ranges = [[section['start_line'], section['end_line']]
                       for section in actual['production_sections']]
    assert spec['production_ranges'] == required_ranges, (module, 'incomplete production ranges')
    # The shared inventory includes leading masked doc-comment lines in some
    # function spans. Maps for this batch identify the actual fn signature.
    masked_lines = mask_rust(raw.decode())[0].splitlines()
    fn_start = re.compile(r"^\s*(?:pub(?:\([^)]*\))?\s+)?(?:(?:async|unsafe|safe|extern|const)\s+)*fn\s+(\w+)")
    expected = set()
    for function in actual["functions"]:
        if function["test_only"]:
            continue
        for number in range(function["source_line"], function["end_line"] + 1):
            match = fn_start.match(masked_lines[number - 1])
            if match and match[1] == function["rust_name"]:
                expected.add((number, function["rust_name"]))
                break
        else:
            raise AssertionError((module, "signature not found", function))
    entries = spec["functions"]
    assert len(entries) == row["production_functions"], (module, "selected function count")
    recorded = {(f["source_line"], f["rust"]) for f in entries}
    assert len(recorded) == len(entries), (module, "duplicate mapping")
    assert expected == recorded, (module, "function coverage", sorted(expected-recorded), sorted(recorded-expected))
    selected = {n for first, last in spec["production_ranges"] for n in range(first, last+1)}
    for entry in entries:
        assert entry["source_line"] in selected
        for target in [entry, *entry.get("additional_targets", [])]:
            path = repo_path(ROOT, target["file"])
            assert path.suffix == ".v" and path.parent == repo_path(ROOT, module), (module, "target outside production module", path)
            assert not path.name.endswith("_test.v")
            symbols = declared_symbols(path.read_text())
            for symbol in target["symbols"]:
                assert symbol in symbols, (module, "missing V function or receiver", symbol, sorted(symbols))
    comments = {(c["line"], c["text"]) for c in actual["comments"]}
    assert len(comments) == row["production_comments"], (module, "selected comment count")
    recorded_comments = {(c["source_line"], c["text"]) for c in spec["comments"]}
    assert comments == recorded_comments, (module, "comment coverage", sorted(comments-recorded_comments), sorted(recorded_comments-comments))
    corpus = "\n".join(p.read_text() for p in (repo_path(ROOT, module)).glob("*.v") if not p.name.endswith("_test.v"))
    for line, comment in comments:
        for text in comment.splitlines():
            assert text.strip() in corpus, (module, "missing source comment", line)
    return {"functions": len(entries), "comments": len(comments), "source_blob": blob}

SANITIZER_FLAGS = ["-g", "-cflags", "-fsanitize=address,undefined -fno-omit-frame-pointer -fno-pie",
                   "-ldflags", "-fsanitize=address,undefined -no-pie"]

def validate(row, revision, compiler, sanitizers=False):
    module = row["module"]
    out = OUT / module
    out.mkdir(parents=True, exist_ok=True)
    module_temp = out / "tmp"
    module_temp.mkdir(parents=True, exist_ok=True)
    environment = dict(os.environ, TMPDIR=str(module_temp))
    sanitized_environment = dict(environment, ASAN_OPTIONS="detect_leaks=0:halt_on_error=1",
                                 UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
    result = {"module": module, "rank": row["rank"], "passed": False, "checks": []}
    try:
        result["audit"] = audit(row, revision)
        print(f"{module}: source and comment audit passed", flush=True)
        flags = [compiler, "-ownership", "-no-skip-unused", "-enable-globals", "-no-parallel", "-cc", "gcc",
                 "-gc", "none", "-nocache", "-path", f"{ROOT}|@vlib|@vmodules"]
        # Keep imported generic destructors reachable in behavior and ownership
        # fixtures too; latest V can otherwise omit a required native drop.
        code, _ = run(flags + ["-shared", "-o", out / f"lib{module}.so", repo_path(ROOT, module).as_posix()], out / "build.log", environment)
        result["checks"].append({"name": "all_production_declarations", "passed": code == 0})
        if code:
            return result
        tests = sorted((repo_path(ROOT, module)).glob("*_test.v"))
        assert tests, (module, "missing behavior tests")
        result["behavior_groups"] = sum(
            len(re.findall(r"(?m)^fn test_\w+\(", test.read_text())) for test in tests)
        assert result["behavior_groups"] > 0, (module, "no behavior groups")
        spec = json.loads((repo_path(ROOT, Path("docs") / (f"{module}_translation.json"))).read_text())
        lifetime_tests = spec.get("native_lifetime_tests")
        assert isinstance(lifetime_tests, list), (module, "declare native_lifetime_tests in source map")
        test_symbols = set().union(*(declared_symbols(test.read_text()) for test in tests))
        assert len(lifetime_tests) == len(set(lifetime_tests)), (module, "duplicate native lifetime tests")
        assert all(name.startswith("test_") and name in test_symbols for name in lifetime_tests), (module, "unknown native lifetime test", lifetime_tests)
        result["native_lifetime_tests"] = lifetime_tests
        for test in tests:
            executable = out / test.stem
            code, _ = run(flags + ["-o", executable, test], out / f"{test.stem}_compile.log", environment)
            if code == 0:
                code, _ = run([executable], out / f"{test.stem}_run.log", environment)
            result["checks"].append({"name": test.name, "passed": code == 0})
            if sanitizers and code == 0:
                executable = out / (test.stem + "_sanitized")
                code, _ = run(flags + SANITIZER_FLAGS + ["-o", executable, test],
                              out / f"{test.stem}_sanitized_compile.log", sanitized_environment)
                if code == 0:
                    code, _ = run([executable], out / f"{test.stem}_sanitized_run.log", sanitized_environment)
                result["checks"].append({"name": test.name + ":asan_ubsan", "passed": code == 0})
                if code == 0:
                    result["sanitized_behavior_groups"] = result.get("sanitized_behavior_groups", 0) + len(
                        re.findall(r"(?m)^fn test_\w+\(", test.read_text()))
        fixtures = sorted((repo_path(ROOT, module) / "ownership_fixtures").glob("*.v.txt"))
        assert fixtures, (module, "missing ownership fixtures")
        result["positive_ownership_fixtures"] = sum(
            fixture.name.endswith("_positive.v.txt") for fixture in fixtures)
        result["negative_ownership_fixtures"] = len(fixtures) - result["positive_ownership_fixtures"]
        assert result["positive_ownership_fixtures"] > 0, (module, "missing positive ownership control")
        assert result["negative_ownership_fixtures"] > 0, (module, "missing negative ownership fixture")
        for fixture in fixtures:
            source = out / fixture.name.removesuffix(".txt")
            source.write_text(fixture.read_text())
            executable = source.with_suffix("")
            code, output = run(flags + ["-o", executable, source], out / f"{source.stem}.log", environment)
            if fixture.name.endswith("_positive.v.txt"):
                passed = code == 0
                if passed:
                    code, _ = run([executable], out / f"{source.stem}_run.log", environment)
                    passed = code == 0
            else:
                expected = re.search(r"(?m)^// expect-error: (.+)$", fixture.read_text())
                assert expected, (module, "missing expected diagnostic", fixture.name)
                # Match an actual error, never a marker echoed in source context.
                passed = code != 0 and expected_error(output, expected[1])
            result["checks"].append({"name": fixture.name, "passed": passed})
            if sanitizers and fixture.name.endswith("_positive.v.txt") and passed:
                executable = source.with_name(source.stem + "_sanitized")
                code, _ = run(flags + SANITIZER_FLAGS + ["-o", executable, source],
                              out / f"{source.stem}_sanitized_compile.log", sanitized_environment)
                if code == 0:
                    code, _ = run([executable], out / f"{source.stem}_sanitized_run.log", sanitized_environment)
                result["checks"].append({"name": fixture.name + ":asan_ubsan", "passed": code == 0})
                if code == 0:
                    result["sanitized_positive_ownership_fixtures"] = result.get("sanitized_positive_ownership_fixtures", 0) + 1
        # Some returned aggregate loans are not propagated by upstream V yet.
        # Preserve those probes as explicit runtime guard checks; they must not
        # be counted as compile-time ownership rejections or pass via a memory
        # error. The guard must reject destruction before native owner release.
        runtime_fixtures = sorted((repo_path(ROOT, module) / "runtime_fixtures").glob("*.v.txt"))
        result["runtime_ownership_guards"] = len(runtime_fixtures)
        for fixture in runtime_fixtures:
            expected = re.search(r"(?m)^// expect-runtime-error: (.+)$", fixture.read_text())
            assert expected, (module, "missing expected runtime diagnostic", fixture.name)
            source = out / ("runtime_" + fixture.name.removesuffix(".txt"))
            source.write_text(fixture.read_text())
            for sanitized in ([False, True] if sanitizers else [False]):
                suffix = "_sanitized" if sanitized else ""
                executable = source.with_name(source.stem + suffix)
                active_flags = flags + (SANITIZER_FLAGS if sanitized else [])
                active_environment = sanitized_environment if sanitized else environment
                code, _ = run(active_flags + ["-o", executable, source],
                              out / (source.stem + suffix + "_compile.log"), active_environment)
                passed = code == 0
                if passed:
                    code, output = run([executable], out / (source.stem + suffix + "_run.log"), active_environment)
                    memory_failure = re.search(
                        r"ERROR: AddressSanitizer|runtime error:|double (?:string|array|map)\.free\(\) detected", output)
                    passed = code != 0 and expected[1] in output and not memory_failure
                result["checks"].append({"name": "runtime:" + fixture.name + (":asan_ubsan" if sanitized else ""),
                                         "passed": bool(passed)})
                if sanitized and passed:
                    result["sanitized_runtime_ownership_guards"] = result.get("sanitized_runtime_ownership_guards", 0) + 1
        result["passed"] = all(check["passed"] for check in result["checks"])
    except Exception as exc:
        result["error"] = repr(exc)
        print(f"{module}: {exc!r}", flush=True)
    return result

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--module", action="append", default=[])
    parser.add_argument("--require-complete", action="store_true")
    parser.add_argument("--sanitizers", action="store_true",
                        help="also run behavior tests, positive ownership controls and the combined executable under ASAN/UBSAN")
    parser.add_argument("--jobs", type=int, default=1,
                        help="independent module checks after serial compiler bootstrap (1-4)")
    args = parser.parse_args()
    if not 1 <= args.jobs <= 4:
        parser.error("--jobs must be between 1 and 4")
    if args.require_complete and args.module:
        parser.error("--require-complete checks the entire batch; omit --module")
    manifest = json.loads((ROOT / 'translations/reports/top400_batch13_selection.json').read_text())
    assert len(manifest["modules"]) == manifest["selected_source_count"]
    for key in ["module", "rank", "source_path"]:
        assert len({row[key] for row in manifest["modules"]}) == len(manifest["modules"]), ("duplicate selection", key)
    ranking = (repo_path(ROOT, manifest["ranking_file"])).read_text()
    assert f"Source commit: {manifest['source_revision']}" in ranking
    ranked = {
        int(rank): (int(size), int(lines), path)
        for rank, size, lines, path in re.findall(
            r"(?m)^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s*$", ranking)
    }
    for row in manifest["modules"]:
        assert 1 <= row["rank"] <= 300, (row["module"], "outside requested rank range")
        assert ranked[row["rank"]] == (row["source_bytes"], row["source_lines"], row["source_path"]), (
            row["module"], "ranking mismatch")
    if args.require_complete:
        assert manifest["status"] == "completed"
        assert manifest["completed_source_count"] == manifest["selected_source_count"]
        assert all(row["status"] == "completed" for row in manifest["modules"])
        for row in manifest["modules"]:
            spec = json.loads((repo_path(ROOT, Path("docs") / (f"{row['module']}_translation.json"))).read_text())
            assert spec.get("status") == "completed", (row["module"], "incomplete source map")
    OUT.mkdir(parents=True, exist_ok=True)
    temp = ROOT / "build/tmp"
    temp.mkdir(parents=True, exist_ok=True)
    os.environ["TMPDIR"] = str(temp)
    os.environ.setdefault("VTOOLS_CACHE_DIR", str(ROOT / "build/toolchain/tools_cache"))
    compiler = Path(os.environ.get("V_COMPILER", str(ROOT / "build/toolchain/v/v"))).resolve()
    compiler_before = compiler_identity(compiler)
    version = compiler_before["compiler_version"]
    revision = compiler_before["compiler_revision"]
    compiler_clean = compiler_before["compiler_source_unmodified"]
    report = {"compiler_version": version, "compiler_revision": revision,
              "compiler_source_unmodified": compiler_clean,
              "parallel_module_jobs": args.jobs,
              "sanitizers": {"enabled": args.sanitizers, "leak_detection": False,
                             "native_lifetime_tests": "named explicitly in each module receipt"},
              "source_revision": manifest["source_revision"],
              "modules": [], "pending": []}
    if not compiler_clean:
        raise RuntimeError("Validation requires an unmodified upstream V compiler checkout")
    unknown = set(args.module) - {row["module"] for row in manifest["modules"]}
    if unknown:
        parser.error("unknown modules: " + ", ".join(sorted(unknown)))
    selected = []
    for row in manifest["modules"]:
        if args.module and row["module"] not in args.module:
            continue
        if not (repo_path(ROOT, Path("docs") / (f"{row['module']}_translation.json"))).exists():
            report["pending"].append(row["module"])
            print(f"{row['module']}: pending translation", flush=True)
            continue
        selected.append(row)

    def validate_and_record(row):
        def fingerprints():
            return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
                    for path in sorted((repo_path(ROOT, row["module"])).rglob("*")) if path.is_file()}
        map_path = repo_path(ROOT, Path("docs") / (f"{row['module']}_translation.json"))
        inputs_before = fingerprints()
        map_before = hashlib.sha256(map_path.read_bytes()).hexdigest()
        support_before = validation_inputs(row)
        module_result = validate(row, manifest["source_revision"], compiler, args.sanitizers)
        module_result["compiler_version"] = version
        module_result["compiler_revision"] = revision
        module_result["files_sha256"] = fingerprints()
        module_result["source_map_sha256"] = hashlib.sha256(map_path.read_bytes()).hexdigest()
        module_result["source_map_completed"] = json.loads(map_path.read_text()).get("status") == "completed"
        support_after = validation_inputs(row)
        module_result.update(support_after)
        stable = (inputs_before == module_result["files_sha256"]
                  and map_before == module_result["source_map_sha256"]
                  and support_before == support_after)
        module_result["checks"].append({"name": "unchanged_validation_inputs", "passed": stable})
        compiler_after = compiler_identity(compiler)
        same_compiler = compiler_after == compiler_before
        module_result["checks"].append({"name": "unchanged_unmodified_compiler", "passed": same_compiler})
        module_result["compiler_source_unmodified"] = compiler_after["compiler_source_unmodified"]
        module_result["passed"] = module_result["passed"] and stable and same_compiler
        if not stable:
            module_result["error"] = "Module, source map, local dependency or validation support changed; rerun after freezing inputs."
        (OUT / row["module"] / "validation.json").write_text(json.dumps(module_result, indent=2) + "\n")
        return module_result

    # V may bootstrap its ownership compiler on first invocation. Complete one
    # module serially before independent compiles use separate temporary roots.
    if selected:
        report["modules"].append(validate_and_record(selected[0]))
        with ThreadPoolExecutor(max_workers=args.jobs) as pool:
            report["modules"].extend(pool.map(validate_and_record, selected[1:]))
    report["passed"] = all(m["passed"] for m in report["modules"]) and not (args.require_complete and report["pending"])
    if not args.module and not report["pending"] and report["passed"]:
        combined = OUT / "combined"
        combined.mkdir(parents=True, exist_ok=True)
        executable = combined / "smoke"
        flags = [compiler, "-ownership", "-enable-globals", "-no-parallel", "-cc", "gcc",
                 "-gc", "none", "-nocache", "-path", f"{ROOT}|@vlib|@vmodules",
                 "-no-skip-unused", "-o", executable, ROOT / "examples/top400_batch13"]
        code, _ = run(flags, combined / "build.log")
        linked = code == 0
        if linked:
            code, _ = run([executable], combined / "run.log")
        report["combined"] = {"all_production_declarations_linked": linked,
                              "smoke_ran": linked and code == 0,
                              "native_adapters_invoked": False,
                              "passed": linked and code == 0}
        report["passed"] = report["passed"] and report["combined"]["passed"]
        if args.sanitizers and report["combined"]["passed"]:
            sanitized = combined / "smoke_sanitized"
            sanitized_flags = flags[:-3] + SANITIZER_FLAGS + ["-o", sanitized, ROOT / "examples/top400_batch13"]
            environment = dict(os.environ, ASAN_OPTIONS="detect_leaks=0:halt_on_error=1",
                               UBSAN_OPTIONS="halt_on_error=1:print_stacktrace=1")
            code, _ = run(sanitized_flags, combined / "sanitized_build.log", environment)
            if code == 0:
                code, _ = run([sanitized], combined / "sanitized_run.log", environment)
            report["combined"]["asan_ubsan_passed"] = code == 0
            report["passed"] = report["passed"] and code == 0
    report["totals"] = {
        "modules": len(report["modules"]),
        "production_functions": sum(m.get("audit", {}).get("functions", 0) for m in report["modules"]),
        "comment_tokens": sum(m.get("audit", {}).get("comments", 0) for m in report["modules"]),
        "behavior_groups": sum(m.get("behavior_groups", 0) for m in report["modules"]),
        "negative_ownership_fixtures": sum(m.get("negative_ownership_fixtures", 0) for m in report["modules"]),
        "positive_ownership_fixtures": sum(m.get("positive_ownership_fixtures", 0) for m in report["modules"]),
        "sanitized_behavior_groups": sum(m.get("sanitized_behavior_groups", 0) for m in report["modules"]),
        "sanitized_positive_ownership_fixtures": sum(m.get("sanitized_positive_ownership_fixtures", 0) for m in report["modules"]),
        "runtime_ownership_guards": sum(m.get("runtime_ownership_guards", 0) for m in report["modules"]),
        "sanitized_runtime_ownership_guards": sum(m.get("sanitized_runtime_ownership_guards", 0) for m in report["modules"]),
        "named_native_lifetime_tests": sum(len(m.get("native_lifetime_tests", [])) for m in report["modules"]),
    }
    report["compiler_unchanged_after_validation"] = compiler_identity(compiler) == compiler_before
    report["passed"] = report["passed"] and report["compiler_unchanged_after_validation"]
    report["batch_input_files_sha256"] = {
        name: sha256(repo_path(ROOT, name)) for name in [*SUPPORT_FILES, "docs/top400_batch13_selection.json"]
    }
    if (ROOT / "examples/top400_batch13").exists():
        report["batch_input_files_sha256"].update({
            str(path.relative_to(ROOT)): sha256(path)
            for path in sorted((ROOT / "examples/top400_batch13").rglob("*")) if path.is_file()
        })
    (OUT / "validation.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2), flush=True)
    return 0 if report["passed"] else 1

if __name__ == "__main__":
    sys.exit(main())
