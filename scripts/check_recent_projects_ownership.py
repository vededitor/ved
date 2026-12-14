#!/usr/bin/env python3
"""Compile/run rank-78 behavior and ownership checks with unmodified V."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,subprocess
from v_toolchain import compiler_identity
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/recent_projects/ownership';BUILD.mkdir(parents=True,exist_ok=True)
(ROOT/'build/tmp').mkdir(parents=True,exist_ok=True)
os.environ.setdefault('TMPDIR',str(ROOT/'build/tmp'))
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-gc','none','-cc','gcc','-enable-globals','-nocache','-no-parallel','-no-skip-unused','-path',str(ROOT)+'|@vlib|@vmodules']
def run(args,name):
 p=subprocess.run(args,cwd=ROOT,text=True,capture_output=True)
 (BUILD/(name+'.log')).write_text(p.stdout+p.stderr)
 return p,p.stdout+p.stderr
records=[]
for name,expected in {'delegate_move':r'use of moved value','task_move':r'use of moved value','live_borrow':r'cannot move .*borrowed','host_move':r'use of moved value','callback_move':r'use of moved value'}.items():
 source=ROOT/'modules/project/recentprojects/ownership_fixtures'/f'{name}.v.txt'
 target=BUILD/f'{name}.v';target.write_bytes(source.read_bytes())
 line=next(i for i,s in enumerate(source.read_text().splitlines(),1) if 'expected ownership error' in s)
 p,out=run([COMPILER,*FLAGS,'-check',str(target)],name)
 diagnostics=re.findall(r'^.*?:\d+:\d+: error:.*$',out,re.M)
 assert p.returncode!=0 and diagnostics,(name,out)
 assert all(re.search(rf':{line}:\d+: error: {expected}',d) for d in diagnostics),(name,out)
 records.append({'fixture':str(source.relative_to(ROOT)),'line':line,'expected':expected,'diagnostics':diagnostics,'exit_code':p.returncode,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
 print(f'{name}: rejected intended ownership violation on line {line}',flush=True)
positive=ROOT/'modules/project/recentprojects/ownership_fixtures/positive.v.txt';target=BUILD/'positive.v';target.write_bytes(positive.read_bytes())
binary=BUILD/'positive'
p,out=run([COMPILER,*FLAGS,'-o',str(binary),str(target)],'positive_build');assert p.returncode==0,out
p,out=run([str(binary)],'positive_run');assert p.returncode==0,out
assert not re.search(r'double .*free|AddressSanitizer|runtime error:',out),out
positive_report={'compiled':True,'executed':True,'exit_code':p.returncode,'output':out.strip()}
print(out,end='',flush=True)
source=ROOT/'modules/project/recentprojects/behavior_test.v'
# A direct *_test.v invocation compiles AND runs the test functions. It avoids
# compiling the separate vtest utility with target ownership flags.
p,out=run([COMPILER,*FLAGS,str(source)],'behavior')
assert p.returncode==0,out
count=len(re.findall(r'^fn test_\w+\(',source.read_text(),re.M))
report={**compiler_identity(COMPILER),'flags':FLAGS,'negative_fixtures':records,'positive_control':positive_report,
 'behavior':{'source':str(source.relative_to(ROOT)),'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'compiled':True,'executed':True,'test_functions':count,'exit_code':p.returncode,'output':out.strip()}}
(validation_output(ROOT, 'recent_projects_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
print(f'recentprojects: {count} behavior tests compiled and executed',flush=True)
