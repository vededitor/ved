#!/usr/bin/env python3
"""Require actual journal owners and a live guard to reject invalid programs."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/journal/ownership';BUILD.mkdir(parents=True,exist_ok=True)
compiler=os.environ.get('V_COMPILER','v')
flags=['-ownership','-gc','none','-cc','gcc','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
records=[]
for name,diagnostic in {'journal_move':'use of moved value','collector_move':'use of moved value','publisher_move':'use of moved value','context_live_borrow':'cannot move .*borrowed','snapshot_move':'use of moved value'}.items():
    source=ROOT/'modules/gpui/gpuijournal/ownership_fixtures'/(name+'.v.txt');target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
    line=next(i for i,s in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in s)
    run=subprocess.run([compiler,*flags,'-check',str(target)],cwd=ROOT,capture_output=True,text=True,timeout=120)
    output=run.stdout+run.stderr;(BUILD/(name+'.log')).write_text(output)
    assert run.returncode!=0,(name,'invalid owner was accepted')
    errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    assert errors and all(re.search(':'+str(line)+r':\d+: error: '+diagnostic,e) for e in errors),(name,output)
    records.append({'fixture':str(source.relative_to(ROOT)),'expected_line':line,'diagnostic':diagnostic,'rejected':True,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name+': correctly rejected')
source=ROOT/'modules/gpui/gpuijournal/ownership_fixtures/positive.v.txt';target=BUILD/'positive.v';target.write_bytes(source.read_bytes());binary=BUILD/'positive'
run=subprocess.run([compiler,*flags,'-o',str(binary),str(target)],cwd=ROOT,capture_output=True,text=True,timeout=120)
(BUILD/'positive_build.log').write_text(run.stdout+run.stderr)
assert run.returncode==0,run.stdout+run.stderr
run=subprocess.run([str(binary)],cwd=ROOT,capture_output=True,text=True,timeout=30)
(BUILD/'positive.log').write_text(run.stdout+run.stderr)
assert run.returncode==0,run.stdout+run.stderr
assert 'journal ownership control passed' in run.stdout
(validation_output(ROOT, 'journal_ownership_validation.json')).write_text(json.dumps({'flags':flags,'negative_fixtures':records,'positive_control':{'compiled':True,'executed':True,'output':run.stdout.strip()}},indent=2)+'\n')
print(run.stdout,end='')
