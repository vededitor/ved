#!/usr/bin/env python3
"""Compile real ownership rejection fixtures and run a valid clone/borrow control."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import re
import shutil
import subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/inlay_map/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
env=dict(os.environ)
env.setdefault('TMPDIR',str(ROOT/'build/tmp'))
Path(env['TMPDIR']).mkdir(parents=True,exist_ok=True)
v=env.get('V_COMPILER','v')
flags=[v,'-ownership','-W','-gc','none','-cc','gcc','-cflags','-pipe','-no-parallel','-nocache','-path',f'{ROOT}|@vlib|@vmodules']
expected={
 'moved_snapshot':('use of moved value: `snapshot`',7),
 'borrowed_snapshot':('borrowed',6),
 'moved_buffer':('use of moved value: `buffer`',8),
 'moved_cursor':('use of moved value: `cursor`',8),
}
records=[]
for name,(diagnostic,line) in expected.items():
    source=BUILD/(name+'.v');shutil.copyfile(ROOT/'modules/editor/inlaymap/fixtures'/(name+'.vv'),source)
    result=subprocess.run(flags+['-o',str(BUILD/name),str(source)],cwd=ROOT,env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    (BUILD/(name+'.log')).write_text(result.stdout)
    assert result.returncode != 0,(name,'unexpectedly accepted')
    errors=re.findall(r'^.*?:\d+:\d+: error:.*$',result.stdout,re.M)
    assert errors and all(diagnostic in error and re.search(rf'{name}\.v:{line}:\d+: error:',error) for error in errors),(name,result.stdout)
    records.append({'fixture':name,'rejected':True,'expected_diagnostic':diagnostic,'line':line})
positives=[]
for name in ('positive','retained_chunks'):
    source=BUILD/(name+'.v');shutil.copyfile(ROOT/'modules/editor/inlaymap/fixtures'/(name+'.vv'),source)
    result=subprocess.run(flags+['-o',str(BUILD/name),str(source)],cwd=ROOT,env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    (BUILD/(name+'_build.log')).write_text(result.stdout)
    assert result.returncode == 0,result.stdout
    result=subprocess.run([str(BUILD/name)],cwd=ROOT,env=env,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    (BUILD/(name+'.log')).write_text(result.stdout)
    assert result.returncode == 0,result.stdout
    positives.append({'fixture':name,'compiled':True,'executed':True,'output':result.stdout.strip()})
record={'negative_fixtures':records,'positive_controls':positives,'compiler':subprocess.check_output([v,'version'],text=True).strip(),'flags':flags[1:]}
(validation_output(ROOT, 'inlay_map_ownership_validation.json')).write_text(json.dumps(record,indent=2)+'\n')
print(f'{len(records)} expected ownership rejections and {len(positives)} positive controls passed')
