#!/usr/bin/env python3
"""Observe a separate upstream ownership gap without running the unsafe program.

Exit 1 records that the compiler still accepts the dangling return. This is a
known-gap probe, not a required port regression and never a passing safety check.
"""
from pathlib import Path
import json
import os
import subprocess

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "build" / "toolchain_known_gaps"
SOURCE = """module main
struct PointerEntry['a] { value ?&'a string }
fn leak() ?&string {
    text := 'local'.to_owned()
    entries := [PointerEntry{value: &text}]
    for entry in entries {
        field := &entry
        if result := field.value { return result }
    }
    return none
}
fn main() {}
"""

def main() -> int:
    compiler = os.environ.get("V_COMPILER", "v")
    WORK.mkdir(parents=True, exist_ok=True)
    source = WORK / "local_optional_pointer_loop.v"
    source.write_text(SOURCE)
    result = subprocess.run([compiler, "-ownership", "-enable-globals", "-nocache", "-no-parallel", "-check", str(source)], cwd=ROOT, text=True, capture_output=True)
    diagnostic = result.stdout + result.stderr
    accepted = result.returncode == 0
    report = {"schema": 1, "compiler": Path(compiler).name,
              "case": "local_optional_pointer_loop", "source": SOURCE,
              "expected_safe_behavior": "reject borrowed pointer escaping its local string owner",
              "observed": "accepted_dangling_return" if accepted else "rejected",
              "known_gap_observed": accepted, "program_executed": False,
              "exit_code": result.returncode, "diagnostic": diagnostic}
    (ROOT / 'translations/compiler_limitations/toolchain_known_gaps_validation.json').write_text(json.dumps(report, indent=2) + "\n")
    print("KNOWN GAP: compiler accepted a dangling optional pointer through a cloned for-in element; program was not executed." if accepted else "Compiler now rejects the known-gap fixture; inspect the diagnostic before claiming it fixed.")
    return 1 if accepted else 0

if __name__ == "__main__":
    raise SystemExit(main())
