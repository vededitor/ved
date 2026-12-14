#!/usr/bin/env python3
"""Compile real action-log owners/borrowed views and reject lifetime violations."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/action_log/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
compiler=os.environ.get('V_COMPILER','v')
flags=['-ownership','-gc','none','-cc','gcc','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
expected={'host_move':'use of moved value','entity_move':'use of moved value','log_move':'use of moved value',
 'project_lease_move':'use of moved value','snapshot_live_borrow':'cannot move .*borrowed',
 'snapshot_reassign_borrow':'cannot assign to .*borrowed','snapshot_move':'use of moved value'}
results=[]
for name,diagnostic in expected.items():
 source=ROOT/'modules/text/actionlog/ownership_fixtures'/(name+'.v.txt')
 target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
 line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
 run=subprocess.run([compiler,*flags,'-check',str(target)],cwd=ROOT,capture_output=True,text=True)
 output=run.stdout+run.stderr
 (BUILD/(name+'.log')).write_text(output)
 errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
 assert run.returncode != 0 and errors and all(re.search(':'+str(line)+r':\d+: error: '+diagnostic,error) for error in errors),(name,output)
 results.append({'fixture':str(source.relative_to(ROOT)),'expected_line':line,'expected_diagnostic':diagnostic,'rejected':True,'exit_code':run.returncode,
  'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'log_sha256':hashlib.sha256(output.encode()).hexdigest()})
 print(name+': correctly rejected')
source=ROOT/'modules/text/actionlog/ownership_fixtures/positive.v.txt';target=BUILD/'positive.v';target.write_bytes(source.read_bytes())
run=subprocess.run([compiler,*flags,'-o',str(BUILD/'positive'),str(target)],cwd=ROOT,capture_output=True,text=True)
(BUILD/'positive_build.log').write_text(run.stdout+run.stderr)
assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(BUILD/'positive')],cwd=ROOT,capture_output=True,text=True)
output=run.stdout+run.stderr
(BUILD/'positive.log').write_text(output)
assert run.returncode==0 and 'positive ownership control passed' in output,output
(validation_output(ROOT, 'action_log_ownership_validation.json')).write_text(json.dumps({'flags':flags,'negative_fixtures':results,'positive_control':{'compiled':True,'executed':True,'exit_code':run.returncode,'output':output.strip()}},indent=2)+'\n')
print(output,end='')
