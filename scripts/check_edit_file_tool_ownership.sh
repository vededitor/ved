#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/edit_file_tool/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
import hashlib,json,os,re,subprocess
from pathlib import Path
import sys
sys.path.insert(0, str(Path.cwd() / 'scripts'))
from v_toolchain import compiler_identity
root=Path.cwd();build=root/'build/edit_file_tool/ownership';compiler=os.environ['V_COMPILER']
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
cases={'native_move':r'use of moved value','input_move':r'use of moved value','tool_move':r'use of moved value','task_move':r'use of moved value','live_borrow':r'cannot move .*borrowed','reassign_borrow':r'cannot assign .*borrowed'}
expected_columns={'native_move':[10],'input_move':[10],'tool_move':[34,35],'task_move':[33,34],'live_borrow':[30],'reassign_borrow':[83]}
results=[]
for name,diagnostic in cases.items():
 source=root/'modules/agent/editfiletool/ownership_fixtures'/f'{name}.v.txt';target=build/f'{name}.v';target.write_bytes(source.read_bytes())
 line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
 run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
 output=run.stdout+run.stderr;(build/f'{name}.log').write_text(output)
 assert run.returncode!=0,(name,'misuse accepted')
 span=re.compile(r'(?:'+re.escape(str(target))+'|'+re.escape(str(target.relative_to(root)))+r'):'+str(line)+r':(\d+): error: '+diagnostic)
 matched=span.search(output);assert matched,(name,'wrong diagnostic or source span',output)
 errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
 assert errors and all(re.search(r':'+str(line)+r':\d+: error: '+diagnostic,e) for e in errors),(name,'unrelated diagnostics',errors)
 columns=sorted({int(re.search(r':'+str(line)+r':(\d+): error:',e)[1]) for e in errors})
 assert columns==expected_columns[name],(name,'unexpected diagnostic columns',columns)
 results.append({'columns':columns,'fixture':str(source.relative_to(root)),'diagnostic_file':str(target.relative_to(root)),'line':line,'column':int(matched[1]),'expected':diagnostic,'exit_code':run.returncode,'verified':True,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'log_sha256':hashlib.sha256(output.encode()).hexdigest()})
 print(f'{name}: rejected at intended {line}:{matched[1]}',flush=True)
source=root/'modules/agent/editfiletool/ownership_fixtures/positive.v.txt';target=build/'positive.v';target.write_bytes(source.read_bytes());binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True);(build/'positive_build.log').write_text(run.stdout+run.stderr);assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True);output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',output),output
report={**compiler_identity(compiler),'flags':flags,'negative_fixtures':results,'positive_control':{'fixture':str(source.relative_to(root)),'binary':str(binary.relative_to(root)),'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest(),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()},'scope':'Actual ownership-mode move/borrow rejection at intended file, line and every reported column, with no unrelated errors. Positive clone/borrow/Arc-Weak/escaped callback-context control.'}
report_path = root / "build/validation" / 'edit_file_tool_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
