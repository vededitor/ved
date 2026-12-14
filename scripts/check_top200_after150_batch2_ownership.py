#!/usr/bin/env python3
"""Check invalid moves and escaping borrows using the batch's public V APIs."""
from pathlib import Path
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CASES = {
    "selection_collection_move": ("use of moved value", """
import modules.editor.selectionscollection
fn consume(value selectionscollection.SelectionsCollection) { println(value.count()) }
fn main() {
    value := selectionscollection.new()
    consume(value)
    println(value.count())
}
"""),
    "selection_slice_borrow_escape": ("cannot return a reference", """
import modules.editor.selectionscollection
fn invalid() &[]selectionscollection.Selection[selectionscollection.Anchor] {
    owner := selectionscollection.new()
    return owner.disjoint_anchors()
}
fn main() { println(invalid().len) }
"""),
    "pull_runtime_move": ("use of moved value", """
import modules.agent.edit_prediction.pullexamples
fn consume(value pullexamples.Runtime) { _ = value.clone() }
fn main() {
    value := pullexamples.new_runtime(1, pullexamples.RuntimeApi{})
    consume(value)
    _ = value.clone()
}
"""),
}


def main():
    compiler = os.environ.get("V_COMPILER", "v")
    temporary = ROOT / "build" / "top200_after150_batch2" / "ownership"
    temporary.mkdir(parents=True, exist_ok=True)
    environment = os.environ.copy()
    candidate = Path(environment.get("TMPDIR", "/tmp"))
    if not candidate.is_dir() or not os.access(candidate, os.W_OK):
        environment["TMPDIR"] = str(temporary)
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals",
             "-no-parallel", "-check", "-path", f"{ROOT}|@vlib|@vmodules"]
    records = []
    with tempfile.TemporaryDirectory(dir=temporary) as directory:
        for name, (expected, source) in CASES.items():
            path = Path(directory) / f"{name}.v"
            path.write_text(source)
            run = subprocess.run([compiler, *flags, str(path)], cwd=ROOT,
                                 env=environment, text=True, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT)
            diagnostics = [line for line in run.stdout.splitlines() if "error:" in line]
            assert run.returncode and diagnostics and all(
                path.name in line and expected in line for line in diagnostics
            ), f"{name}: expected {expected!r}\n{run.stdout}"
            records.append({"case": name, "expected": expected, "rejected": True})
    report = {"cases": records, "passed": True}
    (temporary / "results.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
