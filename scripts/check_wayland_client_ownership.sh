#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/wayland_client/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
root=Path.cwd();build=root/'build/wayland_client/ownership';compiler=os.environ['V_COMPILER']
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',f'{root}|@vlib|@vmodules']
common='module main\nimport waylandclient as wl\nfn release(_ wl.NativeKind, _ u64) {}\n'
cases={
'native_use_after_move':(common+'''fn consume(value wl.Native) { assert value.id == 1 }
fn main() {
 value := wl.new_native(1, .surface, 1, release)
 consume(value)
 println(value.id) // expected
}
''','use of moved value'),
'direct_borrow_prevents_move':(common+'''fn consume(value wl.Native) { assert value.id == 1 }
fn main() {
 value := wl.new_native(1, .surface, 1, release)
 borrowed := &value
 consume(value) // expected
 println(borrowed.id)
}
''','borrowed'),
'client_use_after_move':(common+'''fn consume(value wl.Client) { assert !wl.has_windows(&value) }
fn main() {
 value := wl.new_client(wl.State{}, wl.Host{})
 consume(value)
 println(wl.has_windows(&value)) // expected
}
''','use of moved value'),
'connection_is_linear':(common+'''fn consume(value wl.Connection) { assert !wl.has_windows(&value.client) }
fn main() {
 value := wl.Connection{client:wl.new_client(wl.State{}, wl.Host{})}
 consume(value)
 println(wl.has_windows(&value.client)) // expected
}
''','use of moved value'),
'weak_capture_use_after_move':(common+'''fn consume(value wl.WeakClient) { owners := wl.try_get_client(&value); assert owners.values.len == 1 }
fn main() {
 client := wl.new_client(wl.State{}, wl.Host{})
 value := wl.downgrade_client(&client)
 consume(value)
 owners := wl.try_get_client(&value) // expected
 println(owners.values.len)
}
''','use of moved value'),
'consumed_timer_capture':(common+'''fn consume(value wl.Timer) { assert value.delay_ns == 10 }
fn main() {
 client := wl.new_client(wl.State{}, wl.Host{})
 value := wl.Timer{client:wl.downgrade_client(&client), delay_ns:10}
 consume(value)
 println(value.delay_ns) // expected
}
''','use of moved value'),
}
results=[]
for name,(source,expected) in cases.items():
 path=build/(name+'.v');path.write_text(source);line=next(i for i,s in enumerate(source.splitlines(),1) if '// expected' in s)
 command=[compiler,*flags,'-check',str(path)]
 result=subprocess.run(command,cwd=root,text=True,capture_output=True);output=result.stdout+result.stderr
 (build/(name+'.log')).write_text(output)
 diagnostics=re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$',output,re.M)
 matching=[d for d in diagnostics if Path(d[0]).name==path.name and int(d[1])==line and expected in d[3]]
 passed=result.returncode!=0 and bool(matching) and len(matching)==len(diagnostics)
 results.append({'case':name,'exit_code':result.returncode,'expected_line':line,'expected_diagnostic':expected,'passed':passed,'diagnostics':[{'file':Path(a).name,'line':int(b),'column':int(c),'message':d} for a,b,c,d in diagnostics]})
 print(name+': '+('passed' if passed else 'FAILED\n'+output),flush=True)
positive='''module main
import waylandclient as wl
__global released int
fn release(_ wl.NativeKind, _ u64) { released++ }
fn consume(value wl.Native) { assert value.id == 1 }
fn consume_list(values wl.NativeList) { assert values.values.len == 1 }
fn exercise_client(owner &wl.Native) {
 mut state := wl.State{}
 state.resources[int(wl.NativeKind.other)] = wl.clone_native(owner)
 client := wl.new_client(state, wl.Host{})
 assert wl.native_strong_count(owner) == 2
 weak := wl.downgrade_client(&client)
 upgraded := wl.try_get_client(&weak)
 assert upgraded.values.len == 1
 assert wl.client_strong_count(&client) == 2
}
fn exercise() {
 owner := wl.new_native(1, .surface, 1, release)
 borrowed := &owner
 retained := wl.clone_native(borrowed)
 assert wl.native_strong_count(borrowed) == 2
 consume(retained)
 assert wl.native_strong_count(borrowed) == 1
 weak := wl.downgrade_native(borrowed)
 consume_list(wl.upgrade_native(&weak))
 assert wl.native_strong_count(borrowed) == 1
 exercise_client(borrowed)
 assert wl.native_strong_count(borrowed) == 1
}
fn dead_weak() wl.WeakClient {
 client := wl.new_client(wl.State{}, wl.Host{})
 return wl.downgrade_client(&client)
}
fn main() {
 exercise()
 assert released == 1
 weak := dead_weak()
 gone := wl.try_get_client(&weak)
 assert gone.values.len == 0
}
'''
path=build/'borrow_clone_positive.v';path.write_text(positive);binary=path.with_suffix('')
compiled=subprocess.run([compiler,*flags,'-o',str(binary),str(path)],cwd=root,text=True,capture_output=True)
(build/'borrow_clone_positive_compile.log').write_text(compiled.stdout+compiled.stderr)
executed=subprocess.run([str(binary)],cwd=root,text=True,capture_output=True) if compiled.returncode==0 else None
runtime='' if executed is None else executed.stdout+executed.stderr
(build/'borrow_clone_positive_run.log').write_text(runtime)
passed=compiled.returncode==0 and executed is not None and executed.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',runtime)
results.append({'case':'borrow_clone_positive','compiled':compiled.returncode==0,'executed':executed is not None and executed.returncode==0,'passed':passed,'assertions':['direct whole-owner borrow','clone and consume count 2 to 1','weak upgrade ownership','shared ClientCore state final release','expired WeakClient','exactly one native final release']})
print('borrow_clone_positive: '+('passed' if passed else 'FAILED\n'+compiled.stdout+compiled.stderr+runtime),flush=True)
compiler_path=Path(shutil.which(compiler) or compiler).resolve();digest=hashlib.sha256(compiler_path.read_bytes()).hexdigest()
assert digest=='9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736'
record={'compiler_commit':'bcc7f9b287e07a8f2dbaaeed4b01c659445840a4','compiler_sha256':digest,'flags':flags[:4],'negative_checks':len(cases),'positive_checks':1,'cases':results}
(build/'results.json').write_text(json.dumps(record,indent=2)+'\n')
if not all(x['passed'] for x in results):raise SystemExit(1)
(root/'docs/wayland_client_ownership_validation.json').write_text(json.dumps(record,indent=2)+'\n')
PY
