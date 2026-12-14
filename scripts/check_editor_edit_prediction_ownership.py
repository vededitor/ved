#!/usr/bin/env python3
"""Require exact source-line ownership failures plus executing owning controls."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/editor_edit_prediction/ownership';BUILD.mkdir(parents=True,exist_ok=True)
V=os.environ.get('V_COMPILER','v')
os.environ['TMPDIR']=os.environ.get('EDITOR_EDIT_PREDICTION_TMPDIR',str(ROOT/'build/editor_edit_prediction/tmp'))
Path(os.environ['TMPDIR']).mkdir(parents=True,exist_ok=True)
FLAGS=['-nocache','-ownership','-W','-gc','none','-cc','gcc','-cflags','-pipe','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
CASES={
 'moved_editor':(6,r'use of moved value: `editor`'),
 'borrowed_snapshot':(6,r'cannot move .*snapshot.*borrowed'),
 'moved_prediction_text':(6,r'use of moved value: `text`'),
 'consumed_open_task':(6,r'use of moved value: `task`'),
 'borrowed_editor':(6,r'cannot move .*editor.*borrowed'),
 'moved_render_node':(6,r'use of moved value: `original`'),
 'borrowed_render_node':(6,r'cannot move .*original.*borrowed'),
 'positive_core_owners':None,
 'positive_render_tree':None,
}
results=[]
for name,expected in CASES.items():
 source=(ROOT/'modules/editor/editoreditprediction/fixtures'/f'{name}.vv').read_text()
 path=BUILD/(name+'.v');path.write_text(source);binary=BUILD/name
 run=subprocess.run([V,*FLAGS,*(['-check'] if expected else ['-o',str(binary)]),str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
 (BUILD/(name+'.log')).write_text(run.stdout)
 if expected:
  line,diagnostic=expected
  errors=re.findall(r'^.*?:\d+:\d+: error:.*$',run.stdout,re.M)
  assert run.returncode!=0 and errors,(name,'unexpected acceptance',run.stdout)
  assert all(re.search(':'+str(line)+r':\d+: error: '+diagnostic,error) for error in errors),(name,run.stdout)
  results.append({'fixture':name,'rejected':True,'expected_line':line,'expected_diagnostic':diagnostic,'source_sha256':hashlib.sha256(source.encode()).hexdigest()})
 else:
  assert run.returncode==0,(name,run.stdout)
  executed=subprocess.run([str(binary)],cwd=ROOT,text=True,capture_output=True,timeout=30)
  assert executed.returncode==0 and not executed.stdout and not executed.stderr,(name,executed.stdout,executed.stderr)
  results.append({'fixture':name,'compiled':True,'executed':True,'source_sha256':hashlib.sha256(source.encode()).hexdigest()})
 print(name+': passed')
(validation_output(ROOT, 'editor_edit_prediction_ownership_validation.json')).write_text(json.dumps({'compiler':V,'flags':FLAGS,'fixtures':results},indent=2)+'\n')
