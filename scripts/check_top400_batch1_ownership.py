#!/usr/bin/env python3
"""Compile invalid ownership examples and run paired native and sanitized controls.

Every negative case uses a public API from one of this batch's ten modules.
--emit-only writes reviewable fixtures under build without invoking V. A negative
passes only when all error diagnostics name its own fixture and expected ownership
failure; a missing symbol or module/compiler error cannot count as a rejection.
"""
from repository_layout import in_module, repo_path
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "top400_batch1" / "ownership"
MODULES = ['linuxsandbox', 'predictioncli', 'uiscrollbar', 'acpconnection', 'devcontainerclient', 'vimsearch', 'openairesponses', 'threadworktreearchive', 'commandpalette', 'workspacedock']

CASES = {'linuxsandbox_resource_move': ('linuxsandbox',
                                'use of moved value',
                                'module main\n'
                                'import modules.sandbox.linuxsandbox\n'
                                'fn consume(value linuxsandbox.NativeResource) { drop_owned(value) }\n'
                                'fn main() {\n'
                                ' owner := linuxsandbox.NativeResource{}\n'
                                ' consume(owner)\n'
                                ' consume(owner)\n'
                                '}\n'),
 'predictioncli_resource_move': ('predictioncli',
                                 'use of moved value',
                                 'module main\n'
                                 'import modules.agent.edit_prediction.predictioncli\n'
                                 'fn consume(value predictioncli.Resource) { drop_owned(value) }\n'
                                 'fn main() {\n'
                                 ' owner := predictioncli.Resource{}\n'
                                 ' consume(owner)\n'
                                 ' consume(owner)\n'
                                 '}\n'),
 'uiscrollbar_resource_move': ('uiscrollbar',
                               'use of moved value',
                               'module main\n'
                               'import modules.ui.uiscrollbar\n'
                               'fn consume(value uiscrollbar.Resource) { drop_owned(value) }\n'
                               'fn main() {\n'
                               ' owner := uiscrollbar.Resource{}\n'
                               ' consume(owner)\n'
                               ' consume(owner)\n'
                               '}\n'),
 'acpconnection_resource_move': ('acpconnection',
                                 'use of moved value',
                                 'module main\n'
                                 'import modules.agent.acp.acpconnection\n'
                                 'fn consume(value acpconnection.NativeResource) { drop_owned(value) }\n'
                                 'fn main() {\n'
                                 ' owner := acpconnection.NativeResource{}\n'
                                 ' consume(owner)\n'
                                 ' consume(owner)\n'
                                 '}\n'),
 'openairesponses_resource_move': ('openairesponses',
                                   'use of moved value',
                                   'module main\n'
                                   'import modules.llm.providers.openairesponses\n'
                                   'fn consume(value openairesponses.Resource) { drop_owned(value) }\n'
                                   'fn main() {\n'
                                   ' owner := openairesponses.Resource{}\n'
                                   ' consume(owner)\n'
                                   ' consume(owner)\n'
                                   '}\n'),
 'threadworktreearchive_resource_move': ('threadworktreearchive',
                                         'use of moved value',
                                         'module main\n'
                                         'import modules.agent.threadworktreearchive\n'
                                         'fn consume(value threadworktreearchive.Resource) { '
                                         'drop_owned(value) }\n'
                                         'fn main() {\n'
                                         ' owner := threadworktreearchive.Resource{}\n'
                                         ' consume(owner)\n'
                                         ' consume(owner)\n'
                                         '}\n'),
 'workspacedock_resource_move': ('workspacedock',
                                 'use of moved value',
                                 'module main\n'
                                 'import modules.workspace.workspacedock\n'
                                 'fn consume(value workspacedock.NativeResource) { drop_owned(value) }\n'
                                 'fn main() {\n'
                                 ' owner := workspacedock.NativeResource{}\n'
                                 ' consume(owner)\n'
                                 ' consume(owner)\n'
                                 '}\n'),
 'linuxsandbox_borrow_escape': ('linuxsandbox',
                                'cannot return a reference to local storage',
                                'module main\n'
                                'import modules.sandbox.linuxsandbox\n'
                                "fn invalid['a]() linuxsandbox.BorrowedFd['a] {\n"
                                ' owner := linuxsandbox.NativeResource{}\n'
                                ' return owner.borrow_fd()\n'
                                '}\n'
                                'fn main() { view := invalid(); println(view.raw()) }\n'),
 'predictioncli_borrow_escape': ('predictioncli',
                                 'cannot return a reference to local storage',
                                 'module main\n'
                                 'import modules.agent.edit_prediction.predictioncli\n'
                                 'fn invalid() &predictioncli.Resource {\n'
                                 ' owner := predictioncli.new_object(predictioncli.Resource{}, '
                                 '.project)\n'
                                 ' return owner.resource()\n'
                                 '}\n'
                                 'fn main() { println(invalid().id) }\n'),
 'uiscrollbar_borrow_escape': ('uiscrollbar',
                               'cannot return a reference to local storage',
                               'module main\n'
                               'import modules.ui.uiscrollbar\n'
                               'fn invalid() &uiscrollbar.Resource {\n'
                               ' owner := uiscrollbar.new_handle(uiscrollbar.Resource{}, '
                               'uiscrollbar.HandleOps{}, .scroll)\n'
                               ' return owner.native()\n'
                               '}\n'
                               'fn main() { println(invalid().id) }\n'),
 'acpconnection_borrow_escape': ('acpconnection',
                                 'cannot return a reference to local storage',
                                 'module main\n'
                                 'import modules.agent.acp.acpconnection\n'
                                 'fn invalid() &string {\n'
                                 " owner := acpconnection.shared_text('owned'.to_owned())\n"
                                 ' return owner.as_str()\n'
                                 '}\n'
                                 'fn main() { println(*invalid()) }\n'),
 'openairesponses_borrow_escape': ('openairesponses',
                                   'cannot return a reference to local storage',
                                   'module main\n'
                                   'import modules.llm.providers.openairesponses\n'
                                   'fn invalid() &string {\n'
                                   " owner := openairesponses.shared_text('owned'.to_owned())\n"
                                   ' return owner.get()\n'
                                   '}\n'
                                   'fn main() { println(*invalid()) }\n'),
 'threadworktreearchive_borrow_escape': ('threadworktreearchive',
                                         'cannot return a reference to local storage',
                                         'module main\n'
                                         'import modules.agent.threadworktreearchive\n'
                                         'fn invalid() &threadworktreearchive.Resource {\n'
                                         ' owner := '
                                         'threadworktreearchive.new_entity(threadworktreearchive.Resource{})\n'
                                         ' return owner.resource()\n'
                                         '}\n'
                                         'fn main() { println(invalid().id) }\n'),
 'workspacedock_borrow_escape': ('workspacedock',
                                 'cannot return a reference to local storage',
                                 'module main\n'
                                 'import modules.workspace.workspacedock\n'
                                 'fn invalid() &workspacedock.PanelHandle {\n'
                                 " owner := workspacedock.new_panel(1, 'probe'.to_owned(), "
                                 'workspacedock.PanelApi{}, workspacedock.NativeResource{})\n'
                                 ' view := owner.view()\n'
                                 ' return view.handle()\n'
                                 '}\n'
                                 'fn main() { println(invalid().strong_count()) }\n'),
 'devcontainerclient_resource_move': ('devcontainerclient',
                                      'use of moved value',
                                      'module main\n'
                                      'import modules.project.devcontainerclient\n'
                                      'fn consume(value devcontainerclient.NativeResource) { '
                                      'drop_owned(value) }\n'
                                      'fn main() { owner := devcontainerclient.NativeResource{}; '
                                      'consume(owner); consume(owner) }\n'),
 'vimsearch_resource_move': ('vimsearch',
                             'use of moved value',
                             'module main\n'
                             'import modules.vim.vimsearch\n'
                             'fn consume(value vimsearch.Resource) { drop_owned(value) }\n'
                             'fn main() { owner := vimsearch.Resource{}; consume(owner); consume(owner) '
                             '}\n'),
 'commandpalette_resource_move': ('commandpalette',
                                  'use of moved value',
                                  'module main\n'
                                  'import modules.ui.commandpalette\n'
                                  'fn consume(value commandpalette.Resource) { drop_owned(value) }\n'
                                  'fn main() { owner := commandpalette.Resource{}; consume(owner); '
                                  'consume(owner) }\n'),
 'devcontainerclient_borrow_escape': ('devcontainerclient',
                                      'cannot return a reference to local storage',
                                      'module main\n'
                                      'import modules.project.devcontainerclient\n'
                                      'fn invalid() &devcontainerclient.NativeResource {\n'
                                      ' owner := devcontainerclient.new_object(.workspace, '
                                      "devcontainerclient.NativeResource{}, ''.to_owned())\n"
                                      ' return owner.native()\n'
                                      '}\n'
                                      'fn main() { println(invalid().id) }\n'),
 'vimsearch_borrow_escape': ('vimsearch',
                             'cannot return a reference to local storage',
                             'module main\n'
                             'import modules.vim.vimsearch\n'
                             'fn invalid() &vimsearch.Resource {\n'
                             ' owner := vimsearch.new_vim(vimsearch.Resource{}, vimsearch.Host{}, '
                             'vimsearch.VimInit{})\n'
                             ' return vimsearch.native_resource(&owner)\n'
                             '}\n'
                             'fn main() { println(invalid().id()) }\n'),
 'commandpalette_borrow_escape': ('commandpalette',
                                  'cannot return a reference to local storage',
                                  'module main\n'
                                  'import modules.ui.commandpalette\n'
                                  'fn invalid() &commandpalette.Resource {\n'
                                  ' owner := commandpalette.new_entity(commandpalette.Resource{})\n'
                                  ' return owner.native()\n'
                                  '}\n'
                                  'fn main() { println(invalid().id) }\n')}

POSITIVES = {'linuxsandbox': 'module main\n'
                 'import modules.sandbox.linuxsandbox\n'
                 '__global releases int\n'
                 'fn released(_ u64, fd int) { assert fd == 12; releases++ }\n'
                 'fn main() {\n'
                 ' owner := linuxsandbox.NativeResource{id: 7, raw_fd: 12, release: released}\n'
                 ' {\n'
                 '  view := owner.borrow_fd()\n'
                 '  assert view.raw() == 12\n'
                 ' }\n'
                 ' drop_owned(owner)\n'
                 ' assert releases == 1\n'
                 '}\n',
 'predictioncli': 'module main\n'
                  'import modules.agent.edit_prediction.predictioncli\n'
                  '__global releases int\n'
                  'fn released(_ voidptr, id u64) { assert id == 7; releases++ }\n'
                  'fn main() {\n'
                  ' owner := predictioncli.new_object(predictioncli.Resource{id: 7, release: released}, '
                  '.project)\n'
                  ' duplicate := owner.clone()\n'
                  ' {\n'
                  '  view := owner.resource()\n'
                  '  assert view.id == 7 && owner.strong_count() == 2\n'
                  ' }\n'
                  ' drop_owned(duplicate)\n'
                  ' assert owner.strong_count() == 1\n'
                  ' drop_owned(owner)\n'
                  ' assert releases == 1\n'
                  '}\n',
 'uiscrollbar': 'module main\n'
                'import modules.ui.uiscrollbar\n'
                '__global releases int\n'
                'fn released(id u64) { assert id == 7; releases++ }\n'
                'fn main() {\n'
                ' owner := uiscrollbar.new_handle(uiscrollbar.Resource{id: 7, release: released}, '
                'uiscrollbar.HandleOps{}, .scroll)\n'
                ' duplicate := owner.clone()\n'
                ' {\n'
                '  view := owner.native()\n'
                '  assert view.id == 7\n'
                ' }\n'
                ' drop_owned(duplicate)\n'
                ' assert releases == 0\n'
                ' drop_owned(owner)\n'
                ' assert releases == 1\n'
                '}\n',
 'acpconnection': 'module main\n'
                  'import modules.agent.acp.acpconnection\n'
                  '__global releases int\n'
                  'fn released(pointer voidptr) { releases++; unsafe { free(pointer) } }\n'
                  'fn main() {\n'
                  " owner := acpconnection.shared_text('owned'.to_owned())\n"
                  ' duplicate := owner.clone()\n'
                  ' {\n'
                  '  view := owner.as_str()\n'
                  "  assert *view == 'owned' && owner.strong_count() == 2\n"
                  ' }\n'
                  ' drop_owned(duplicate)\n'
                  ' assert owner.strong_count() == 1\n'
                  ' drop_owned(owner)\n'
                  ' resource := acpconnection.NativeResource{context: unsafe { malloc(1) }, release: '
                  'released}\n'
                  ' drop_owned(resource)\n'
                  ' assert releases == 1\n'
                  '}\n',
 'openairesponses': 'module main\n'
                    'import modules.llm.providers.openairesponses\n'
                    '__global releases int\n'
                    'fn released(id u64) { assert id == 7; releases++ }\n'
                    'fn main() {\n'
                    " owner := openairesponses.shared_text('owned'.to_owned())\n"
                    ' duplicate := owner.clone()\n'
                    ' {\n'
                    '  view := owner.get()\n'
                    "  assert *view == 'owned' && owner.strong_count() == 2\n"
                    ' }\n'
                    ' drop_owned(duplicate)\n'
                    ' assert owner.strong_count() == 1\n'
                    ' drop_owned(owner)\n'
                    ' resource := openairesponses.Resource{id: 7, release: released}\n'
                    ' drop_owned(resource)\n'
                    ' assert releases == 1\n'
                    '}\n',
 'threadworktreearchive': 'module main\n'
                          'import modules.agent.threadworktreearchive\n'
                          '__global releases int\n'
                          'fn released(id u64) { assert id == 7; releases++ }\n'
                          'fn main() {\n'
                          ' owner := '
                          'threadworktreearchive.new_entity(threadworktreearchive.Resource{id: 7, '
                          'release: released})\n'
                          ' duplicate := owner.clone()\n'
                          ' {\n'
                          '  view := owner.resource()\n'
                          '  assert view.id == 7 && owner.strong_count() == 2\n'
                          ' }\n'
                          ' drop_owned(duplicate)\n'
                          ' assert owner.strong_count() == 1\n'
                          ' drop_owned(owner)\n'
                          ' assert releases == 1\n'
                          '}\n',
 'workspacedock': 'module main\n'
                  'import modules.workspace.workspacedock\n'
                  '__global releases int\n'
                  'fn released(_ voidptr, id u64) { assert id == 7; releases++ }\n'
                  'fn main() {\n'
                  " owner := workspacedock.new_panel(1, 'probe'.to_owned(), workspacedock.PanelApi{}, "
                  'workspacedock.NativeResource{handle: 7, release: released})\n'
                  ' duplicate := owner.clone()\n'
                  ' {\n'
                  '  view := owner.view()\n'
                  '  borrowed := view.handle()\n'
                  '  assert borrowed.strong_count() == 2\n'
                  ' }\n'
                  ' drop_owned(duplicate)\n'
                  ' assert owner.strong_count() == 1\n'
                  ' drop_owned(owner)\n'
                  ' assert releases == 1\n'
                  '}\n',
 'devcontainerclient': 'module main\n'
                       'import modules.project.devcontainerclient\n'
                       '__global releases int\n'
                       'fn released(_ voidptr, id u64) { assert id == 7; releases++ }\n'
                       'fn main() {\n'
                       ' owner := devcontainerclient.new_object(.workspace, '
                       "devcontainerclient.NativeResource{id: 7, release: released}, ''.to_owned())\n"
                       ' duplicate := owner.clone()\n'
                       ' {\n'
                       '  view := owner.native()\n'
                       '  assert view.id == 7 && owner.strong_count() == 2\n'
                       ' }\n'
                       ' drop_owned(duplicate)\n'
                       ' assert owner.strong_count() == 1\n'
                       ' drop_owned(owner)\n'
                       ' assert releases == 1\n'
                       '}\n',
 'vimsearch': 'module main\n'
              'import modules.vim.vimsearch\n'
              '__global releases int\n'
              'fn released(id u64) { assert id == 7; releases++ }\n'
              'fn main() {\n'
              ' owner := vimsearch.new_vim(vimsearch.resource(7, released), vimsearch.Host{}, '
              'vimsearch.VimInit{})\n'
              ' duplicate := owner.clone()\n'
              ' {\n'
              '  view := vimsearch.native_resource(&owner)\n'
              '  assert view.id() == 7 && owner.strong_count() == 2\n'
              ' }\n'
              ' drop_owned(duplicate)\n'
              ' assert owner.strong_count() == 1\n'
              ' drop_owned(owner)\n'
              ' assert releases == 1\n'
              '}\n',
 'commandpalette': 'module main\n'
                   'import modules.ui.commandpalette\n'
                   '__global releases int\n'
                   'fn released(id u64) { assert id == 7; releases++ }\n'
                   'fn main() {\n'
                   ' owner := commandpalette.new_entity(commandpalette.Resource{id: 7, release: '
                   'released})\n'
                   ' duplicate := owner.clone()\n'
                   ' {\n'
                   '  view := owner.native()\n'
                   '  assert view.id == 7\n'
                   ' }\n'
                   ' drop_owned(duplicate)\n'
                   ' assert releases == 0\n'
                   ' drop_owned(owner)\n'
                   ' assert releases == 1\n'
                   '}\n'}


SANITIZER_ENV = {"ASAN_OPTIONS": "detect_leaks=0:halt_on_error=1", "UBSAN_OPTIONS": "halt_on_error=1"}
DIAGNOSTIC = re.compile(r"^(?P<path>.+):(?P<line>\d+):(?P<column>\d+): (?P<kind>error|warning|notice): (?P<message>.*)$")
FAILURE_PATTERN = re.compile(r"double string\.free\(\) detected|AddressSanitizer|UndefinedBehaviorSanitizer|runtime error:|V panic:|FAIL\s+\[")
SOURCE_SUFFIXES = {".v", ".c", ".h", ".m", ".mm", ".sql", ".hlsl", ".metal", ".wgsl"}


def ownership_rejection(output, code, timed_out, fixture, expected):
    """Accept only a normal compiler rejection located in the requested fixture."""
    diagnostics = []
    unexpected = []
    for line in output.splitlines():
        match = DIAGNOSTIC.fullmatch(line)
        if match:
            diagnostics.append(line)
            path = Path(match.group("path"))
            if not path.is_absolute():
                path = repo_path(ROOT, path)
            if (path.resolve() != fixture.resolve() or match.group("kind") != "error"
                    or not match.group("message").startswith(expected)):
                unexpected.append(line)
        elif re.search(r"\b(?:error|warning|notice):", line):
            unexpected.append(line)
    passed = (code == 1 and not timed_out and bool(diagnostics) and not unexpected
              and not FAILURE_PATTERN.search(output))
    return bool(passed), diagnostics, unexpected


def module_hashes(modules):
    files = [path for module in modules for path in (repo_path(ROOT, module)).rglob("*")
             if path.is_file() and path.suffix in SOURCE_SUFFIXES]
    return {str(path.relative_to(ROOT)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in sorted(files)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("modules", nargs="*", help="Optional subset; default is all ten")
    parser.add_argument("--emit-only", action="store_true", help="Write fixture sources without invoking V")
    args = parser.parse_args()
    unknown = sorted(set(args.modules)-set(MODULES))
    duplicates = sorted(module for module in set(args.modules) if args.modules.count(module)>1)
    if unknown or duplicates:
        parser.error(f"Unknown modules: {unknown}; duplicate modules: {duplicates}")
    selected = [module for module in MODULES if not args.modules or module in args.modules]
    full_batch = set(selected) == set(MODULES)
    tag = "__".join(selected)
    fixtures = OUT / "fixtures"
    fixtures.mkdir(parents=True, exist_ok=True)
    negative_paths = {}
    positive_paths = {}
    for name, (module, expected, source_text) in CASES.items():
        if module not in selected:
            continue
        path = fixtures / f"{name}.v"
        path.write_text(source_text)
        negative_paths[name] = path
    for module in selected:
        path = fixtures / f"{module}_positive.v"
        path.write_text(POSITIVES[module])
        positive_paths[module] = path
    if len(negative_paths) != 2 * len(selected) or len(positive_paths) != len(selected):
        raise RuntimeError("Each module must have two negative cases and one paired positive control")
    for module in selected:
        expectations = {expected for case_module, expected, _ in CASES.values() if case_module == module}
        if expectations != {"use of moved value", "cannot return a reference to local storage"}:
            raise RuntimeError(f"{module} must have both move and borrow-escape negative controls")
    if args.emit_only:
        print(json.dumps({"selection": selected, "negative_fixtures": {key:str(path.relative_to(ROOT)) for key,path in negative_paths.items()},
                          "positive_fixtures": {key:str(path.relative_to(ROOT)) for key,path in positive_paths.items()},
                          "positive_control_modes": ["native", "address_and_undefined_sanitizers"],
                          "compiler_invoked": False}, indent=2))
        return
    compiler_name = os.environ.get("V_COMPILER", "v")
    compiler = Path(shutil.which(compiler_name) or compiler_name).resolve()
    if not compiler.is_file():
        raise SystemExit(f"Compiler not found: {compiler}")
    source = Path(os.environ.get("V_SOURCE_ROOT", str(compiler.parent))).resolve()

    def compiler_git(*arguments):
        return subprocess.check_output(["git", "-C", str(source), *arguments], text=True).strip()

    revision = compiler_git("rev-parse", "HEAD")
    modified = bool(compiler_git("diff", "HEAD", "--name-only"))
    if modified:
        raise SystemExit("The compiler source has tracked modifications")
    binary_hash = hashlib.sha256(compiler.read_bytes()).hexdigest()
    environment = os.environ.copy()
    temporary = Path(environment.get("TMPDIR", str(OUT / "tmp"))).resolve()
    if not temporary.is_dir() or not os.access(temporary, os.W_OK):
        temporary = OUT / "tmp"
        temporary.mkdir(parents=True, exist_ok=True)
    environment["TMPDIR"] = str(temporary)
    version = subprocess.check_output([str(compiler), "-version"], env=environment, text=True).strip()
    reported_hash = re.search(r"\b([0-9a-f]{7,40})\s*$", version)
    if not reported_hash or not revision.startswith(reported_hash.group(1)):
        raise SystemExit("Compiler version does not identify the V_SOURCE_ROOT revision")
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals", "-cc", "gcc", "-no-parallel", "-path", f"{ROOT}|@vlib|@vmodules"]
    sanitizer_flags = ["-g", "-cflags", "-fsanitize=address,undefined -fno-omit-frame-pointer", "-ldflags", "-fsanitize=address,undefined"]
    before = module_hashes(selected)
    if not before or any(not any(in_module(path, module) for path in before) for module in selected):
        raise RuntimeError("A selected module has no production files")
    report = {"selection": selected,
              "compiler": {"version": version, "revision": revision, "source_modified": modified,
                           "ownership_enabled": True, "path": str(compiler), "source_root": str(source),
                           "binary_sha256": binary_hash},
              "sanitizer_environment": SANITIZER_ENV, "leak_detection": False,
              "validated_files_sha256": before,
              "cases": [], "positive_controls": [], "steps": [], "passed": False}
    report_path = OUT / ("results.json" if full_batch else f"focused_results_{tag}.json")

    def save():
        report_path.write_text(json.dumps(report, indent=2)+"\n")

    def run(label, command, timeout=180, extra_env=None):
        start = time.monotonic()
        log = OUT / f"{label}.log"
        actual_env = dict(environment, **(extra_env or {}))
        try:
            result = subprocess.run(command, cwd=ROOT, env=actual_env, text=True,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
            code, output, timed_out = result.returncode, result.stdout, False
        except subprocess.TimeoutExpired as error:
            output = error.stdout or ""
            if isinstance(output, bytes):
                output = output.decode(errors="replace")
            output += f"\nControl timed out after {timeout} seconds\n"
            code, timed_out = 124, True
        log.write_text(output)
        diagnostic = bool(FAILURE_PATTERN.search(output) or any(DIAGNOSTIC.fullmatch(line) for line in output.splitlines()))
        report["steps"].append({"label":label, "command":command,
                                "environment":{"TMPDIR":str(temporary), **(extra_env or {})}, "exit_code":code,
                                "timed_out":timed_out, "duration_seconds":round(time.monotonic()-start,3),
                                "runtime_or_compiler_diagnostic": diagnostic, "log":str(log.relative_to(ROOT))})
        save()
        return code, output, timed_out, diagnostic

    save()
    for name, path in negative_paths.items():
        module, expected, _ = CASES[name]
        code, output, timed_out, _ = run(name, [str(compiler), *flags, "-check", str(path)])
        rejected, diagnostics, unexpected = ownership_rejection(output, code, timed_out, path, expected)
        report["steps"][-1]["passed"] = rejected
        report["cases"].append({"case":name, "module":module, "expected":expected, "rejected":rejected,
                                 "source":str(path.relative_to(ROOT)), "sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
                                 "diagnostics":diagnostics, "unexpected_diagnostics":unexpected})
        save()
        if not rejected:
            raise RuntimeError(f"{name}: expected only {expected!r} in this fixture; exit {code}\n{output}")
    for module, path in positive_paths.items():
        control = {"module":module, "passed":False, "source":str(path.relative_to(ROOT)),
                   "sha256":hashlib.sha256(path.read_bytes()).hexdigest()}
        report["positive_controls"].append(control)
        for sanitized in (False, True):
            mode = "sanitizer" if sanitized else "native"
            suffix = "_sanitized" if sanitized else ""
            binary = OUT / f"{module}_positive{suffix}"
            label = f"{module}_positive{suffix}"
            extra_flags = sanitizer_flags if sanitized else []
            code, output, timed_out, diagnostic = run(f"{label}_build", [str(compiler), *flags, *extra_flags, "-o", str(binary), str(path)])
            built = code == 0 and not timed_out and not diagnostic
            report["steps"][-1]["passed"] = built
            save()
            if not built:
                raise RuntimeError(f"{module} {mode} positive control failed to compile\n{output}")
            code, output, timed_out, diagnostic = run(f"{label}_run", [str(binary)], timeout=60,
                                                      extra_env=SANITIZER_ENV if sanitized else None)
            passed = code == 0 and not timed_out and not diagnostic and not output.strip()
            report["steps"][-1]["passed"] = passed
            control[f"{mode}_passed"] = passed
            save()
            if not passed:
                raise RuntimeError(f"{module} {mode} positive control failed\n{output}")
        control["passed"] = control["native_passed"] and control["sanitizer_passed"]
        save()
    if module_hashes(selected) != before:
        raise RuntimeError("Module source changed while ownership controls ran")
    if (compiler_git("rev-parse", "HEAD") != revision or compiler_git("diff", "HEAD", "--name-only")
            or hashlib.sha256(compiler.read_bytes()).hexdigest() != binary_hash):
        raise RuntimeError("Compiler source or binary changed while ownership controls ran")
    report["frozen_hashes_verified"] = True
    report["positive_native_control"] = True
    report["positive_sanitizer_control"] = True
    report["positive_native_controls"] = len(report["positive_controls"])
    report["positive_address_sanitizer_controls"] = len(report["positive_controls"])
    report["positive_undefined_behavior_sanitizer_controls"] = len(report["positive_controls"])
    report["rejected_cases"] = len(report["cases"])
    report["passed"] = True
    save()
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
