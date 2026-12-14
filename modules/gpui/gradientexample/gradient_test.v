// vtest vflags: -ownership
module gradientexample

fn test_gradient_rows_and_color_space_toggle() {
 mut viewer := new()
 first := viewer.render()
 assert first.children.len == 8
 assert first.children[2].children[0].gradient?.angle == 45
 assert first.children[3].children[3].gradient?.angle == 360
 assert first.children[6].children[0].children[0].gradient?.from.position == 0.5
 viewer.toggle_color_space()
 second := viewer.render()
 assert second.children[2].children[0].gradient?.color_space == .oklab
 assert first.children[2].children[0].gradient?.color_space == .srgb
}
fn test_canvas_geometry_and_window_startup() {
 viewer := new()
 p := viewer.paint_gradient_path(Bounds{x:100,y:20,width:500,height:100})
 assert p.points[0] == Point{x:50,y:100}
 assert p.points[1] == Point{x:130,y:50}
 assert p.points[4] == p.points[0]
 mut host := FixtureHost{}
 start(mut host)!
 assert host.events == ['web','fonts','open','activate']
}
struct FixtureHost { mut: events []string }
fn (mut h FixtureHost) load_fonts() bool { h.events << 'fonts'; return true }
fn (mut h FixtureHost) open_window(focus bool, view Node) ! { assert focus && view.children.len == 8; h.events << 'open' }
fn (mut h FixtureHost) activate(ignore bool) { assert ignore; h.events << 'activate' }
fn (mut h FixtureHost) web_init() { h.events << 'web' }
