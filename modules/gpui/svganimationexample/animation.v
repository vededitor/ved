// SPDX-License-Identifier: Apache-2.0
module svganimationexample

import ui
import math
import strconv

// Compare SVGs animated in the retained, already-painted scene with SVGs
// animated by re-rendering. The header counts renders; retained animation
// should keep the count fixed while presentation continues.
pub const arrow_circle_svg = 'examples/image/arrow_circle.svg'
pub const ring_svg = '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><circle cx="8" cy="8" r="5" fill="none" stroke="black" stroke-width="1.5"/></svg>'
pub const spinner_count=100
pub const pulse_count=100
pub const spin_period_ms=2000
pub const pulse_period_ms=1750

pub enum Mode { retained_scene rerender }
pub enum AnimationKind { rotation pulse }
pub struct Transform {
pub:
 rotation_turns f64
 scale f64 = 1
 alpha f64 = 1
}
pub struct TimedTransformation {
pub:
 kind AnimationKind
 period_ms int
 max_fps ?f64
}
pub struct SvgAnimationExample {
pub mut:
 mode Mode
 max_fps ?f64
 render_count u64
}

pub fn from_args(args &[]string) SvgAnimationExample {
 mut state := SvgAnimationExample{}
 for i in 0 .. args.len {
  if args[i] == '--rerender' { state.mode=.rerender }
  if args[i] == '--max-fps' && i+1 < args.len && state.max_fps == none {
   fps := strconv.atof64(args[i+1]) or { continue }
   if fps > 0 && !math.is_inf(fps,0) && !math.is_nan(fps) { state.max_fps=fps }
  }
 }
 return state
}
pub fn (mut state SvgAnimationExample) toggle_mode() {
 state.mode=if state.mode==.retained_scene {Mode.rerender} else {Mode.retained_scene}
}
pub fn (state &SvgAnimationExample) timed(kind AnimationKind) TimedTransformation {
 return TimedTransformation{kind:kind,period_ms:if kind==.rotation {spin_period_ms} else {pulse_period_ms},max_fps:state.max_fps}
}
pub fn transformation(kind AnimationKind,elapsed_ms f64) Transform {
 period := if kind==.rotation {f64(spin_period_ms)} else {f64(pulse_period_ms)}
 delta := math.fmod(math.max(0,elapsed_ms),period)/period
 if kind==.rotation { return Transform{rotation_turns:delta} }
 ease := 1-math.pow(1-delta,5)
 return Transform{scale:1+0.5*ease,alpha:0.6*(1-delta)}
}

// The missing V UI SVG renderer must apply timed transforms on the retained
// scene without rebuilding it; the other mode applies the instantaneous
// transform to a fresh element. No Rust UI or fabricated retained behavior.
pub interface SvgHost {
mut:
 timed_svg(string,string,ui.Rect,u32,TimedTransformation) !ui.Element
 transformed_svg(string,string,ui.Rect,u32,Transform) !ui.Element
}
fn (state &SvgAnimationExample) svg(mut host SvgHost,kind AnimationKind,index int,frame ui.Rect,elapsed_ms f64) !ui.Element {
 asset := if kind==.rotation {arrow_circle_svg} else {ring_svg}
 color := if kind==.rotation {u32(0x3b82f6)} else {u32(0x16a34a)}
 id := '${kind}-${index}'
 if state.mode==.retained_scene { return host.timed_svg(id,asset,frame,color,state.timed(kind)) }
 return host.transformed_svg(id,asset,frame,color,transformation(kind,elapsed_ms))
}
pub fn (mut state SvgAnimationExample) render(mut host SvgHost,frame ui.Rect,elapsed_ms f64) !ui.Element {
 state.render_count++
 mode := if state.mode==.retained_scene {'retained scene (with_timed_transformation)'} else {'re-render (with_animation)'}
 mut children := []ui.Element{}
 children << ui.Element{kind:.button,id:'toggle-mode',action_id:'toggle-mode',text:'Mode: ${mode}',frame:ui.rect(16,16,320,32),enabled:true}
 children << ui.label('','Renders: ${state.render_count}',ui.rect(352,16,200,32),ui.TextStyle{})
 cols := int(math.max(1,math.floor((frame.width-32)/32)))
 pulse_top := 60+f64((spinner_count+cols-1)/cols)*32+12
 for i in 0 .. spinner_count {
  children << state.svg(mut host,.rotation,i,ui.rect(16+f64(i%cols)*32,60+f64(i/cols)*32,24,24),elapsed_ms)!
 }
 for i in 0 .. pulse_count {
  x := 16+f64(i%cols)*32
  y := pulse_top+f64(i/cols)*32
  dot := ui.view('',ui.rect(x+9,y+9,6,6),ui.BoxStyle{bg:0x16a34a,radius:3},[]ui.Element{})
  children << dot
  children << state.svg(mut host,.pulse,i,ui.rect(x+4,y+4,16,16),elapsed_ms)!
 }
 return ui.view('svg-animation',frame,ui.BoxStyle{bg:0xffffff},children)
}

// The application adapter runs V UI's event loop and owns the animation
// state after opening the centered 720x480 window.
pub interface ExampleHost {
mut:
 load_fonts() bool
 activate(bool)
 open_centered(f64,f64,SvgAnimationExample) !
}
pub fn run_example(args &[]string,mut host ExampleHost) ! {
 if !host.load_fonts(){return}
 host.activate(false)
 host.open_centered(720,480,from_args(args))!
}
