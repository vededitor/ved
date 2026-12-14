#!/usr/bin/env python3
"""Compile real ownership success/failure fixtures with the unmodified V compiler."""
from repository_layout import validation_output
from pathlib import Path
import json, os, subprocess
ROOT=Path(__file__).resolve().parents[1]
V=os.environ.get('V_COMPILER','v')
OUT=ROOT/'build/ranks_89_97/wgpu_ownership'
OUT.mkdir(parents=True,exist_ok=True)
expected={
 'resource_move':'use of moved value',
 'borrow_escape':'cannot return a reference to local storage',
 'active_borrow_move':'borrowed',
 'scalar_owner_move':'use of moved value',
}
records=[]
for name in [*expected,'clone_and_borrow']:
 src=ROOT/'modules/platform/graphics/wgpurenderer/ownership_fixtures'/f'{name}.v.txt'
 dst=OUT/f'{name}.v';dst.write_text(src.read_text())
 command=[V,'-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules','-o',str(OUT/name),str(dst)]
 result=subprocess.run(command,cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (OUT/f'{name}.log').write_text(result.stdout)
 if name in expected:
  assert result.returncode!=0 and expected[name] in result.stdout,(name,result.returncode,result.stdout)
  status='rejected as expected'
 else:
  assert result.returncode==0,result.stdout
  subprocess.run([str(OUT/name)],check=True,cwd=ROOT)
  status='compiled and executed'
 records.append({'fixture':str(src.relative_to(ROOT)),'expected':status,'status':'passed'})
 print(name+': '+status)
version=subprocess.check_output([V,'version'],text=True).strip()
(validation_output(ROOT, 'wgpu_renderer_ownership_validation.json')).write_text(json.dumps({'compiler':version,'mode':'unmodified -ownership','fixtures':records},indent=2)+'\n')
