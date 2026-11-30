#!/usr/bin/env python3
"""Check exact-line ownership diagnostics and a native final-release control."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess
ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/contextmenu_ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
PATH_FLAGS = ['-path', f'{ROOT}|@vlib|@vmodules']
CASES = {'entry_moved_into_item': ("module main\nimport contextmenu\nfn main() {\n entry := contextmenu.entry_new('Owned'.to_owned())\n item := contextmenu.item_from_entry(entry)\n println(entry.label)\n println(item.kind)\n}\n", 'use of moved value', 6), 'menu_consumed_by_builder': ("module main\nimport contextmenu\nfn main() {\n menu := contextmenu.ContextMenu{}\n changed := contextmenu.menu_header(menu, 'Header'.to_owned())\n println(menu.items.len)\n println(changed.items.len)\n}\n", 'use of moved value', 6), 'handler_consumed_by_entry': ("module main\nimport contextmenu\nfn release(_ contextmenu.HandleKind, _ u64) {}\nfn main() {\n handler := contextmenu.Handler{captures: [contextmenu.new_native_handle(1, .callback, release)]}\n entry := contextmenu.entry_handler(contextmenu.entry_new('Call'), handler)\n println(handler.captures.len)\n println(entry.label)\n}\n", 'use of moved value', 7), 'native_handle_use_after_move': ('module main\nimport contextmenu\nfn release(_ contextmenu.HandleKind, _ u64) {}\nfn consume(handle contextmenu.NativeHandle) { _ = handle.id }\nfn main() {\n owner := contextmenu.new_native_handle(7, .callback, release)\n consume(owner)\n println(owner.id)\n}\n', 'use of moved value', 8), 'move_borrowed_native_handle': ('module main\nimport contextmenu\nfn release(_ contextmenu.HandleKind, _ u64) {}\nfn consume(handle contextmenu.NativeHandle) { _ = handle.id }\nfn main() {\n owner := contextmenu.new_native_handle(7, .callback, release)\n borrowed := &owner\n consume(owner)\n println(contextmenu.native_strong_count(borrowed))\n}\n', 'borrowed', 8)}

positive = "module main\nimport contextmenu\n__global (released int)\nfn release(_ contextmenu.HandleKind, _ u64) { released++ }\nfn consume(handle contextmenu.NativeHandle) { assert handle.id == 7 }\nfn use_menu() {\n mut menu := contextmenu.ContextMenu{}\n contextmenu.menu_push_item(mut menu, contextmenu.item_from_entry(contextmenu.entry_new('First')))\n contextmenu.menu_push_item(mut menu, contextmenu.item_from_entry(contextmenu.entry_disabled(contextmenu.entry_new('Unavailable'), true)))\n contextmenu.menu_select_nearest(mut menu, 1)\n assert contextmenu.menu_selected_index(&menu) == ?int(0)\n}\nfn exercise() {\n owner := contextmenu.new_native_handle(7, .callback, release)\n borrowed := &owner\n retained := contextmenu.clone_native(borrowed)\n assert contextmenu.native_strong_count(borrowed) == 2\n consume(retained)\n assert contextmenu.native_strong_count(borrowed) == 1\n use_menu()\n}\nfn main() { exercise(); assert released == 1 }\n"

results = []
for name, (source, expected, line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, '-check', *PATH_FLAGS, str(path)], cwd=ROOT, text=True, capture_output=True)
    output = result.stdout + result.stderr
    (BUILD / (name + '.log')).write_text(output)
    diagnostics = re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$', output, re.M)
    matching = [d for d in diagnostics if Path(d[0]).name == path.name and int(d[1]) == line and expected in d[3]]
    passed = result.returncode != 0 and len(matching) > 0 and len(matching) == len(diagnostics)
    results.append({'case': name, 'exit_code': result.returncode, 'expected_line': line,
                    'expected_diagnostic': expected, 'passed': passed,
                    'diagnostics': [{'file': Path(a).name, 'line': int(b), 'column': int(c), 'message': d} for a,b,c,d in diagnostics]})
    print(name + ': ' + ('passed' if passed else 'FAILED\n' + output), flush=True)

path = BUILD / 'borrow_clone_positive.v'
path.write_text(positive)
binary = BUILD / path.stem
compiled = subprocess.run([COMPILER, *FLAGS, *PATH_FLAGS, '-o', str(binary), str(path)], cwd=ROOT, text=True, capture_output=True)
(BUILD / 'borrow_clone_positive_compile.log').write_text(compiled.stdout + compiled.stderr)
executed = subprocess.run([str(binary)], cwd=ROOT, text=True, capture_output=True) if compiled.returncode == 0 else None
runtime_output = '' if executed is None else executed.stdout + executed.stderr
(BUILD / 'borrow_clone_positive_run.log').write_text(runtime_output)
passed = compiled.returncode == 0 and executed is not None and executed.returncode == 0 and 'double string.free() detected' not in runtime_output
results.append({'case': 'borrow_clone_positive', 'compiled': compiled.returncode == 0,
                'executed': executed is not None and executed.returncode == 0, 'passed': passed,
                'assertions': ['direct whole-owner borrow', 'consuming builder/item APIs', 'Arc counts 2 to 1', 'exactly one native final release']})
print('borrow_clone_positive: ' + ('passed' if passed else 'FAILED\n' + compiled.stdout + compiled.stderr + runtime_output), flush=True)
compiler = Path(shutil.which(COMPILER) or COMPILER).resolve()
binary_hash = hashlib.sha256(compiler.read_bytes()).hexdigest()
toolchain = json.loads((ROOT / 'docs/ranks_56_58_60_toolchain.json').read_text())
assert binary_hash == toolchain['ownership_compiler_binary_sha256']
record = {'compiler_commit': toolchain['commit'], 'compiler_sha256': binary_hash, 'flags': FLAGS,
          'negative_checks': len(CASES), 'positive_checks': 1, 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(r['passed'] for r in results): raise SystemExit(1)
(ROOT / 'docs/context_menu_ownership_validation.json').write_text(json.dumps(record, indent=2) + '\n')
