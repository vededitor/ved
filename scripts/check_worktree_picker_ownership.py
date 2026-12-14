#!/usr/bin/env python3
"""Compile every rank-41 declaration, exercise behavior, and reject invalid owners."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/worktree_picker';BUILD.mkdir(parents=True,exist_ok=True)
TMP=ROOT/'build/tmp';TMP.mkdir(parents=True,exist_ok=True)
ENV=dict(os.environ,TMPDIR=str(TMP))
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
def run(name,args):
 result=subprocess.run([COMPILER,*FLAGS,*args],cwd=ROOT,env=ENV,capture_output=True,text=True)
 output=result.stdout+result.stderr;(BUILD/(name+'.log')).write_text(output)
 return result,output
result,output=run('whole_module',['-no-skip-unused','-shared','-o',str(BUILD/'module.so'),str(ROOT/'modules/git/worktreepicker')])
assert result.returncode==0,output
print('All worktreepicker declarations compile with -ownership -no-skip-unused',flush=True)
records=[]
for name in ['host_move','entity_move','entry_move','anchor_move','task_move']:
 source=ROOT/'modules/git/worktreepicker/ownership_fixtures'/(name+'.v.txt');target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
 line=next(i for i,s in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in s)
 result,output=run(name,['-check','-no-skip-unused',str(target)])
 expected='use of moved value'
 assert result.returncode!=0 and re.search(r':'+str(line)+r':\d+: error: '+expected,output),(name,output)
 errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
 assert all(re.search(r':'+str(line)+r':\d+: error: '+expected,error) for error in errors),(name,output)
 records.append({'fixture':str(source.relative_to(ROOT)),'line':line,'exit_code':result.returncode,'diagnostic':expected,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
 print(name+': rejected at intended ownership line',flush=True)
outputs=[]
for name,source in [('positive',ROOT/'modules/git/worktreepicker/ownership_fixtures/positive.v.txt'),('behavior',ROOT/'examples/worktree_picker')]:
 if source.suffix=='.txt':target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
 else:target=source
 binary=BUILD/name
 result,output=run(name+'_build',['-o',str(binary),str(target)])
 assert result.returncode==0,output
 executed=subprocess.run([str(binary)],cwd=ROOT,env=ENV,capture_output=True,text=True)
 output=executed.stdout+executed.stderr;(BUILD/(name+'_run.log')).write_text(output)
 assert executed.returncode==0,output
 assert 'passed' in output and not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:',output,re.I),output
 print(output,end='',flush=True)
 outputs.append({'name':name,'exit_code':0,'output':output.strip(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()})
compiler=Path(shutil.which(COMPILER) or COMPILER).resolve()
revision=subprocess.run(['git','-C',str(compiler.parent),'rev-parse','HEAD'],capture_output=True,text=True)
report={'compiler_source_commit':revision.stdout.strip(),'compiler_binary_sha256':hashlib.sha256(compiler.read_bytes()).hexdigest(),'flags':FLAGS,'whole_module':{'no_skip_unused':True,'shared':True,'exit_code':0},'negative_controls':records,'positive_controls':outputs,'compiler_adaptations':{'borrowed_fields':'The imported borrowed-field live-mutation shape was accepted; the production API exposes independent owning PathAnchor/WorktreeRows snapshots instead. Positive control replaces the source array safely.','cleanup':'Completed task leases are released idempotently before phase transitions. Native remote, local-open and delete repository owners are explicitly closed. The pinned compiler omitted cleanup of temporary strong owners in direct-return weak-upgrade helpers; those helpers explicitly drop them. Production teardown and the lifecycle harness use consuming drop_owned before polling independent detached work. Owned HEAD parsing temporaries use pure return helpers to avoid duplicate scope cleanup emitted in the pinned compiler for nested tuple-return branches.'},'limitations':'Native services and GPUI rendering are explicit adapters supplied by the test harness; this validates selected-file logic and ownership contracts, not a live native Zed UI.'}
(validation_output(ROOT, 'worktree_picker_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
