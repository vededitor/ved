#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/vim_object/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, str(Path.cwd() / 'scripts'))
from v_toolchain import compiler_identity
import hashlib,json,os,re,shutil,subprocess
root=Path.cwd(); build=root/'build/vim_object/ownership'; compiler=shutil.which(os.environ['V_COMPILER'])
assert compiler, 'V compiler not found: '+os.environ['V_COMPILER']
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
cases={'snapshot_move':r'use of moved value','syntax_move':r'use of moved value','descriptors_move':r'use of moved value','vim_move':r'use of moved value','live_borrow':r'cannot move .*borrowed','reassign_borrow':r'cannot assign .*borrowed'}
results=[]
for name,diagnostic in cases.items():
    source=root/'modules/vim/vimobject/ownership_fixtures'/f'{name}.v.txt';target=build/f'{name}.v';target.write_bytes(source.read_bytes())
    line=next(i for i,s in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in s)
    run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
    output=run.stdout+run.stderr;(build/f'{name}.log').write_text(output)
    assert run.returncode!=0,(name,'ownership misuse compiled')
    location=re.compile(r'(?:'+re.escape(str(target))+'|'+re.escape(str(target.relative_to(root)))+r'):'+str(line)+r':\d+: error: '+diagnostic)
    assert location.search(output),(name,'unexpected failure location or reason',output)
    results.append({'fixture':str(source.relative_to(root)),'line':line,'expected':diagnostic,'exit_code':run.returncode,'verified':True,'diagnostic_sha256':hashlib.sha256(output.encode()).hexdigest()})
    print(f'{name}: rejected at intended line {line}')
source=root/'modules/vim/vimobject/ownership_fixtures/positive.v.txt';target=build/'positive.v';target.write_bytes(source.read_bytes());binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True)
(build/'positive_build.log').write_text(run.stdout+run.stderr);assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True);output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0,output
assert not re.search(r'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:',output),output
report={**compiler_identity(compiler),'flags':flags,'negative_fixtures':results,'positive_control':{'fixture':str(source.relative_to(root)),'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()}}
report_path = root / "build/validation" / 'vim_object_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
