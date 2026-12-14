#!/usr/bin/env python3
"""Require V ownership mode to reject invalid uses of the translated owners."""
from pathlib import Path
import os
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
CASES = {
    "chat_json_move": ("use of moved value", """
import modules.llm.chatcompletion
fn consume(value chatcompletion.JsonValue) { println(value.text) }
fn main() {
    value := chatcompletion.JsonValue{text: '{}'.to_owned()}
    consume(value)
    println(value.text)
}
"""),
    "bracket_result_move": ("use of moved value", """
import modules.editor.bracketcolorization
fn consume(value bracketcolorization.ColorizeResult) { println(value.invalidate) }
fn main() {
    value := bracketcolorization.ColorizeResult{}
    consume(value)
    println(value.invalidate)
}
"""),
    "chat_borrow_escape": ("cannot return a reference", """
import modules.llm.chatcompletion
import sync.arc
fn invalid() &chatcompletion.JsonValue {
    owner := arc.new(chatcompletion.JsonValue{text: '{}'.to_owned()})
    return owner.get()
}
fn main() { println(invalid().text) }
"""),
}


def main() -> None:
    compiler = os.environ.get("V_COMPILER", "v")
    temporary = ROOT / "build" / "top200_after150" / "ownership"
    temporary.mkdir(parents=True, exist_ok=True)
    environment = os.environ.copy()
    candidate = environment.get("TMPDIR", "")
    if not candidate or not Path(candidate).is_dir() or not os.access(candidate, os.W_OK):
        environment["TMPDIR"] = str(temporary)
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals", "-no-parallel",
             "-check", "-path", f"{ROOT}|@vlib|@vmodules"]
    with tempfile.TemporaryDirectory(dir=temporary) as directory:
        for name, (expected, source) in CASES.items():
            path = Path(directory) / f"{name}.v"
            path.write_text(source)
            run = subprocess.run([compiler, *flags, str(path)], cwd=ROOT,
                                 env=environment, text=True, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT)
            diagnostics = [line for line in run.stdout.splitlines() if "error:" in line]
            if run.returncode == 0 or not diagnostics or any(
                path.name not in line or expected not in line for line in diagnostics
            ):
                raise RuntimeError(f"{name}: expected ownership rejection {expected!r}\n{run.stdout}")
            print(f"OWNERSHIP_REJECTION_PASS {name}")


if __name__ == "__main__":
    main()
