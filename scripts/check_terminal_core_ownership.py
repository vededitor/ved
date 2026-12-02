#!/usr/bin/env python3
"""Check real terminal ownership APIs, with exact-line negative diagnostics."""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
compiler = os.environ.get("V_COMPILER", os.environ.get("V", "v"))
flags = ["-ownership", "-gc", "none", "-cc", "gcc", "-enable-globals", "-nocache", "-no-parallel"]
fixtures = root / "zedterminal" / "ownership_fixtures"
report_path = root / "build" / "ranks_35_37_73" / "terminal_ownership.json"
report_path.parent.mkdir(parents=True, exist_ok=True)
failures = []
records = []
diagnostic = re.compile(r"^(?P<path>.*?\.v):(?P<line>\d+):(?P<column>\d+):\s*(?:error|ownership error):\s*(?P<message>.*)$", re.MULTILINE)
runtime_error = re.compile(r"double free|double string\.free|use.after.free|invalid (?:pointer|free)|segmentation fault|memory corruption|AddressSanitizer|runtime error:", re.IGNORECASE)

with tempfile.TemporaryDirectory(prefix="terminal-ownership-", dir=root) as work:
    work = Path(work)
    for fixture in sorted(fixtures.glob("*.v.txt")):
        source = fixture.read_text()
        path = work / fixture.name.removesuffix(".txt")
        path.write_text(source)
        output = work / (fixture.stem + ".out")
        command = [compiler, *flags, "-path", str(root) + "|@vlib|@vmodules", "-o", str(output), str(path)]
        result = subprocess.run(command, cwd=root, text=True, capture_output=True)
        log = result.stdout + result.stderr
        markers = [(i, line.split("// expected ownership error:", 1)[1].strip()) for i, line in enumerate(source.splitlines(), 1) if "// expected ownership error:" in line]
        errors = list(diagnostic.finditer(log))
        record = {"fixture": fixture.name, "compiler_exit": result.returncode, "expected_failure": bool(markers), "passed": False}
        if markers:
            expected_line, expected_text = markers[0]
            allowed_locations = {(path.resolve(), expected_line)}
            if fixture.name == "borrowed_renderable_escape.v.txt":
                module_path = root / "zedterminal" / "events.v"
                callback_lines = [i for i, line in enumerate(module_path.read_text().splitlines(), 1) if line.strip() == "return callback(&snapshot.cells)"]
                if len(callback_lines) != 1:
                    raise SystemExit("renderable callback probe requires one exact return site")
                allowed_locations.add((module_path.resolve(), callback_lines[0]))
            relevant = [e for e in errors if (Path(e["path"]).resolve(), int(e["line"])) in allowed_locations and expected_text in e["message"]]
            record["allowed_locations"] = [{"path": str(p.relative_to(root)), "line": line} for p, line in sorted(allowed_locations, key=lambda item: str(item[0]))]
            unrelated = [e.group(0) for e in errors if e not in relevant]
            record.update({"expected_line": expected_line, "expected_message": expected_text, "diagnostics": [e.group(0) for e in errors]})
            if result.returncode == 0 or not relevant or unrelated:
                failures.append(f"{fixture.name}: expected only the intended ownership error at {expected_line}; got\n{log}")
            else:
                record["passed"] = True
        elif result.returncode or errors:
            failures.append(f"{fixture.name}: positive ownership control failed\n{log}")
        else:
            run = subprocess.run([str(output)], cwd=root, text=True, capture_output=True)
            run_log = run.stdout + run.stderr
            record["runtime_exit"] = run.returncode
            if run.returncode or runtime_error.search(run_log):
                failures.append(f"{fixture.name}: positive control failed at runtime\n{run_log}")
            else:
                record["passed"] = True
        records.append(record)
        print(f"{fixture.name}: {'PASS' if record['passed'] else 'FAIL'}")
report_path.write_text(json.dumps({"compiler": compiler, "flags": flags, "fixtures": records, "passed": not failures}, indent=2) + "\n")
if failures:
    raise SystemExit("\n".join(failures))
print("terminal ownership controls passed")
