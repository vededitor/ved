#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/branch_picker/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import sys
sys.path.insert(0, str(Path.cwd() / 'scripts'))
from v_toolchain import compiler_identity
import hashlib,json,os,re,subprocess
root=Path.cwd()
build=root/'build/branch_picker/ownership'
compiler=os.environ['V_COMPILER']
flags=['-ownership','-gc','none','-cc','gcc','-nocache','-no-parallel','-no-skip-unused','-path',str(root)+'|@vlib|@vmodules']
cases={'delegate_move':r'use of moved value','task_move':r'use of moved value',
       'live_borrow':r'cannot move .*borrowed','snapshot_move':r'use of moved value'}
records=[]
for name,expected in cases.items():
    source=root/'modules/git/branchpicker/ownership_fixtures'/f'{name}.v.txt'
    target=build/f'{name}.v';target.write_bytes(source.read_bytes())
    line=next(index for index,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
    run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
    output=run.stdout+run.stderr
    (build/f'{name}.log').write_text(output)
    assert run.returncode!=0,(name,'invalid ownership accepted')
    diagnostics=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    pattern=rf':{line}:\d+: error: {expected}'
    assert diagnostics and all(re.search(pattern,item) for item in diagnostics),(name,'unexpected diagnostic',output)
    records.append({'fixture':str(source.relative_to(root)),'line':line,'expected':expected,'diagnostics':diagnostics,'exit_code':run.returncode,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(f'{name}: rejected at intended ownership violation on line {line}',flush=True)
source=root/'modules/git/branchpicker/ownership_fixtures/positive.v.txt'
target=build/'positive.v';target.write_bytes(source.read_bytes())
binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True)
(build/'positive_build.log').write_text(run.stdout+run.stderr)
assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True)
output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',output),output
report={**compiler_identity(compiler),'flags':flags,'negative_fixtures':records,'positive_control':{'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip()}}
report_path = root / "build/validation" / 'branch_picker_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
