#!/usr/bin/env python3
"""Validate rank-29 behavior, native resource lifetime and ownership diagnostics."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/inlay_hints/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
TMP=ROOT/'build/tmp'
TMP.mkdir(parents=True,exist_ok=True)
ENV=dict(os.environ,TMPDIR=str(TMP))
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-enable-globals',
       '-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']

def run(name,args):
    result=subprocess.run([COMPILER,*FLAGS,*args],cwd=ROOT,env=ENV,capture_output=True,text=True)
    (BUILD/(name+'.log')).write_text(result.stdout+result.stderr)
    return result,result.stdout+result.stderr

def materialize(name):
    source=ROOT/'modules/editor/inlayhints/ownership_fixtures'/(name+'.v.txt')
    internal=source.read_text().startswith('module inlayhints\n')
    if internal:
        directory=BUILD/(name+'_module')
        directory.mkdir(exist_ok=True)
        for production in (ROOT/'modules/editor/inlayhints').glob('*.v'):
            shutil.copyfile(production,directory/production.name)
        target=directory/'ownership_probe.v'
        arguments=['-check','-no-skip-unused','-shared',str(directory)]
    else:
        target=BUILD/(name+'.v')
        arguments=['-check',str(target)]
    target.write_bytes(source.read_bytes())
    return source,target,arguments

records=[]
for name in ['editor_move','host_move','hint_move','command_snapshot_move','completion_move','lease_move']:
    source,target,arguments=materialize(name)
    line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
    result,output=run(name,arguments)
    errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    diagnostic=re.compile(r'(?:'+re.escape(str(target))+'|'+re.escape(str(target.relative_to(ROOT)))+r'):'+
                          str(line)+r':\d+: error: use of moved value')
    assert result.returncode!=0 and errors and all(diagnostic.search(error) for error in errors),(name,output)
    records.append({'fixture':str(source.relative_to(ROOT)),'line':line,'exit_code':result.returncode,
                    'expected_diagnostic':'use of moved value','status':'rejected_at_expected_line',
                    'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name+': ownership rejection at intended line '+str(line),flush=True)

# These deliberate probes reconstruct the rejected API design inside a temporary
# module. They are not production methods and are never linked into the example.
gaps=[]
for name in ['command_borrow_gap','command_escape_gap']:
    source,target,arguments=materialize(name)
    result,output=run(name,arguments)
    if result.returncode==0:
        status='accepted_compiler_gap'
    else:
        assert re.search(r'error: (?:cannot (?:move|return)|use of moved value)',output),output
        status='rejected_by_newer_compiler'
    gaps.append({'fixture':str(source.relative_to(ROOT)),'status':status,'exit_code':result.returncode,
                 'mitigation':'No optional borrowed command reference is exposed. The public accessor returns an owned immutable clone.',
                 'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name+': '+status,flush=True)

binary=BUILD/'behavior'
result,output=run('behavior_build',['-o',str(binary),str(ROOT/'examples/inlay_hints')])
assert result.returncode==0,output
executed=subprocess.run([str(binary)],cwd=ROOT,env=ENV,capture_output=True,text=True)
output=executed.stdout+executed.stderr
(BUILD/'behavior.log').write_text(output)
assert executed.returncode==0,output
assert 'inlayhints: all behavioral and resource-lifetime checks passed' in output,output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:',output,re.I),output
print(output,end='',flush=True)

compiler_path=Path(shutil.which(COMPILER) or COMPILER).absolute()
revision=subprocess.run(['git','-C',str(compiler_path.parent),'rev-parse','HEAD'],capture_output=True,text=True)
report={'compiler_source_commit':revision.stdout.strip(),
        'compiler_binary_sha256':hashlib.sha256(compiler_path.read_bytes()).hexdigest(),
        'flags':FLAGS,'verified_ownership_rejections':records,'compiler_reference_probes':gaps,
        'resource_cleanup_adaptation':{
            'observed_problem':'A popped owning task in a loop was not dropped on completion when another branch moved it back into its queue; native release callbacks remained at zero.',
            'mitigation':'Completed tasks call idempotent TaskLease.drop explicitly; completed/discarded refresh work closes its sender and child tasks. Scoped Host clones use deferred Drop. Cache clear still exercises automatic destruction.',
            'verified':'The behavioral program checks exactly two releases and zero cancellations on success, and exactly two cancellations plus a failed shared receiver on cache clear.'},
        'positive_control':{'compiled':True,'executed':True,'exit_code':executed.returncode,'output':output.strip(),
                            'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()},
        'limitations':'Snapshot/LSP/executor/GPUI native adapters are test doubles. This verifies selected-file algorithms and ownership/resource contracts, not live Zed integration.'}
(validation_output(ROOT, 'inlay_hints_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
print(str(len(records))+' intended ownership rejections and behavioral/resource checks passed.')
