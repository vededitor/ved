#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/agentserverstore/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
root=Path.cwd()
build=root/'build/agentserverstore/ownership'
compiler=os.environ['V_COMPILER']
compiler_path=Path(shutil.which(compiler) or compiler).resolve()
flags=['-ownership','-gc','none','-cc','gcc','-enable-globals','-nocache','-no-parallel','-path',str(root)+'|@vlib|@vmodules']
cases={'command_move':r'use of moved value','native_move':r'use of moved value','borrow_move':r'cannot move .*borrowed','any_escape':r'cannot return .*reference.*local|cannot return .*local storage','field_access':r'field .* is not public|field .* is private'}
records=[]
for name,expected in cases.items():
    source=root/'tests/ownership/agent_server_store_ownership'/f'{name}.vv'
    target=build/f'{name}.v';target.write_bytes(source.read_bytes())
    markers=[index for index,text in enumerate(source.read_text().splitlines(),1) if 'expected ownership error' in text]
    assert len(markers)==1,(name,'expected exactly one ownership violation marker')
    line=markers[0]
    run=subprocess.run([compiler,*flags,'-check',str(target)],capture_output=True,text=True)
    output=run.stdout+run.stderr;(build/f'{name}.log').write_text(output)
    assert run.returncode!=0,(name,'invalid ownership accepted')
    diagnostics=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    assert diagnostics and all(re.search(rf':{line}:\d+: error:',message) and re.search(expected,message) for message in diagnostics),(name,'unexpected diagnostic',output)
    records.append({'fixture':str(source.relative_to(root)),'category':'api_visibility' if name=='field_access' else 'ownership','line':line,'expected':expected,'diagnostics':diagnostics,'exit_code':run.returncode,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'log_sha256':hashlib.sha256(output.encode()).hexdigest()})
    print(f'{name}: rejected at intended violation on line {line}',flush=True)
source=root/'tests/ownership/agent_server_store_ownership/positive.vv'
target=build/'positive.v';target.write_bytes(source.read_bytes())
binary=build/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],capture_output=True,text=True)
(build/'positive_build.log').write_text(run.stdout+run.stderr)
assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],capture_output=True,text=True)
output=run.stdout+run.stderr;(build/'positive.log').write_text(output)
assert run.returncode==0 and not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:',output,re.I),output
version=subprocess.check_output([compiler,'-version'],text=True).strip()
revision=subprocess.check_output(['git','-C',str(compiler_path.parent),'rev-parse','HEAD'],text=True).strip()
report={'compiler_version':version,'compiler_source_commit':revision,'compiler_sha256':hashlib.sha256(compiler_path.read_bytes()).hexdigest(),'flags':flags,'negative_fixtures':records,'summary_counts':{category:sum(record['category']==category for record in records) for category in ('ownership','api_visibility')},'positive_control':{'fixture':str(source.relative_to(root)),'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip(),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()}}
report_path = root / "build/validation" / 'agent_server_store_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report,indent=2)+'\n')
print(output,end='')
PY
