module paintingexample

fn test_default_paths_and_pointer_events() {
 mut viewer := new_viewer()
 assert viewer.default_lines.len == 16
 assert viewer.background_quads.len == 5
 assert viewer.default_lines[4].path.commands[1].kind == .arc
 viewer.mouse_move(p(30, 40), false)
 assert viewer.lines.len == 0
 viewer.mouse_down(p(10, 20))
 viewer.mouse_move(p(90, 30), true)
 viewer.mouse_move(p(15, 90), true)
 viewer.mouse_up()
 viewer.mouse_move(p(400, 400), false)
 assert viewer.lines[0] == [p(10, 20), p(90, 20), p(10, 90)]
 viewer.click(.toggle_dashed)
 scene := viewer.render()
 assert scene.paths.len == 17
 assert scene.paths[16].path.dash == [f32(4), 2]
 assert scene.buttons[0].text == 'Solid'
 viewer.dashed = false
 viewer.click_button(&scene.buttons[0])
 assert !viewer.dashed
 assert viewer.lines.len == 1
}
fn test_deterministic_benchmarks_and_app() {
 mut viewer := new_viewer()
 viewer.stress_grid()
 assert viewer.lines.len == 163
 viewer.stress_scribble()
 assert viewer.lines.len == 30
 mut second := new_viewer()
 second.stress_scribble()
 assert viewer.lines == second.lines
 for points in viewer.lines {
  assert points.len == 121
  for point in points { assert point.x >= 40 && point.x <= 900 && point.y >= 80 && point.y <= 520 }
 }
 viewer.clear()
 assert viewer.lines.len == 0
 mut app := Application{}
 _ := start(mut app) or { panic('fonts unexpectedly missing') }
 assert app.web_initialized && app.window_open && app.focus && app.activated && app.quit_on_close
 mut absent := Application{fonts_available: false}
 assert run_example(mut absent) == none
 assert !absent.window_open
}
