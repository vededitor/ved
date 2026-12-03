#!/usr/bin/env python3
"""Check that the translated public APIs reject invalid V ownership uses.

The fixtures are intentionally invalid programs, so keep them outside the
production modules. A failure only counts when the expected ownership diagnostic
is reported against the fixture itself; an unrelated module error cannot pass.
"""

from pathlib import Path
import os
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "tests" / "ownership"
FLAGS = ["-ownership", "-enable-globals", "-nocache", "-no-parallel", "-check"]
# These suites share the fixture directory but own their expected diagnostics,
# source-line checks and positive controls in specialized runners. Their fixtures
# deliberately do not use this runner's first-line `// expect:` format.
DELEGATED_FIXTURE_RUNNERS = {
    "collabrpc_": "scripts/check_collabrpc_ownership.py",
    "gpuiapp_callback_": "scripts/check_gpuiapp_callback_ownership.py",
    "gpuiapp_": "scripts/check_gpuiapp_ownership.py",
    "gpuiplatform_": "scripts/check_gpuiplatform_ownership.py",
}


def main() -> int:
    compiler = os.environ.get("V_COMPILER", "v")
    temporary = ROOT / "build" / "tmp"
    temporary.mkdir(parents=True, exist_ok=True)
    environment = os.environ.copy()
    environment.setdefault("TMPDIR", str(temporary))
    cases = []
    delegated = {}
    for fixture in sorted(FIXTURES.glob("*.v.txt")):
        runner = next((runner for prefix, runner in DELEGATED_FIXTURE_RUNNERS.items()
                       if fixture.name.startswith(prefix)), None)
        if runner is not None:
            delegated[runner] = delegated.get(runner, 0) + 1
        else:
            cases.append(fixture)
    for runner, count in delegated.items():
        print(f"{count} fixtures are checked separately by {runner}")
    if not cases:
        print("No ownership fixtures found", file=sys.stderr)
        return 1
    failed = 0
    with tempfile.TemporaryDirectory(prefix="ownership-", dir=temporary) as directory:
        for fixture in cases:
            source = fixture.read_text()
            marker = "// expect: "
            first_line = source.splitlines()[0]
            if not first_line.startswith(marker):
                print(f"FAIL {fixture.name}: missing expected diagnostic", file=sys.stderr)
                failed += 1
                continue
            expected = first_line[len(marker):]
            path = Path(directory) / fixture.name.removesuffix(".txt")
            path.write_text(source)
            result = subprocess.run(
                [compiler, *FLAGS, "-path", f"{ROOT}|@vlib|@vmodules", str(path)],
                cwd=ROOT,
                env=environment,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                check=False,
            )
            diagnostics = result.stdout.splitlines()
            matched = any(
                f"{path.name}:" in line and f"error: {expected}" in line
                for line in diagnostics
            )
            unrelated_errors = any(
                "error:" in line and f"{path.name}:" not in line
                for line in diagnostics
            )
            if result.returncode != 0 and matched and not unrelated_errors:
                print(f"PASS {fixture.name}: {expected}")
            else:
                failed += 1
                print(f"FAIL {fixture.name}: expected {expected!r}", file=sys.stderr)
                print(result.stdout or "Compiler accepted the invalid program", file=sys.stderr)
    print(f"Ownership rejection checks: {len(cases) - failed}/{len(cases)} passed")
    return int(failed != 0)


if __name__ == "__main__":
    raise SystemExit(main())
