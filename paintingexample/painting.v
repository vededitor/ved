module paintingexample

import math

pub struct Point {
pub:
 x f32
 y f32
}
pub struct Bounds {
pub:
 origin Point
 width f32
 height f32
}
pub enum CommandKind { move line arc curve close external_rust_logo }
pub struct PathCommand {
pub:
 kind CommandKind
 point Point
 control Point
 radius Point
 rotation f32
 large_arc bool
 sweep bool
 scale f32 = 1
}
pub struct Path implements IClone {
pub mut:
 commands []PathCommand
 stroke bool
 line_width f32 = 1
 bevel_join bool
 dash []f32
}
pub struct Background {
pub:
 rgb u32
 alpha f32 = 1
 gradient bool
 angle f32
 end_rgb u32
 start_stop f32
 end_stop f32 = 1
 oklab bool
}
pub struct PaintedPath implements IClone {
pub:
 path Path
 background Background
}
pub struct PaintedQuad {
pub:
 bounds Bounds
 background Background
}
pub struct PaintingViewer implements IClone {
pub mut:
 default_lines []PaintedPath
 background_quads []PaintedQuad
 lines [][]Point
 start Point
 dashed bool
 painting bool
 notifications int
}
pub enum ButtonAction { toggle_dashed scribble grid clear }
pub struct Button implements IClone {
pub:
 text string
 action ButtonAction
pub mut:
 toggle_value bool
pub:
 black_background bool = true
 white_text bool = true
 active_opacity f32 = 0.8
 padding_x int = 3
 padding_y int = 1
}
pub struct RenderSnapshot implements IClone {
pub:
 instruction string
 buttons []Button
 quads []PaintedQuad
 paths []PaintedPath
 white_background bool = true
 full_size bool = true
 padding int = 4
}
pub struct Application {
pub mut:
 fonts_available bool = true
 web_initialized bool
 window_open bool
 focus bool
 activated bool
 quit_on_close bool
}
fn p(x f32, y f32) Point { return Point{x, y} }
fn solid(rgb u32, alpha f32) Background { return Background{rgb: rgb, alpha: alpha} }
fn polygon(points []Point, close bool) Path {
 mut path := Path{}
 for i, point in points {
  path.commands << PathCommand{kind: if i == 0 { CommandKind.move } else { CommandKind.line }, point: point}
 }
 if close { path.commands << PathCommand{kind: .close} }
 return path
}
fn circle(center Point, radius f32) Path {
 return Path{commands: [
  PathCommand{kind: .move, point: p(center.x + radius, center.y)},
  PathCommand{kind: .arc, point: p(center.x - radius, center.y), radius: p(radius, radius)},
  PathCommand{kind: .arc, point: p(center.x + radius, center.y), radius: p(radius, radius)},
  PathCommand{kind: .close},
 ]}
}
pub fn new_viewer() PaintingViewer {
 mut lines := []PaintedPath{}
 mut quads := []PaintedQuad{}
 for x in [f32(70), 170, 270, 370] {
  quads << PaintedQuad{Bounds{p(x, 70), 40, 40}, solid(0, 1)}
 }
 quads << PaintedQuad{Bounds{p(450, 50), 80, 80}, solid(0, 1)}
 for i, color in [u32(0xff0000), 0x0000ff, 0x00ff00, 0] {
  x := f32(50 + i * 100)
  lines << PaintedPath{polygon([p(x, 50), p(x + 80, 50), p(x + 80, 130), p(x, 130)], true), solid(color, 0.5)}
 }
 lines << PaintedPath{circle(p(530, 85), 30), solid(0xff0000, 0.5)}
 lines << PaintedPath{circle(p(570, 85), 30), solid(0xff0000, 0.5)}
 // The logo geometry belongs to lyon_extra; the adapter receives the original translate-then-scale operations.
 lines << PaintedPath{Path{commands: [PathCommand{kind: .external_rust_logo, point: p(10, 200), scale: 0.9}]}, solid(0, 1)}
 lines << PaintedPath{polygon([p(150, 300), p(200, 225), p(200, 275), p(250, 200)], false), solid(0x1d4ed8, 1)}
 lines << PaintedPath{polygon([p(350, 200), p(370, 260), p(430, 260), p(380, 300), p(400, 360), p(350, 320), p(300, 360), p(320, 300), p(270, 260), p(330, 260), p(350, 200)], false), Background{rgb: 0xfacc15, gradient: true, angle: 180, end_rgb: 0xd56d0c, start_stop: 0.7, oklab: true}}
 lines << PaintedPath{Path{commands: [
  PathCommand{kind: .move, point: p(450, 280)},
  PathCommand{kind: .curve, point: p(530, 230), control: p(450, 230)},
  PathCommand{kind: .line, point: p(570, 230)},
  PathCommand{kind: .curve, point: p(650, 280), control: p(650, 230)},
  PathCommand{kind: .line, point: p(450, 280)},
 ]}, Background{rgb: 0x0000ff, gradient: true, angle: 180, end_rgb: 0xff0000, start_stop: 0.4}}
 starts := [p(871, 255), p(747, 163), p(679, 263), p(754, 349), p(854, 310)]
 ends := [p(747, 163), p(679, 263), p(754, 349), p(854, 310), p(871, 255)]
 colors := [u32(0x1374e9), 0xe13527, 0x0751ce, 0x209742, 0xfbc10a]
 for i, start in starts {
  lines << PaintedPath{Path{commands: [PathCommand{kind: .move, point: start}, PathCommand{kind: .arc, point: ends[i], radius: p(96, 96)}, PathCommand{kind: .line, point: p(775, 255)}, PathCommand{kind: .close}]}, solid(colors[i], 1)}
 }
 mut wave := Path{stroke: true, bevel_join: true, commands: [PathCommand{kind: .move, point: p(40, 420)}]}
 for i in 1 .. 50 { wave.commands << PathCommand{kind: .line, point: p(40 + f32(i) * 10, 420 + math.sinf(f32(i) * 10) * 40)} }
 lines << PaintedPath{wave, solid(0x008000, 1)}
 return PaintingViewer{default_lines: lines, background_quads: quads}
}
pub fn (mut viewer PaintingViewer) clear() { viewer.lines.clear(); viewer.notifications++ }
struct Rng {
mut:
 value u32
}
fn random(mut state Rng) f32 {
 state.value ^= state.value << 13
 state.value ^= state.value >> 17
 state.value ^= state.value << 5
 return f32(state.value) / f32(u32(0xffffffff))
}
pub fn (mut viewer PaintingViewer) stress_scribble() {
 viewer.lines.clear()
 mut state := Rng{value: u32(0x9e3779b9)}
 for _ in 0 .. 30 {
  mut x := f32(40) + random(mut state) * 860
  mut y := f32(80) + random(mut state) * 440
  mut angle := random(mut state) * f32(2 * math.pi)
  mut points := []Point{cap: 121}
  points << p(x, y)
  for _ in 0 .. 120 {
   angle += (random(mut state) - 0.5) * 1.2
   x += math.cosf(angle) * 12
   y += math.sinf(angle) * 12
   if x < 40 || x > 900 { angle = f32(math.pi) - angle; x = math.clamp(x, f32(40), f32(900)) }
   if y < 80 || y > 520 { angle = -angle; y = math.clamp(y, f32(80), f32(520)) }
   points << p(x, y)
  }
  viewer.lines << points
 }
 viewer.notifications++
}
pub fn (mut viewer PaintingViewer) stress_grid() {
 viewer.lines.clear()
 for i in 0 .. 55 { y := f32(80 + i * 8); viewer.lines << [p(40, y), p(900, y)] }
 for i in 0 .. 108 { x := f32(40 + i * 8); viewer.lines << [p(x, 80), p(x, 520)] }
 viewer.notifications++
}
pub fn button(text &string, action ButtonAction) Button { return Button{text: text.clone(), action: action} }
pub fn (mut viewer PaintingViewer) click(action ButtonAction) {
 match action {
  .toggle_dashed { viewer.dashed = !viewer.dashed }
  .scribble { viewer.stress_scribble() }
  .grid { viewer.stress_grid() }
  .clear { viewer.clear() }
 }
}
pub fn (viewer &PaintingViewer) render() RenderSnapshot {
 mut paths := viewer.default_lines.clone()
 for points in viewer.lines {
  if points.len < 2 { continue }
  mut path := polygon(points.clone(), false)
  path.stroke = true
  if viewer.dashed { path.dash = [f32(4), 2] }
  paths << PaintedPath{path, solid(0, 1)}
 }
 label := if viewer.dashed { 'Solid' } else { 'Dashed' }
 scribble := 'Scribble'
 grid := 'Grid'
 clear := 'Clear'
 mut toggle := button(&label, .toggle_dashed)
 toggle.toggle_value = !viewer.dashed
 return RenderSnapshot{
  instruction: 'Mouse down any point and drag to draw lines (Hold on shift key to draw straight lines)'.to_owned()
  buttons: [toggle, button(&scribble, .scribble), button(&grid, .grid), button(&clear, .clear)]
  quads: viewer.background_quads.clone()
  paths: paths
 }
}
pub fn (mut viewer PaintingViewer) mouse_down(position Point) {
 viewer.painting = true
 viewer.start = position
 viewer.lines << [position]
}
pub fn (mut viewer PaintingViewer) mouse_move(position Point, shift bool) {
 if !viewer.painting { return }
 mut pos := position
 if shift {
  dx := pos.x - viewer.start.x
  dy := pos.y - viewer.start.y
  pos = if math.abs(dx) > math.abs(dy) { p(pos.x, viewer.start.y) } else { p(viewer.start.x, pos.y) }
 }
 if viewer.lines.len > 0 { viewer.lines[viewer.lines.len - 1] << pos }
 viewer.notifications++
}
pub fn (mut viewer PaintingViewer) mouse_up() { viewer.painting = false }
pub fn run_example(mut app Application) ?PaintingViewer {
 if !app.fonts_available { return none }
 app.window_open = true
 app.focus = true
 app.quit_on_close = true
 app.activated = true
 return new_viewer()
}
pub fn native_main(mut app Application) ?PaintingViewer { return run_example(mut app) }
pub fn start(mut app Application) ?PaintingViewer { app.web_initialized = true; return run_example(mut app) }

pub fn (mut viewer PaintingViewer) click_button(control &Button) {
 if control.action == .toggle_dashed { viewer.dashed = control.toggle_value } else { viewer.click(control.action) }
}
