#!/usr/bin/env python3
"""Check invalid moves and escaping borrows using the batch's public V APIs."""
from pathlib import Path
import json
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CASES = {
    "generic_arc_owner_move": ("use of moved value", """
import modules.foundation.sumtree
fn consume(value sumtree.Strong[string]) { assert value.get().len > 0 }
fn main() {
    owner := sumtree.new_strong('owned'.to_owned())
    consume(owner)
    println(owner.get())
}
"""),
    "generic_arc_borrow_escape": ("cannot return a reference", """
import modules.foundation.sumtree
fn invalid() &string {
    owner := sumtree.new_strong('owned'.to_owned())
    return owner.get()
}
fn main() { println(invalid()) }
"""),
    "context_native_resource_move": ("use of moved value", """
import modules.project.contextserverstore
fn consume(value contextserverstore.Resource) { assert value.id == 7 }
fn main() {
    owner := contextserverstore.Resource{id:7}
    consume(owner)
    println(owner.id)
}
"""),
    "context_command_borrow_escape": ("cannot return a reference", """
import modules.project.contextserverstore
fn invalid() &contextserverstore.Command {
    owner := contextserverstore.Configuration{command_value:contextserverstore.Command{path:'owned'.to_owned(), args:['argument'.to_owned()]}}
    return owner.command() or { panic('missing command') }
}
fn main() { println(invalid().path) }
"""),
}

POSITIVE = """
import modules.foundation.sumtree
import modules.project.contextserverstore
fn consume(value sumtree.Strong[string]) { assert *value.get() == 'owned' }
fn main() {
    owner := sumtree.new_strong('owned'.to_owned())
    consume(owner.clone())
    assert owner.strong_count() == 1
    assert *owner.get() == 'owned'
    configuration := contextserverstore.Configuration{}
    assert (configuration.command() or { panic('command') }).path == ''
}
"""


def main():
    compiler = os.environ.get("V_COMPILER", "v")
    temporary = ROOT / "build" / "top200_after150_batch3" / "ownership"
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
        positive = Path(directory) / "positive.v"
        positive.write_text(POSITIVE)
        binary = Path(directory) / "positive"
        native_flags = [flag for flag in flags if flag != "-check"]
        build = subprocess.run([compiler, *native_flags, "-cc", "gcc", "-o", str(binary), str(positive)],
                               cwd=ROOT, env=environment, text=True,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        assert build.returncode == 0, build.stdout
        executed = subprocess.run([str(binary)], cwd=ROOT, env=environment, text=True,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        assert executed.returncode == 0 and not executed.stdout.strip(), executed.stdout
    report = {"cases": records, "positive_native_control": True, "passed": True}
    (temporary / "results.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
