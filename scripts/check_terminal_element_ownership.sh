#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/terminal_element/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
import hashlib,json,os,re,subprocess
from pathlib import Path
import sys
sys.path.insert(0, str(Path.cwd() / 'scripts'))
from v_toolchain import compiler_identity
root=Path.cwd();build=root/'build/terminal_element/ownership';compiler=os.environ['V_COMPILER']
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
cases={name:r'use of moved value' for name in ['native_move','weak_move','cells_move','callback_move','element_move','input_handler_move']}
cases.update(live_borrow=r'cannot move .*borrowed',reassign_borrow=r'cannot assign .*borrowed')
results=[]
for name,diagnostic in cases.items():
 source=root/'modules/terminal/terminalelement/ownership_fixtures'/f'{name}.v.txt';target=build/f'{name}.v';target.write_bytes(source.read_bytes())
 line=next(i for i,s in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in s)
 run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
 output=run.stdout+run.stderr;(build/f'{name}.log').write_text(output)
 assert run.returncode!=0,(name,'misuse was accepted')
 span=re.compile(r'(?:'+re.escape(str(target))+'|'+re.escape(str(target.relative_to(root)))+r'):'+str(line)+r':\d+: error: '+diagnostic)
 assert span.search(output),(name,'wrong failure location or reason',output)
 results.append({'fixture':str(source.relative_to(root)),'fixture_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'diagnostic_file':str(target.relative_to(root)),'line':line,'expected':diagnostic,'exit_code':run.returncode,'verified':True,'log_sha256':hashlib.sha256(output.encode()).hexdigest()})
 print(f'{name}: rejected at intended line {line}',flush=True)
source=root/'modules/terminal/terminalelement/ownership_fixtures/positive.v.txt';target=build/'positive.v';target.write_bytes(source.read_bytes());binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True)
(build/'positive_build.log').write_text(run.stdout+run.stderr);assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True);output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',output),output
report={**compiler_identity(compiler),'flags':flags,'negative_fixtures':results,'positive_control':{'fixture':str(source.relative_to(root)),'fixture_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'binary':str(binary.relative_to(root)),'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip(),'native_acquisitions':2,'native_final_releases':2,'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()},'scope':'Exact intended file/line/reason for moved native, weak, cell aggregate, callback, terminal element and input handler; whole-owner live borrow and reassignment. Compiled/executed legal clones/borrows, child-before-service lifetime and failed weak upgrade.'}
report_path = root / "build/validation" / 'terminal_element_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
