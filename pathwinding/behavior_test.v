module pathwinding

import math

fn line(a Point, b Point, sign f32) PathCurve {
	return PathCurve{p0: a, p1: b, b: Point{b.x-a.x,b.y-a.y}, sign: sign}
}

fn rectangle(left f32, top f32, right f32, bottom f32) []PathCurve {
	return [line(Point{left,top},Point{right,top},1),
		line(Point{right,top},Point{right,bottom},1),
		line(Point{right,bottom},Point{left,bottom},-1),
		line(Point{left,top},Point{left,bottom},-1)]
}

fn test_rectangle_merges_to_nine_tiles_and_borrows_input() {
	curves := rectangle(100,40,900,600)
	tiles := bin(&curves,false,1.25)
	assert tiles.tiles().len == 9
	assert curves.len == 4
	assert tiles.bounds().min == Point{125,50}
	assert tiles.bounds().max == Point{1125,750}
	assert tiles.painted_bounds().min.x == 125-margin
}

fn test_huge_path_clipping_reusable_binner() {
	curves := rectangle(-20000,-20000,20000,20000)
	mut workspace := Binner{}
	mut tiles := workspace.bin(&curves,false,1.5)
	assert tiles.tiles().len < 10000
	tiles.retain_visible(Bounds{Point{300,200},Point{420,290}})
	assert tiles.tiles().len > 0 && tiles.tiles().len < 20
	again := workspace.bin(&curves,false,1.5)
	assert again.tiles().len == 9
}

fn test_overflow_and_empty_paths() {
	empty := []PathCurve{}
	assert bin(&empty,false,1).tiles().len == 0
	radius := f32(math.max_f32 / 4)
	curves := rectangle(-radius,-radius,radius,radius)
	assert bin(&curves,false,1).tiles().len > 0
	assert bin(&curves,false,4).tiles().len == 0
	large := rectangle(-f32(math.max_f32)*0.75,-1,f32(math.max_f32)*0.75,1)
	assert bin(&large,false,1).tiles().len == 0
}

fn test_ordered_bits_and_fill_rules() {
	assert ordered_bits(-20) < ordered_bits(-1)
	assert ordered_bits(-1) < ordered_bits(0)
	assert ordered_bits(0) < ordered_bits(3)
	assert fills(-2,false) && !fills(-2,true)
	assert fills(-3,true) && !fills(0,false)
}

fn test_quadratic_root_and_half_open_crossings() {
	c := PathCurve{p0:Point{0,0},p1:Point{10,10},a:Point{0,10},b:Point{10,0},sign:1}
	assert math.abs(c.x_at_y(2.5)-5) < 0.0001
	assert c.crosses(0) && !c.crosses(10)
	low,high := c.x_range(2.5,10)
	assert math.abs(low-5) < 0.0001 && high == 10
	assert monotone_quadratic_root(0,0,0,1) == 0
	assert line(Point{1,2},Point{4,2},1).x_at_y(2) == 1
}

fn test_even_odd_double_contour_and_bounds() {
	mut curves := rectangle(0,0,1000,1000)
	curves << rectangle(0,0,1000,1000)
	nonzero := bin(&curves,false,1)
	parity := bin(&curves,true,1)
	assert nonzero.tiles().len > parity.tiles().len
	for tile in nonzero.tiles() {
		assert tile.curve_start+tile.curve_count <= u32(nonzero.curves().len)
		assert tile.top_left.x < tile.bottom_right.x
		assert tile.top_left.y < tile.bottom_right.y
	}
}

fn test_listed_filters_invalid_indices_and_range() {
	input := [line(Point{0,0},Point{1,1},1)]
	keys := [u64(99),u64(0)]
	mut iterator := listed(&keys,&input,IndexRange{0,2})
	assert iterator.next() or { panic('missing valid curve') } == &input[0]
	assert iterator.next() == none
	mut invalid := listed(&keys,&input,IndexRange{0,3})
	assert invalid.next() == none
}
