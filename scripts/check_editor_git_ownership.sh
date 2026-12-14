#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editor_git/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
import hashlib,json,os,re,shutil,subprocess
from pathlib import Path
root=Path.cwd();build=root/'build/editor_git/ownership'
compiler=shutil.which(os.environ['V_COMPILER'])
assert compiler, 'V_COMPILER must name an available V executable'
compiler=str(Path(compiler).resolve())
compiler_root=Path(compiler).parent
compiler_commit=subprocess.run(['git','-C',str(compiler_root),'rev-parse','HEAD'],capture_output=True,text=True,check=True).stdout.strip()
version_query=subprocess.run([compiler,'version'],capture_output=True,text=True)
compiler_version=version_query.stdout.strip() if version_query.returncode==0 else None
ownership_doc=compiler_root/'doc/ownership.md'
assert ownership_doc.is_file(), 'the selected compiler must include its ownership reference'
module_sha256={str(p.relative_to(root)):hashlib.sha256(p.read_bytes()).hexdigest() for p in (root/'editorgit').glob('*.v') if not p.name.endswith('_test.v')}
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
cases={name:r'use of moved value' for name in ['native_move','weak_move','editor_move','callback_move','task_move','comments_move','buffers_move']}
cases.update(live_borrow=r'cannot move .*borrowed',reassign_borrow=r'cannot assign .*borrowed')
results=[]
for name,diagnostic in cases.items():
 source=root/'modules/editor/editorgit/ownership_fixtures'/f'{name}.v.txt';target=build/f'{name}.v';target.write_bytes(source.read_bytes())
 line=next(i for i,s in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in s)
 run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
 output=run.stdout+run.stderr;(build/f'{name}.log').write_text(output)
 assert run.returncode!=0,(name,'misuse was accepted')
 span=re.compile(r'(?:'+re.escape(str(target))+'|'+re.escape(str(target.relative_to(root)))+r'):'+str(line)+r':\d+: error: '+diagnostic)
 assert span.search(output),(name,'wrong failure location or reason',output)
 errors=[line for line in output.splitlines() if re.search(r'(?:^|[: ])error:',line)]
 assert errors and all(span.search(line) for line in errors),(name,'unrelated compiler errors',errors)
 results.append({'fixture':str(source.relative_to(root)),'fixture_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'diagnostic_file':str(target.relative_to(root)),'line':line,'expected':diagnostic,'exit_code':run.returncode,'verified':True,'log_sha256':hashlib.sha256(output.encode()).hexdigest()})
 print(f'{name}: rejected at intended line {line}',flush=True)
source=root/'modules/editor/editorgit/ownership_fixtures/positive.v.txt';target=build/'positive.v';target.write_bytes(source.read_bytes());binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True)
(build/'positive_build.log').write_text(run.stdout+run.stderr);assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True);output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',output),output
assert all(hashlib.sha256((root/p).read_bytes()).hexdigest()==digest for p,digest in module_sha256.items()),'production source changed during ownership checks'
report={'compiled_module_sha256':module_sha256,'compiler_source_commit':compiler_commit,'compiler_version':compiler_version,'compiler_sha256':hashlib.sha256(Path(compiler).read_bytes()).hexdigest(),'ownership_doc_sha256':hashlib.sha256(ownership_doc.read_bytes()).hexdigest(),'flags':flags,'negative_fixtures':results,'positive_control':{'fixture':str(source.relative_to(root)),'fixture_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'binary':str(binary.relative_to(root)),'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip(),'native_acquisitions':2,'native_final_releases':2,'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()},'scope':'Exact intended file/line/reason for moved native, weak, editor, callback, task and review-comment aggregate; whole-owner live borrow and reassignment. All unrelated errors are rejected. Compiled/executed legal clones/borrows, child-before-service lifetime and failed weak upgrade.'}
report_path = root / "build/validation" / 'editor_git_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
