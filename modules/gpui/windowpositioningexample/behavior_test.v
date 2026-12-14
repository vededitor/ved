module windowpositioningexample

import ui

fn test_positions_on_negative_coordinate_display() {
 specs := positions(Display{id: 7, bounds: ui.rect(-1920,0,1920,1080)})
 assert specs.len == 9
 assert specs[0].options.bounds.x == -1770
 assert specs[1].options.bounds.x == -500
 assert specs[2].options.bounds.y == 855
 assert specs[6].options.bounds.x == -1135
 assert specs[6].options.bounds.y == 502.5
 for i in 0 .. specs.len {
  assert specs[i].options.display_id == 7
  assert specs[i].options.bounds.width == 350
  assert specs[i].options.bounds.height == 75
 }
}
