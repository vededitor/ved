#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/utilpaths/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import json,os,re,subprocess
root=Path.cwd();build=root/'build/utilpaths/ownership'
compiler=os.environ.get('V_COMPILER','v')
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
header='''module main
import modules.foundation.utilpaths
fn use_path(p utilpaths.Path) { assert p.raw.len > 0 }
fn use_shared(p utilpaths.SharedPath) { assert p.storage.get().path.raw.len > 0 }
fn use_matcher(p utilpaths.PathMatcher) { assert p.sources.len == 0 }
fn use_hasher(p utilpaths.Hasher) { assert p.owner.id == 0 }
fn identity(p utilpaths.Path) !utilpaths.Path { return utilpaths.clone_path(&p) }
'''
cases={
'moved_unique_hasher':("h := utilpaths.Hasher{owner: utilpaths.NativeLease{id: 0}}\n use_hasher(h)\n println(h.owner.id) // rejected here",'use of moved value'),
'hasher_borrow_prevents_move':("h := utilpaths.Hasher{owner: utilpaths.NativeLease{id: 0}}\n borrowed := &h\n use_hasher(h) // rejected here\n println(borrowed.owner.id)",'borrowed'),
'moved_path':("p := utilpaths.path('/a'.clone(), .unix)\n use_path(p)\n println(p.raw) // rejected here",'use of moved value'),
'path_borrow_prevents_move':("p := utilpaths.path('/a'.clone(), .unix)\n borrowed := &p\n use_path(p) // rejected here\n println(borrowed.raw)",'borrowed'),
'moved_remote_path':("p := utilpaths.remote_path_new('C:/a'.clone(), .windows)\n output := utilpaths.remote_path_to_proto(p)\n println(p.text) // rejected here\n println(output)",'use of moved value'),
'moved_shared_path':("p := utilpaths.shared_path(utilpaths.path('/a'.clone(), .unix))\n use_shared(p)\n println(p.storage.strong_count()) // rejected here",'use of moved value'),
'shared_borrow_prevents_move':("p := utilpaths.shared_path(utilpaths.path('/a'.clone(), .unix))\n borrowed := &p\n use_shared(p) // rejected here\n println(borrowed.storage.strong_count())",'borrowed'),
'moved_position':("p := utilpaths.position_from_path(utilpaths.path('/a'.clone(), .unix))\n mapped := utilpaths.position_map_path(p, identity) or { panic(err) }\n println(p.path.raw) // rejected here\n println(mapped.path.raw)",'use of moved value'),
'moved_matcher':("p := utilpaths.matcher_default(.unix)\n use_matcher(p)\n println(p.sources.len) // rejected here",'use of moved value'),
}
results=[]
for name,(body,expected) in cases.items():
 source=header+'fn main() {\n '+body+'\n}\n';p=build/(name+'.v');p.write_text(source)
 line=next(i for i,s in enumerate(source.splitlines(),1) if '// rejected here' in s)
 proc=subprocess.run([compiler,*flags,'-check',str(p)],cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (build/(name+'.log')).write_text(proc.stdout)
 errors=re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$',proc.stdout,re.M)
 wanted=[d for d in errors if Path(d[0]).name==p.name and int(d[1])==line and expected in d[2]]
 passed=proc.returncode!=0 and bool(wanted) and all(d in wanted for d in errors)
 results.append(dict(case=name,passed=passed,expected_file=str(p.relative_to(root)),expected_line=line,expected_diagnostic=expected,exit_code=proc.returncode))
 print(name+': '+('passed' if passed else 'FAILED\n'+proc.stdout),flush=True)
positive='''module main
import modules.foundation.utilpaths
import sync.arc
__global released = 0
fn release(id u64) { assert id == 7; released++ }
fn consume_clone(owner arc.Arc[utilpaths.NativeLease]) { assert owner.get().id == 7; assert owner.strong_count() == 2 }
fn native_scope() arc.Weak[utilpaths.NativeLease] {
 owner := utilpaths.native_lease(7, release)
 borrowed := &owner
 assert borrowed.strong_count() == 1
 consume_clone(owner.clone())
 assert owner.strong_count() == 1
 return owner.downgrade()
}
fn path_scope() arc.Weak[utilpaths.PathStorage] {
 original := utilpaths.shared_path(utilpaths.path('/owned'.clone(), .unix))
 copy := utilpaths.clone_shared_path(&original)
 assert original.storage.strong_count() == 2
 assert arc.ptr_eq(&original.storage, &copy.storage)
 return copy.storage.downgrade()
}
fn main() {
 weak := native_scope()
 assert released == 1
 assert weak.upgrade() == none
 path_weak := path_scope()
 assert path_weak.upgrade() == none
 path := utilpaths.path('/a'.clone(), .unix)
 clone := utilpaths.clone_path(&path)
 assert clone.raw == path.raw
 remote := utilpaths.remote_path_new('C:/x'.clone(), .windows)
 assert utilpaths.remote_path_to_proto(remote) == 'C:/x'
 println('utilpaths ownership positive: live borrow, clone, move, strong/weak lifetime and exact native final release passed')
}
'''
p=build/'positive.v';p.write_text(positive);binary=build/'positive'
proc=subprocess.run([compiler,*flags,'-o',str(binary),str(p)],cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT);(build/'positive_compile.log').write_text(proc.stdout)
run=None
if proc.returncode==0:
 run=subprocess.run([str(binary)],cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT);(build/'positive_run.log').write_text(run.stdout)
passed=proc.returncode==0 and run is not None and run.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',run.stdout)
results.append(dict(case='borrow_clone_move_weak_lifetime_and_exact_native_release_positive',passed=passed,compile_exit_code=proc.returncode,run_exit_code=run.returncode if run else None))
print('positive: '+('passed' if passed else 'FAILED\n'+(run.stdout if run else proc.stdout)),flush=True)
report_path = root / "build/validation" / 'util_paths_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(dict(module='utilpaths',flags=flags[:4],cases=results,all_passed=all(r['passed'] for r in results)),indent=2)+'\n')
raise SystemExit(0 if all(r['passed'] for r in results) else 1)
PY
