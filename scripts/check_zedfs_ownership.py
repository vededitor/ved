#!/usr/bin/env python3
"""Exact-line ownership rejection and native cancellation/release control for rank 62."""
from repository_layout import validation_output
from pathlib import Path
import json, os, re, subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build'/'zedfs'/'ownership'
BUILD.mkdir(parents=True,exist_ok=True)
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
HEADER = 'module main\nimport modules.storage.zedfs\nfn release(_ zedfs.NativeKind, _ u64) {}\nfn parent(_ &zedfs.Path) zedfs.PathChoice { return zedfs.PathChoice{} }\nfn join(a &zedfs.Path, _ &zedfs.Path) zedfs.Path { return zedfs.clone_path(a) }\nfn strip(_ &zedfs.Path, _ &zedfs.Path) zedfs.PathChoice { return zedfs.PathChoice{} }\nfn flag(_ &zedfs.Path) bool { return false }\nfn text(p &zedfs.Path) string { return p.raw.clone() }\nfn begin(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) zedfs.NativeTicket { return zedfs.NativeTicket{owner: zedfs.native_handle(20,.operation,release),poll:poll,cancel:cancel} }\nfn poll(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) zedfs.NativeReply { return zedfs.NativeReply{status:.pending} }\nfn cancel(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) {}\nfn watcher(_ &zedfs.NativeHandle, kind zedfs.WatcherKind, _ &zedfs.NativeHandle) zedfs.NativeHandle { return zedfs.native_handle(if kind==.native {u64(3)} else {u64(4)},.watcher,release) }\nfn now(_ &zedfs.NativeHandle) u64 {return 1}\nfn log(_ &zedfs.NativeHandle,_ string,_ string){}\nfn make_fs() zedfs.Fs {return zedfs.new_real_fs(zedfs.Host{owner:zedfs.native_handle(1,.host,release),paths:zedfs.PathHooks{parent:parent,join:join,strip_prefix:strip,file_name:parent,is_relative:flag,is_empty:flag,display:text,debug:text},begin:begin,synchronous:poll,new_watcher:watcher,now_ns:now,log:log},zedfs.native_handle(2,.executor,release),[]zedfs.Path{})}\nfn consume_fs(value zedfs.Fs) { _=zedfs.fs_strong_count(&value) }\nfn consume_task(value zedfs.FsTask) { _=zedfs.fs_strong_count(&value.fs) }\nfn consume_handle(value zedfs.NativeHandle) { _=value.id }\n'
CASES = {'moved_fs': ('fn main(){\n fs:=make_fs()\n consume_fs(fs)\n println(zedfs.fs_strong_count(&fs)) // rejected here\n}\n', 'use of moved value'), 'fs_move_while_borrowed': ('fn main(){\n fs:=make_fs()\n borrowed:=&fs\n consume_fs(fs) // rejected here\n println(zedfs.fs_strong_count(borrowed))\n}\n', 'borrowed'), 'moved_task': ("fn main(){\n fs:=make_fs()\n p:=zedfs.path('/a')\n task:=zedfs.create_dir(&fs,&p)\n consume_task(task)\n println(zedfs.fs_strong_count(&task.fs)) // rejected here\n}\n", 'use of moved value'), 'task_move_while_borrowed': ("fn main(){\n fs:=make_fs()\n p:=zedfs.path('/a')\n task:=zedfs.create_dir(&fs,&p)\n borrowed:=&task\n consume_task(task) // rejected here\n println(zedfs.fs_strong_count(&borrowed.fs))\n}\n", 'borrowed'), 'moved_reader': ("fn main(){\n fs:=make_fs()\n p:=zedfs.path('/a')\n reader:=zedfs.AsyncReader{owner:zedfs.native_handle(10,.reader,release)}\n task:=zedfs.create_file_with(&fs,&p,reader)\n println(reader.owner.id) // rejected here\n consume_task(task)\n}\n", 'use of moved value'), 'handle_move_while_borrowed': ('fn main(){\n handle:=zedfs.native_handle(10,.file,release)\n borrowed:=&handle\n consume_handle(handle) // rejected here\n println(zedfs.native_strong_count(borrowed))\n}\n', 'borrowed'), 'moved_atomic_path': ("fn main(){\n fs:=make_fs()\n p:=zedfs.path('/a')\n task:=zedfs.atomic_write(&fs,p,'data'.clone())\n println(p.raw) // rejected here\n consume_task(task)\n}\n", 'use of moved value')}
results = []
for name, (body, expected) in CASES.items():
    source = HEADER + body
    line = next(i for i, text in enumerate(source.splitlines(), 1) if '// rejected here' in text)
    path = BUILD / (name + '.v')
    path.write_text(source)
    proc = subprocess.run([COMPILER, *FLAGS, '-check', str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    wanted = [(p,n,m) for p,n,m in diagnostics if Path(p).name == path.name and int(n) == line and expected in m]
    unrelated = [d for d in diagnostics if d not in wanted]
    passed = proc.returncode != 0 and bool(wanted) and not unrelated
    results.append({'case': name, 'passed': passed, 'exit_code': proc.returncode, 'expected_line': line, 'expected_diagnostic': expected,
                    'diagnostics': [{'file': Path(p).name, 'line': int(n), 'message': m} for p,n,m in diagnostics]})
    print(name + ': ' + ('rejected as required' if passed else 'FAILED\n' + proc.stdout), flush=True)
positive = "module main\nimport modules.storage.zedfs\n__global (releases=map[u64]int{} cancellations=0)\nfn release(_ zedfs.NativeKind,id u64){releases[id]++;assert releases[id]==1}\nfn parent(_ &zedfs.Path) zedfs.PathChoice { return zedfs.PathChoice{} }\nfn join(a &zedfs.Path, _ &zedfs.Path) zedfs.Path { return zedfs.clone_path(a) }\nfn strip(_ &zedfs.Path, _ &zedfs.Path) zedfs.PathChoice { return zedfs.PathChoice{} }\nfn flag(_ &zedfs.Path) bool { return false }\nfn text(p &zedfs.Path) string { return p.raw.clone() }\nfn begin(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) zedfs.NativeTicket { return zedfs.NativeTicket{owner: zedfs.native_handle(20,.operation,release),poll:poll,cancel:cancel} }\nfn poll(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) zedfs.NativeReply { return zedfs.NativeReply{status:.pending} }\nfn cancel(_ &zedfs.NativeHandle, _ &zedfs.NativeRequest) {cancellations++}\nfn watcher(_ &zedfs.NativeHandle, kind zedfs.WatcherKind, _ &zedfs.NativeHandle) zedfs.NativeHandle { return zedfs.native_handle(if kind==.native {u64(3)} else {u64(4)},.watcher,release) }\nfn now(_ &zedfs.NativeHandle) u64 {return 1}\nfn log(_ &zedfs.NativeHandle,_ string,_ string){}\nfn make_fs() zedfs.Fs {return zedfs.new_real_fs(zedfs.Host{owner:zedfs.native_handle(1,.host,release),paths:zedfs.PathHooks{parent:parent,join:join,strip_prefix:strip,file_name:parent,is_relative:flag,is_empty:flag,display:text,debug:text},begin:begin,synchronous:poll,new_watcher:watcher,now_ns:now,log:log},zedfs.native_handle(2,.executor,release),[]zedfs.Path{})}\nfn consume_fs(value zedfs.Fs) { _=zedfs.fs_strong_count(&value) }\nfn consume_task(value zedfs.FsTask) { _=zedfs.fs_strong_count(&value.fs) }\nfn consume_handle(value zedfs.NativeHandle) { _=value.id }\n\nfn upgraded(values []zedfs.Fs) bool {defer {drop_owned(values)}; return values.len==1}\nfn consume_clone(value zedfs.Fs) {assert zedfs.fs_strong_count(&value)==2}\nfn fs_scope() zedfs.WeakFs {\n fs:=make_fs()\n borrowed:=&fs\n assert zedfs.fs_strong_count(borrowed)==1\n consume_clone(zedfs.clone_fs(&fs))\n weak:=zedfs.downgrade_fs(&fs)\n assert upgraded(zedfs.upgrade_fs(&weak))\n assert zedfs.fs_strong_count(&fs)==1\n p:=zedfs.path('/a')\n {\n  mut task:=zedfs.create_dir(&fs,&p)\n  assert zedfs.poll_task(mut task)==.pending\n  assert zedfs.fs_strong_count(&fs)==2\n }\n assert cancellations==1 && releases[20]==1\n assert zedfs.fs_strong_count(&fs)==1\n return weak\n}\nfn main(){\n weak:=fs_scope()\n assert !upgraded(zedfs.upgrade_fs(&weak))\n for id in [u64(1),2,3,4,20] { assert releases[id]==1 }\n println('zedfs ownership positive: direct borrow, clone, move, cancellation and exact final native release passed')\n}\n"
path = BUILD / 'positive.v'
path.write_text(positive)
binary = BUILD / 'positive'
proc = subprocess.run([COMPILER, *FLAGS, '-o', str(binary), str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'positive_compile.log').write_text(proc.stdout)
run_code = None
output = proc.stdout
if proc.returncode == 0:
    run = subprocess.run([str(binary)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / 'positive_run.log').write_text(run.stdout)
    run_code = run.returncode
    output = run.stdout
passed = proc.returncode == 0 and run_code == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output)
results.append({'case': 'borrow_clone_move_and_exact_native_release_positive_control', 'passed': passed, 'compile_exit_code': proc.returncode, 'run_exit_code': run_code})
print('native positive control: ' + ('passed' if passed else 'FAILED\n' + output), flush=True)
(validation_output(ROOT, 'fs_ownership_validation.json')).write_text(json.dumps({'module': 'zedfs', 'flags': FLAGS[:4], 'cases': results, 'all_passed': all(r['passed'] for r in results)}, indent=2) + '\n')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
