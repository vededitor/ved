#!/usr/bin/env python3
"""Require actual ownership diagnostics at public gesture API boundaries."""
from pathlib import Path
import hashlib, json, os, re, subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/gpui_gestures/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
V=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-W','-gc','none','-cc','gcc','-cflags','-pipe','-nocache','-no-parallel','-no-skip-unused','-path',str(ROOT)+'|@vlib|@vmodules']
CASES={
'event_move':("""import modules.gpui.gpuigestures
fn consume(value gpuigestures.TouchDragEvent) { _ = value.to_platform_input() }
fn main() {
 event := gpuigestures.TouchDragEvent{phase:.started}
 consume(event)
 assert event.position.x == 0 // expected ownership error
}
""",'use of moved value'),
'recognizer_move':("""import modules.gpui.gpuigestures
fn consume(value gpuigestures.TouchGestureRecognizer) { assert !value.has_momentum() }
fn main() {
 owner := gpuigestures.new_touch_gesture_recognizer(gpuigestures.default_gesture_tuning())
 consume(owner)
 assert !owner.has_momentum() // expected ownership error
}
""",'use of moved value'),
'borrowed_recognizer_move':("""import modules.gpui.gpuigestures
fn consume(value gpuigestures.TouchGestureRecognizer) { assert !value.has_momentum() }
fn main() {
 owner := gpuigestures.new_touch_gesture_recognizer(gpuigestures.default_gesture_tuning())
 borrowed := &owner
 consume(owner) // expected ownership error
 assert !borrowed.has_momentum()
}
""",r'cannot move .*borrowed'),
'borrowed_recognizer_reassignment':("""import modules.gpui.gpuigestures
fn main() {
 mut owner := gpuigestures.new_touch_gesture_recognizer(gpuigestures.default_gesture_tuning())
 borrowed := &owner
 owner = gpuigestures.new_touch_gesture_recognizer(gpuigestures.default_gesture_tuning()) // expected ownership error
 assert !borrowed.has_momentum()
}
""",r'cannot assign .*borrowed'),
'tracker_move':("""import modules.gpui.gpuigestures
fn consume(value gpuigestures.VelocityTracker) { assert value.latest_sample_time() != none }
fn main() {
 mut tracker := gpuigestures.VelocityTracker{}
 tracker.push(0, gpuigestures.point(0, 0))
 consume(tracker)
 assert tracker.latest_sample_time() != none // expected ownership error
}
""",'use of moved value'),
'positive_borrow_mutation_and_transfer':("""import modules.gpui.gpuigestures
fn consume(events []gpuigestures.RecognizedTouchGesture) {
 assert events.len == 1 && events[0].kind == .tap
}
fn inspect(value &gpuigestures.TouchGestureRecognizer) { assert !value.has_momentum() }
fn main() {
 $if ownership ? {} $else { panic('ownership mode required') }
 mut owner := gpuigestures.new_touch_gesture_recognizer(gpuigestures.default_gesture_tuning())
 inspect(&owner)
 start := gpuigestures.TouchEvent{id:1,phase:.started,position:gpuigestures.point(1,2)}
 end := gpuigestures.TouchEvent{id:1,phase:.ended,position:gpuigestures.point(1,2)}
 _ = owner.handle_event_at(&start, 0)
 events := owner.handle_event_at(&end, 1_000_000)
 consume(events)
 inspect(&owner)
 event := gpuigestures.TouchDragEvent{phase:.started}
 _ = event.clone().to_platform_input()
 _ = event.to_platform_input()
}
""",None),
}
results=[]
for name,(source,expected) in CASES.items():
 path=BUILD/(name+'.v')
 path.write_text(source)
 binary=BUILD/name
 compiled=subprocess.run([V,*FLAGS,*(['-check'] if expected else ['-o',str(binary)]),str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=180)
 (BUILD/(name+'.log')).write_text(compiled.stdout)
 if expected:
  line=next(i for i,text in enumerate(source.splitlines(),1) if 'expected ownership error' in text)
  errors=re.findall(r'^.*?:\d+:\d+: error:.*$',compiled.stdout,re.M)
  assert compiled.returncode!=0 and errors,(name,'unexpected acceptance',compiled.stdout)
  assert all(re.search(':'+str(line)+r':\d+: error: '+expected,error) for error in errors),(name,compiled.stdout)
  results.append({'fixture':name,'rejected':True,'expected_line':line,'expected_diagnostic':expected,'sha256':hashlib.sha256(source.encode()).hexdigest()})
 else:
  assert compiled.returncode==0,(name,compiled.stdout)
  run=subprocess.run([str(binary)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=30)
  assert run.returncode==0,(name,run.stdout)
  assert not re.search(r'double[ -]free|AddressSanitizer|runtime error:',run.stdout,re.I),(name,run.stdout)
  results.append({'fixture':name,'compiled':True,'executed':True})
 print(name+': passed')
(BUILD/'results.json').write_text(json.dumps({'flags':FLAGS,'fixtures':results},indent=2)+'\n')
