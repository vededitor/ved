#!/usr/bin/env python3
"""Verify retained and escaping loans through returned aggregate fields.

Invalid fixtures are checked only; no dangling reference is executed. Positive
fixtures keep caller-owned storage or return an owned/scalar copy. These cases
guard ownership behavior when updating to the latest upstream V compiler.
"""

from __future__ import annotations

from repository_layout import validation_output
import concurrent.futures
import json
import os
import re
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / "build" / "toolchain_borrowed_fields"
COMPILER = os.environ.get("V_COMPILER", "v")
PRELUDE = """module main
import sync.arc
struct Owner { value arc.Arc[string] }
fn (owner &'a Owner) get['a]() &'a string { return owner.value.get() }
struct View['a] { source &'a string }
struct Outer['a] { inner View['a] }
struct PointerEntry['a] { value ?&'a string }
struct Pair['a] { first &'a string second &'a string }
fn view['a](source &'a string) View['a] { return View['a]{source: source} }
fn nested['a](source &'a string) Outer['a] { return Outer['a]{inner: view(source)} }
fn views['a](source &'a string) []View['a] { return [view(source)] }
fn optional_view['a](source &'a string) ?View['a] { return view(source) }
fn result_view['a](source &'a string) !View['a] { return view(source) }
fn slice_view['a](source &'a string) View['a] { return View['a]{source: &source[..]} }
fn owner_view['a](owner &'a Owner) View['a] { source := owner.get(); return view(source) }
fn result_owner_view['a](owner &'a Owner) !View['a] { return owner_view(owner) }
fn pointer_entry['a](text &'a string) PointerEntry['a] { return PointerEntry['a]{value: text} }
fn identity_view['a](input View['a]) View['a] { return input }
fn conditional_view['a](first &'a string, second &'a string, use_first bool) View['a] {
    return identity_view(if use_first { view(first) } else { view(second) })
}
fn fallback_view['a](first &'a string, second &'a string) View['a] {
    return identity_view(optional_view(first) or { view(second) })
}
fn pair['a](first &'a string, second &'a string) Pair['a] {
    return Pair['a]{first: first, second: second}
}
"""

CASES = {
    "bound_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := view(&text); return v.source }"),
    "direct_field": (False, "fn leak() &string { text := 'local'.to_owned(); return view(&text).source }"),
    "literal_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := View{source: &text}; return v.source }"),
    "nested_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := nested(&text); return v.inner.source }"),
    "array_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := views(&text); return v[0].source }"),
    "optional_field": (False, "fn leak() ?&string { text := 'local'.to_owned(); v := optional_view(&text)?; return v.source }"),
    "result_field": (False, "fn leak() !&string { text := 'local'.to_owned(); v := result_view(&text)!; return v.source }"),
    "result_or_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := result_view(&text) or {panic(err)}; return v.source }"),
    "slice_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := slice_view(&text); return v.source }"),
    "arc_field": (False, "fn leak() &string { owner := Owner{value: arc.new('local'.to_owned())}; v := owner_view(&owner); return v.source }"),
    "arc_result_field": (False, "fn leak() !&string { owner := Owner{value: arc.new('local'.to_owned())}; v := result_owner_view(&owner)!; return v.source }"),
    "caller_slice_field": (True, "fn forward['a](text &'a string) &'a string { v := slice_view(text); return v.source }"),
    "caller_arc_field": (True, "fn forward['a](owner &'a Owner) &'a string { v := owner_view(owner); return v.source }"),
    "caller_arc_result_field": (True, "fn forward['a](owner &'a Owner) !&'a string { v := result_owner_view(owner)!; return v.source }"),
    "caller_optional_pointer_loop": (True, "fn forward['a](text &'a string) ?&'a string { entries := [PointerEntry{value: text}]; for entry in entries { field := &entry; if result := field.value { return result } }; return none }"),
    "optional_pointer_field": (False, "fn leak() ?&string { text := 'local'.to_owned(); entry := pointer_entry(&text); return entry.value }"),
    "caller_optional_pointer_field": (True, "fn forward['a](text &'a string) ?&'a string { entry := pointer_entry(text); return entry.value }"),
    "fallback_local_field": (False, "fn leak(text &string) &string { v := result_view(text) or { local := 'local'.to_owned(); view(&local) }; return v.source }"),
    "caller_result_field": (True, "fn forward['a](text &'a string) !&'a string { v := result_view(text)!; return v.source }"),
    "nested_conditional_field": (False, "fn leak(text &string) &string { local := 'local'.to_owned(); v := conditional_view(text, &local, false); return v.source }"),
    "nested_fallback_field": (False, "fn leak(text &string) &string { local := 'local'.to_owned(); v := fallback_view(text, &local); return v.source }"),
    "caller_conditional_field": (True, "fn forward['a](first &'a string, second &'a string) &'a string { v := conditional_view(first, second, false); return v.source }"),
    "caller_fallback_field": (True, "fn forward['a](first &'a string, second &'a string) &'a string { v := fallback_view(first, second); return v.source }"),
    "slice_move_while_borrowed": (False, "fn consume(text string) { println(text) }\nfn main() { text := 'local'.to_owned(); v := slice_view(&text); consume(text); println(v.source) }"),
    "arc_move_while_borrowed": (False, "fn consume(owner Owner) { println(owner.get().len) }\nfn main() { owner := Owner{value: arc.new('local'.to_owned())}; v := owner_view(&owner); consume(owner); println(v.source) }"),
    "aliased_field": (False, "fn leak() &string { text := 'local'.to_owned(); v := view(&text); alias := v; return alias.source }"),
    "caller_field": (True, "fn forward['a](text &'a string) &'a string { v := view(text); return v.source }"),
    "caller_nested_field": (True, "fn forward['a](text &'a string) &'a string { v := nested(text); return v.inner.source }"),
    "caller_array_field": (True, "fn forward['a](text &'a string) &'a string { v := views(text); return v[0].source }"),
    "caller_optional_field": (True, "fn forward['a](text &'a string) ?&'a string { v := optional_view(text)?; return v.source }"),
    "unrelated_local_field": (True, "fn forward['a](text &'a string) &'a string { local := 'local'.to_owned(); v := pair(&local, text); return v.second }"),
    "owned_copy": (True, "fn copy_text() string { text := 'local'.to_owned(); v := view(&text); return v.source.clone() }"),
    "scalar_copy": (True, "fn length() int { text := 'local'.to_owned(); v := view(&text); return v.source.len }"),
    "move_while_borrowed": (False, "fn consume(text string) { println(text) }\nfn main() { text := 'local'.to_owned(); v := view(&text); consume(text); println(v.source) }"),
    "move_after_borrow_scope": (True, "fn consume(text string) { println(text) }\nfn main() { text := 'local'.to_owned(); { v := view(&text); println(v.source) }; consume(text) }"),
}


def check_case(item: tuple[str, tuple[bool, str]]) -> dict:
    name, (should_compile, body) = item
    source = PRELUDE + body + ("\n" if "fn main()" in body else "\nfn main() {}\n")
    path = WORK / f"{name}.v"
    path.write_text(source)
    result = subprocess.run(
        [COMPILER, "-ownership", "-enable-globals", "-nocache", "-no-parallel", "-check", str(path)],
        cwd=ROOT, env={**os.environ, "TMPDIR": str(ROOT / "build" / "tmp")},
        text=True, capture_output=True, timeout=180,
    )
    output = result.stdout + result.stderr
    (WORK / f"{name}.log").write_text(output)
    errors = [line for line in output.splitlines() if "error:" in line]
    body_start = PRELUDE.count("\n") + 1
    def body_error(line: str) -> bool:
        match = re.search(re.escape(path.name) + r":(\d+):\d+: error:", line)
        return match is not None and int(match.group(1)) >= body_start
    ownership_diagnostic = any(body_error(line) and any(message in line for message in (
        "cannot return a reference to local storage", "cannot move", "is borrowed", "still borrowed",
    )) for line in errors)
    unrelated_error = any(not body_error(line) for line in errors)
    passed = result.returncode == 0 if should_compile else result.returncode != 0 and ownership_diagnostic and not unrelated_error
    return {"case": name, "expected": "accept" if should_compile else "reject", "exit_code": result.returncode,
            "passed": passed, "diagnostic": output[-6000:] if not passed else ""}


def main() -> int:
    WORK.mkdir(parents=True, exist_ok=True)
    (ROOT / "build" / "tmp").mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(check_case, CASES.items()))
    report = {"schema": 1, "compiler": Path(COMPILER).name, "cases": results,
              "passed": sum(result["passed"] for result in results), "total": len(results)}
    (validation_output(ROOT, 'toolchain_borrowed_fields_validation.json')).write_text(json.dumps(report, indent=2) + "\n")
    for result in results:
        print(f"{'PASS' if result['passed'] else 'FAIL'} {result['case']} ({result['expected']})")
        if result["diagnostic"]:
            print(result["diagnostic"])
    print(f"{report['passed']}/{report['total']} borrowed-field ownership checks passed")
    return 0 if all(result["passed"] for result in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
