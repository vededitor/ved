#!/usr/bin/env python3
"""Require specific ownership failures at the exported boundaries of ranks 151–155."""
from repository_layout import repo_path
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build/ranks_151_155/ownership_probes"
PROBES = json.loads("[{\"module\":\"macosseatbelt\",\"name\":\"seatbelt_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.sandbox.macosseatbelt\\nfn consume(file macosseatbelt.SeatbeltConfigFile) { println(file.path()) }\\nfn main() {\\n request := macosseatbelt.ConfigRequest{}\\n owner := macosseatbelt.new_config_file(&request) or { panic(err) }\\n consume(owner)\\n println(owner.path())\\n}\\n\"},{\"module\":\"macosseatbelt\",\"name\":\"seatbelt_borrow_escape\",\"kind\":\"escape\",\"source\":\"module main\\nimport modules.sandbox.macosseatbelt\\nfn leak() &string {\\n request := macosseatbelt.ConfigRequest{}\\n owner := macosseatbelt.new_config_file(&request) or { panic(err) }\\n return owner.path()\\n}\\nfn main() { println(leak()) }\\n\"},{\"module\":\"codelens\",\"name\":\"codelens_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.editor.codelens\\nfn take(x codelens.CodeLensLine) codelens.CodeLensLine { return x }\\nfn main() {\\n a := codelens.CodeLensLine{}\\n b := take(a)\\n println(a.items.len)\\n println(b.items.len)\\n}\\n\"},{\"module\":\"codelens\",\"name\":\"codelens_borrow_escape\",\"kind\":\"escape\",\"source\":\"module main\\nimport modules.editor.codelens\\nfn leak() &codelens.RendererData {\\n e := codelens.new_editor(codelens.NativeResource{id: 1})\\n r := codelens.build_code_lens_renderer(codelens.CodeLensLine{}, e.identity.downgrade())\\n return r.data.get()\\n}\\nfn main() { println(leak().line.items.len) }\\n\"},{\"module\":\"projectdiff\",\"name\":\"projectdiff_native_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.git.projectdiff\\nfn release(_ projectdiff.NativeKind, _ u64) {}\\nfn consume(owner projectdiff.NativeHandle) { assert owner.id == 1 }\\nfn main() {\\n owner := projectdiff.new_native_handle(1, .project, release)\\n consume(owner)\\n println(owner.id)\\n}\\n\"},{\"module\":\"projectdiff\",\"name\":\"projectdiff_task_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.git.projectdiff\\nfn consume(task projectdiff.SaveDiffBaseTask) { println(task) }\\nfn main() {\\n task := projectdiff.save_project_diff_base(1, 2, projectdiff.DiffBase{kind: .head})\\n consume(task)\\n consume(task)\\n}\\n\"},{\"module\":\"projectdiff\",\"name\":\"projectdiff_borrow_escape\",\"kind\":\"escape\",\"source\":\"module main\\nimport modules.git.projectdiff\\nfn release(_ projectdiff.NativeKind, _ u64) {}\\nfn leak() &projectdiff.DiffBase {\\n host := projectdiff.Host{}\\n project := projectdiff.new_native_handle(1, .project, release)\\n workspace := projectdiff.new_native_handle(2, .workspace, release)\\n view := projectdiff.new_project_diff(project, workspace, &host) or { panic(err) }\\n lease := projectdiff.diff_base(&view, &host) or { panic(err) }\\n return lease.get()\\n}\\nfn main() { println(leak().kind) }\\n\"},{\"module\":\"markdownparser\",\"name\":\"markdownparser_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.ui.markdownparser\\nfn main() {\\n first := markdownparser.shared_text('payload'.to_owned())\\n second := first\\n println(second.copy_text())\\n println(first.copy_text())\\n}\\n\"},{\"module\":\"markdownparser\",\"name\":\"markdownparser_borrow_escape\",\"kind\":\"escape\",\"source\":\"module main\\nimport modules.ui.markdownparser\\nfn escaped_text() &string {\\n local := markdownparser.shared_text('payload'.to_owned())\\n view := local.borrow() or { panic('missing text') }\\n return view\\n}\\nfn main() { println(escaped_text()) }\\n\"},{\"module\":\"vimvisual\",\"name\":\"vimvisual_move\",\"kind\":\"move\",\"source\":\"module main\\nimport modules.vim.vimvisual\\nfn take(x vimvisual.Vim) vimvisual.Vim { return x }\\nfn main() {\\n a := vimvisual.Vim{}\\n b := take(a)\\n println(a.editor.selections.len)\\n println(b.editor.selections.len)\\n}\\n\"}]")

def main():
    BUILD.mkdir(parents=True, exist_ok=True)
    compiler = os.environ.get("V_COMPILER", "v")
    results = []
    failed = False
    for probe in PROBES:
        if not (repo_path(ROOT, probe["module"])).is_dir():
            continue
        path = BUILD / (probe["name"] + ".v")
        path.write_text(probe["source"])
        command = [compiler, "-ownership", "-gc", "none", "-enable-globals",
                   "-cc", "gcc", "-nocache", "-no-parallel",
                   "-path", f"{ROOT}|@vlib|@vmodules", "-check", str(path)]
        run = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, timeout=180)
        output = run.stdout + run.stderr
        (BUILD / (probe["name"] + ".log")).write_text(output)
        diagnostic = r"use of moved value" if probe["kind"] == "move" else r"cannot return a reference to local storage"
        expected = run.returncode != 0 and re.search(diagnostic, output) is not None
        unrelated = re.search(r"(unknown (?:function|method|type|field)|unexpected token|cannot import|error:.*syntax)", output)
        passed = expected and not unrelated
        results.append({"probe": probe["name"], "exit_code": run.returncode,
                        "expected_diagnostic": diagnostic, "passed": bool(passed)})
        if not passed:
            failed = True
            print(f"Ownership probe failed: {probe['name']}")
            print(output)
    (BUILD / "results.json").write_text(json.dumps(results, indent=2) + "\n")
    print(json.dumps({"ownership_probes": results}, indent=2))
    raise SystemExit(1 if failed else 0)

if __name__ == "__main__":
    main()
