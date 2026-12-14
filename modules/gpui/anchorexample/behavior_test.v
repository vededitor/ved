module anchorexample

fn test_anchor_positions() {
 top := resolved_position(.top_left,120,65)
 assert top.x == 0
 assert top.y == 0
 bottom := resolved_position(.bottom_right,120,65)
 assert bottom.x == 120
 assert bottom.y == -65
 middle := resolved_position(.left_center,120,65)
 assert middle.x == 120
 assert middle.y == -32.5
}

fn test_hover_updates_only_matching_button() {
 mut demo := AnchorDemo{}
 demo.on_hover(4,true)
 assert demo.hovered_button == none
 demo.on_hover(1,true)
 demo.on_hover(2,false)
 assert demo.hovered_button == 1
 demo.on_hover(1,false)
 assert demo.hovered_button == none
}
