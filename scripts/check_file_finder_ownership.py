#!/usr/bin/env python3
"""Require real compiler ownership failures and execute the valid control."""
from repository_layout import validation_output
import json,os,subprocess,re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/filefinder/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
COMPILER=os.environ.get('V_COMPILER','v')
BASE=[COMPILER,'-ownership','-W','-gc','none','-cc','gcc','-cflags','-pipe','-enable-globals','-nocache','-no-parallel','-no-skip-unused','-path',f'{ROOT}|@vlib|@vmodules']
EXPECTED={'moved_query':['use of moved value'],'moved_host':['use of moved value'],'escaped_query_view':['cannot return a reference to local storage'],'reassign_borrowed_query':['borrowed']}
records=[]
for name,diagnostics in EXPECTED.items():
    source=BUILD/(name+'.v');source.write_bytes((ROOT/'tests/ownership/file_finder_ownership'/(name+'.vv')).read_bytes())
    result=subprocess.run(BASE+['-check',str(source)],cwd=ROOT,text=True,capture_output=True)
    output=result.stdout+result.stderr
    (BUILD/(name+'.log')).write_text(output)
    assert result.returncode!=0,(name,'unexpectedly accepted')
    assert all(d in output for d in diagnostics),(name,output)
    errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    expected_line=7 if name in ('moved_query','moved_host') else 5 if name=='escaped_query_view' else 6
    assert errors and all(f'{source.name}:{expected_line}:' in e for e in errors),(name,output)
    assert all(any(d in e for d in diagnostics) for e in errors),(name,output)
    records.append({'fixture':f'tests/ownership/file_finder_ownership/{name}.vv','rejected':True,'expected_line':expected_line,'diagnostics':diagnostics})
source=BUILD/'positive.v';source.write_bytes((ROOT/'tests/ownership/file_finder_ownership/positive.vv').read_bytes())
result=subprocess.run(BASE+['-o',str(BUILD/'positive'),str(source)],cwd=ROOT,text=True,capture_output=True)
assert result.returncode==0,result.stdout+result.stderr
executed=subprocess.run([str(BUILD/'positive')],cwd=ROOT,text=True,capture_output=True)
assert executed.returncode==0,executed.stdout+executed.stderr
assert not re.search(r'double .*free|AddressSanitizer|runtime error:',executed.stdout+executed.stderr),executed.stdout+executed.stderr
(validation_output(ROOT, 'file_finder_ownership_validation.json')).write_text(json.dumps({'compiler':subprocess.check_output([COMPILER,'version'],text=True).strip(),'flags':BASE[1:],'negative_fixtures':records,'positive_control':{'compiled':True,'executed':True,'output':executed.stdout.strip()}},indent=2)+'\n')
print(f'filefinder: {len(records)} ownership rejections and positive control passed')
