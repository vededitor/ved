#!/usr/bin/env python3
"""Compile and execute behavior, positive ownership and rejected ownership cases."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
from v_toolchain import compiler_identity

ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/editor_items/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
(ROOT/'build/tmp').mkdir(parents=True,exist_ok=True)
os.environ.setdefault('TMPDIR',str(ROOT/'build/tmp'))
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-gc','none','-cc','gcc','-nocache','-no-parallel','-no-skip-unused','-path',str(ROOT)+'|@vlib|@vmodules']

def run(args,name):
    result=subprocess.run(args,cwd=ROOT,capture_output=True,text=True)
    (BUILD/(name+'.log')).write_text(result.stdout+result.stderr)
    return result

def check():
    negative=[]
    for name,pattern in {'snapshot_move':'use of moved value','future_move':'use of moved value','live_borrow':'cannot move .*borrowed','query_move':'use of moved value'}.items():
        source=ROOT/'modules/editor/editoritems/ownership_fixtures'/f'{name}.v.txt'
        target=BUILD/f'{name}.v';target.write_bytes(source.read_bytes())
        line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
        result=run([COMPILER,*FLAGS,'-check',str(target)],name)
        output=result.stdout+result.stderr
        errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
        expected=rf':{line}:\d+: error: {pattern}'
        assert result.returncode!=0 and errors and all(re.search(expected,error) for error in errors),(name,output)
        negative.append({'fixture':str(source.relative_to(ROOT)),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'line':line,'expected':pattern,'diagnostics':errors,'exit_code':result.returncode})
        print(f'{name}: rejected intended ownership violation on line {line}',flush=True)
    source=ROOT/'modules/editor/editoritems/ownership_fixtures/positive.v.txt'
    target=BUILD/'positive.v';target.write_bytes(source.read_bytes())
    result=run([COMPILER,*FLAGS,'-o',str(BUILD/'positive'),str(target)],'positive_compile')
    assert result.returncode==0,result.stdout+result.stderr
    positive=run([str(BUILD/'positive')],'positive_run')
    assert positive.returncode==0,positive.stdout+positive.stderr
    behavior=BUILD/'behavior'
    result=run([COMPILER,*FLAGS,'-enable-globals','-o',str(behavior),str(ROOT/'modules/editor/editoritems/behavior_test.v')],'behavior_compile')
    assert result.returncode==0,result.stdout+result.stderr
    behavior_result=run([str(behavior)],'behavior_run')
    assert behavior_result.returncode==0,behavior_result.stdout+behavior_result.stderr
    tests=re.findall(r'^fn (test_\w+)\(', (ROOT/'modules/editor/editoritems/behavior_test.v').read_text(),re.M)
    report={**compiler_identity(COMPILER),
        'flags':FLAGS,'negative_fixtures':negative,'positive_control':{'compiled':True,'executed':True,'exit_code':positive.returncode,'output':positive.stdout.strip()},
        'behavior':{'test_file':'editoritems/behavior_test.v','cases':tests,'compiled':True,'executed':True,'exit_code':behavior_result.returncode}}
    (validation_output(ROOT, 'editor_items_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
    print(positive.stdout,end='')
    print(f'editoritems: {len(tests)} behavior cases passed')

if __name__=='__main__':check()
