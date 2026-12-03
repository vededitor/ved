// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
// Executable V translations of the production API documentation examples.
module geometry

// Upstream documentation starting at geometry.rs:55.
fn test_api_example_01() {
	point_value := point[int](10, 20)
	println(point_value.debug()) // Outputs: Point { x: 10, y: 20 }
}

// Upstream documentation starting at geometry.rs:93.
fn test_api_example_02() {
	p := point(10, 20)
	assert p.x == 10
	assert p.y == 20
}

// Upstream documentation starting at geometry.rs:117.
fn test_api_example_03() {
	p := point_new(10, 20)
	assert p.x == 10
	assert p.y == 20
}

// Upstream documentation starting at geometry.rs:136.
fn test_api_example_04() {
	p := point[int](3, 4)
	p_float := p.map[f32](fn (coord int) f32 { return f32(coord) })
	assert p_float == point[f32](3.0, 4.0)
}

// Upstream documentation starting at geometry.rs:188.
fn test_api_example_05() {
	p := point[Pixels](px(10.0), px(20.0))
	scaled_p := p.scale(1.5)
	assert scaled_p == point[ScaledPixels](scaled_pixels_from_f32(15.0), scaled_pixels_from_f32(30.0))
}

// Upstream documentation starting at geometry.rs:210.
fn test_api_example_06() {
	p := point[Pixels](px(3.0), px(4.0))
	assert p.magnitude() == 5.0
}

// Upstream documentation starting at geometry.rs:282.
fn test_api_example_07() {
	p1 := point[int](3, 7)
	p2 := point[int](5, 2)
	max_point := p1.max(&p2)
	assert max_point == point[int](5, 7)
}

// Upstream documentation starting at geometry.rs:312.
fn test_api_example_08() {
	p1 := point[int](3, 7)
	p2 := point[int](5, 2)
	min_point := p1.min(&p2)
	assert min_point == point[int](3, 2)
}

// Upstream documentation starting at geometry.rs:342.
fn test_api_example_09() {
	p := point[int](10, 20)
	min := point[int](0, 5)
	max := point[int](15, 25)
	clamped_p := p.clamp(&min, &max)
	assert clamped_p == point[int](10, 20)

	p_out_of_bounds := point[int](-5, 30)
	clamped_p_out_of_bounds := p_out_of_bounds.clamp(&min, &max)
	assert clamped_p_out_of_bounds == point[int](0, 25)
}

// Upstream documentation starting at geometry.rs:411.
fn test_api_example_10() {
	my_size := size(10, 20)
	assert my_size.width == 10
	assert my_size.height == 20
}

// Upstream documentation starting at geometry.rs:437.
fn test_api_example_11() {
	my_size := size[int](10, 20)
	my_new_size := my_size.map[f32](fn (dimension int) f32 { return f32(dimension) * f32(1.5) })
	assert my_new_size == size[f32](15.0, 30.0)
}

// Upstream documentation starting at geometry.rs:480.
fn test_api_example_12() {
	size_value := size[Pixels](px(100.0), px(50.0))
	scaled_size := size_value.scale(2.0)
	assert scaled_size == size[ScaledPixels](scaled_pixels_from_f32(200.0), scaled_pixels_from_f32(100.0))
}

// Upstream documentation starting at geometry.rs:538.
fn test_api_example_13() {
	size1 := size[int](30, 40)
	size2 := size[int](50, 20)
	max_size := size1.max(&size2)
	assert max_size == size[int](50, 40)
}

// Upstream documentation starting at geometry.rs:568.
fn test_api_example_14() {
	size1 := size[int](30, 40)
	size2 := size[int](50, 20)
	min_size := size1.min(&size2)
	assert min_size == size[int](30, 20)
}

// Upstream documentation starting at geometry.rs:704.
fn test_api_example_15() {
	origin := point[int](0, 0)
	size_value := size[int](10, 20)
	bounds_value := bounds_new(origin, size_value)

	assert bounds_value.origin == origin
	assert bounds_value.size == size_value
}

// Upstream documentation starting at geometry.rs:795.
fn test_api_example_16() {
	top_left := point[int](0, 0)
	bottom_right := point[int](10, 10)
	bounds_value := bounds_from_corners(top_left, bottom_right)

	assert bounds_value.origin == top_left
	assert bounds_value.size.width == 10
	assert bounds_value.size.height == 10
}

// Upstream documentation starting at geometry.rs:933.
fn test_api_example_17() {
	bounds1 := bounds(point[int](0, 0), size[int](10, 10))
	bounds2 := bounds(point[int](5, 5), size[int](10, 10))
	bounds3 := bounds(point[int](20, 20), size[int](10, 10))

	assert bounds1.intersects(&bounds2) == true // Overlapping bounds
	assert bounds1.intersects(&bounds3) == false // Non-overlapping bounds
}

// Upstream documentation starting at geometry.rs:981.
fn test_api_example_18() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	center := bounds_value.center()
	assert center == point[int](5, 10)
}

// Upstream documentation starting at geometry.rs:1014.
fn test_api_example_19() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	half_perimeter := bounds_value.half_perimeter()
	assert half_perimeter == 30
}

// Upstream documentation starting at geometry.rs:1041.
fn test_api_example_20() {
	bounds_value := bounds(point[int](10, 10), size[int](10, 10))
	expanded_bounds := bounds_value.dilate(5)
	assert expanded_bounds == bounds(point[int](5, 5), size[int](20, 20))
}

// Upstream documentation starting at geometry.rs:1111.
fn test_api_example_21() {
	bounds1 := bounds(point[int](0, 0), size[int](10, 10))
	bounds2 := bounds(point[int](5, 5), size[int](10, 10))
	intersection := bounds1.intersect(&bounds2)

	assert intersection == bounds(point[int](5, 5), size[int](5, 5))
}

// Upstream documentation starting at geometry.rs:1153.
fn test_api_example_22() {
	bounds1 := bounds(point[int](0, 0), size[int](10, 10))
	bounds2 := bounds(point[int](5, 5), size[int](15, 15))
	union_bounds := bounds1.union(&bounds2)

	assert union_bounds == bounds(point[int](0, 0), size[int](20, 20))
}

// Upstream documentation starting at geometry.rs:1192.
fn test_api_example_23() {
	bounds_value := bounds(point[int](5, 5), size[int](10, 10))
	empty := bounds(point[int](0, 0), size[int](0, 10))

	assert bounds_value.join(&empty) == bounds_value
	assert empty.join(&bounds_value) == bounds_value
}

// Upstream documentation starting at geometry.rs:1359.
fn test_api_example_24() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	top_right := bounds_value.top_right()
	assert top_right == point[int](10, 0)
}

// Upstream documentation starting at geometry.rs:1383.
fn test_api_example_25() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	bottom_right := bounds_value.bottom_right()
	assert bottom_right == point[int](10, 20)
}

// Upstream documentation starting at geometry.rs:1407.
fn test_api_example_26() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	bottom_left := bounds_value.bottom_left()
	assert bottom_left == point[int](0, 20)
}

// Upstream documentation starting at geometry.rs:1436.
fn test_api_example_27() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 20))
	bottom_left := bounds_value.corner(Anchor.bottom_left)
	assert bottom_left == point[int](0, 20)
}

// Upstream documentation starting at geometry.rs:1471.
fn test_api_example_28() {
	bounds_value := bounds(point[int](0, 0), size[int](10, 10))
	inside_point := point[int](5, 5)
	outside_point := point[int](15, 15)

	assert bounds_value.contains(&inside_point)
	assert !bounds_value.contains(&outside_point)
}

// Upstream documentation starting at geometry.rs:1507.
fn test_api_example_29() {
	outer_bounds := bounds(point[int](0, 0), size[int](20, 20))
	inner_bounds := bounds(point[int](5, 5), size[int](10, 10))
	overlapping_bounds := bounds(point[int](15, 15), size[int](10, 10))

	assert inner_bounds.is_contained_within(&outer_bounds)
	assert !overlapping_bounds.is_contained_within(&outer_bounds)
}

// Upstream documentation starting at geometry.rs:1545.
fn test_api_example_30() {
	bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
	new_bounds := bounds_value.map[f64](fn (value f64) f64 { return value * 1.5 })

	assert new_bounds == bounds(point[f64](15.0, 15.0), size[f64](15.0, 30.0))
}

// Upstream documentation starting at geometry.rs:1584.
fn test_api_example_31() {
	bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
	new_bounds := bounds_value.map_origin(fn (value f64) f64 { return value * 1.5 })

	assert new_bounds == bounds(point[f64](15.0, 15.0), size[f64](10.0, 20.0))
}

// Upstream documentation starting at geometry.rs:1608.
fn test_api_example_32() {
	bounds_value := bounds(point[f64](10.0, 10.0), size[f64](10.0, 20.0))
	new_bounds := bounds_value.map_size(fn (value f64) f64 { return value * 1.5 })

	assert new_bounds == bounds(point[f64](10.0, 10.0), size[f64](15.0, 30.0))
}

// Upstream documentation starting at geometry.rs:1694.
fn test_api_example_33() {
	bounds_value := bounds(point[Pixels](px(10.0), px(20.0)), size[Pixels](px(30.0), px(40.0)))
	display_scale_factor := f32(2.0)
	scaled_bounds := bounds_value.scale(display_scale_factor)
	assert scaled_bounds == bounds(point[ScaledPixels](scaled_pixels_from_f32(20.0), scaled_pixels_from_f32(40.0)), size[ScaledPixels](scaled_pixels_from_f32(60.0), scaled_pixels_from_f32(80.0)))
}

// Upstream documentation starting at geometry.rs:1762.
fn test_api_example_34() {
	edges := Edges[f64]{ top: 10.0, right: 20.0, bottom: 30.0, left: 40.0 }

	assert edges.top == 10.0
	assert edges.right == 20.0
	assert edges.bottom == 30.0
	assert edges.left == 40.0
}

// Upstream documentation starting at geometry.rs:1844.
fn test_api_example_35() {
	uniform_edges := edges_all(10.0)
	assert uniform_edges.top == 10.0
	assert uniform_edges.right == 10.0
	assert uniform_edges.bottom == 10.0
	assert uniform_edges.left == 10.0
}

// Upstream documentation starting at geometry.rs:1877.
fn test_api_example_36() {
	edges := Edges[int]{ top: 10, right: 20, bottom: 30, left: 40 }
	edges_float := edges.map[f32](fn (value &int) f32 { return f32(*value) * f32(1.1) })
	assert edges_float == Edges[f32]{ top: 11.0, right: 22.0, bottom: 33.0, left: 44.0 }
}

// Upstream documentation starting at geometry.rs:1911.
fn test_api_example_37() {
	edges := Edges[int]{ top: 10, right: 0, bottom: 5, left: 0 }

	assert edges.any(fn (value &int) bool { return *value == 0 })
	assert edges.any(fn (value &int) bool { return *value > 0 })
	assert !edges.any(fn (value &int) bool { return *value > 10 })
}

// Upstream documentation starting at geometry.rs:1947.
fn test_api_example_38() {
	auto_edges := edges_auto()
	assert auto_edges.top == auto()
	assert auto_edges.right == auto()
	assert auto_edges.bottom == auto()
	assert auto_edges.left == auto()
}

// Upstream documentation starting at geometry.rs:1974.
fn test_api_example_39() {
	no_edges := edges_zero_length()
	assert no_edges.top == length_definite(definite_pixels(pixels_zero))
	assert no_edges.right == length_definite(definite_pixels(pixels_zero))
	assert no_edges.bottom == length_definite(definite_pixels(pixels_zero))
	assert no_edges.left == length_definite(definite_pixels(pixels_zero))
}

// Upstream documentation starting at geometry.rs:2004.
fn test_api_example_40() {
	no_edges := edges_zero_definite()
	assert no_edges.top == definite_pixels(px(0.0))
	assert no_edges.right == definite_pixels(px(0.0))
	assert no_edges.bottom == definite_pixels(px(0.0))
	assert no_edges.left == definite_pixels(px(0.0))
}

// Upstream documentation starting at geometry.rs:2032.
fn test_api_example_41() {
	edges := Edges[DefiniteLength]{ top: definite_absolute(absolute_pixels(px(10.0))), right: relative(0.5), bottom: definite_absolute(absolute_rems(rems(2.0))), left: relative(0.25) }
	parent_size := size[AbsoluteLength](absolute_pixels(px(200.0)), absolute_pixels(px(100.0)))
	rem_size := px(16.0)
	edges_in_pixels := edges_definite_to_pixels(edges, parent_size, rem_size)

	assert edges_in_pixels.top == px(10.0) // Absolute length in pixels
	assert edges_in_pixels.right == px(100.0) // 50% of parent width
	assert edges_in_pixels.bottom == px(32.0) // 2 rems
	assert edges_in_pixels.left == px(50.0) // 25% of parent width
}

// Upstream documentation starting at geometry.rs:2079.
fn test_api_example_42() {
	no_edges := edges_zero_absolute()
	assert no_edges.top == absolute_pixels(pixels_zero)
	assert no_edges.right == absolute_pixels(pixels_zero)
	assert no_edges.bottom == absolute_pixels(pixels_zero)
	assert no_edges.left == absolute_pixels(pixels_zero)
}

// Upstream documentation starting at geometry.rs:2107.
fn test_api_example_43() {
	edges := Edges[AbsoluteLength]{ top: absolute_pixels(px(10.0)), right: absolute_rems(rems(1.0)), bottom: absolute_pixels(px(20.0)), left: absolute_rems(rems(2.0)) }
	rem_size := px(16.0)
	edges_in_pixels := edges_absolute_to_pixels(edges, rem_size)

	assert edges_in_pixels.top == px(10.0) // Already in pixels
	assert edges_in_pixels.right == px(16.0) // 1 rem converted to pixels
	assert edges_in_pixels.bottom == px(20.0) // Already in pixels
	assert edges_in_pixels.left == px(32.0) // 2 rems converted to pixels
}

// Upstream documentation starting at geometry.rs:2149.
fn test_api_example_44() {
	edges := Edges[Pixels]{ top: px(10.0), right: px(20.0), bottom: px(30.0), left: px(40.0) }
	scaled_edges := edges.scale(2.0)
	assert scaled_edges.top == scaled_pixels_from_f32(20.0)
	assert scaled_edges.right == scaled_pixels_from_f32(40.0)
	assert scaled_edges.bottom == scaled_pixels_from_f32(60.0)
	assert scaled_edges.left == scaled_pixels_from_f32(80.0)
}

// Upstream documentation starting at geometry.rs:2267.
fn test_api_example_45() {
	assert Anchor.top_left.opposite() == Anchor.bottom_right
}

// Upstream documentation starting at geometry.rs:2289.
fn test_api_example_46() {
	result := Anchor.top_left.other_side_along(Axis.horizontal)
	assert result == Anchor.top_right
}

// Upstream documentation starting at geometry.rs:2364.
fn test_api_example_47() {
	uniform_corners := corners_all(5.0)
	assert uniform_corners.top_left == 5.0
	assert uniform_corners.top_right == 5.0
	assert uniform_corners.bottom_right == 5.0
	assert uniform_corners.bottom_left == 5.0
}

// Upstream documentation starting at geometry.rs:2397.
fn test_api_example_48() {
	corners := Corners[int]{ top_left: 10, top_right: 20, bottom_left: 30, bottom_right: 40 }
	assert corners.corner(Anchor.top_left) == 10
	assert corners.corner(Anchor.bottom_right) == 40
}

// Upstream documentation starting at geometry.rs:2397.
fn test_api_example_49() {
	corners := Corners[int]{ top_left: 10, top_right: 20, bottom_left: 30, bottom_right: 40 }
	assert corners.corner(Anchor.top_center) == 15
	assert corners.corner(Anchor.bottom_center) == 35
	assert corners.corner(Anchor.left_center) == 20
	assert corners.corner(Anchor.right_center) == 30
}

// Upstream documentation starting at geometry.rs:2456.
fn test_api_example_50() {
	corners := Corners[AbsoluteLength]{ top_left: absolute_pixels(px(15.0)), top_right: absolute_rems(rems(1.0)), bottom_right: absolute_pixels(px(30.0)), bottom_left: absolute_rems(rems(2.0)) }
	rem_size := px(16.0)
	corners_in_pixels := corners.to_pixels(rem_size)

	assert corners_in_pixels.top_left == px(15.0)
	assert corners_in_pixels.top_right == px(16.0) // 1 rem converted to pixels
	assert corners_in_pixels.bottom_right == px(30.0)
	assert corners_in_pixels.bottom_left == px(32.0) // 2 rems converted to pixels
}

// Upstream documentation starting at geometry.rs:2495.
fn test_api_example_51() {
	corners := Corners[Pixels]{ top_left: px(10.0), top_right: px(20.0), bottom_right: px(30.0), bottom_left: px(40.0) }
	scaled_corners := corners.scale(2.0)
	assert scaled_corners.top_left == scaled_pixels_from_f32(20.0)
	assert scaled_corners.top_right == scaled_pixels_from_f32(40.0)
	assert scaled_corners.bottom_right == scaled_pixels_from_f32(60.0)
	assert scaled_corners.bottom_left == scaled_pixels_from_f32(80.0)
}

// Upstream documentation starting at geometry.rs:2570.
fn test_api_example_52() {
	corners := Corners[Pixels]{ top_left: px(10.0), top_right: px(20.0), bottom_right: px(30.0), bottom_left: px(40.0) }
	corners_in_rems := corners.map[Rems](fn (value &Pixels) Rems {
		return rems(value.value / f32(16))
	})
	assert corners_in_rems == Corners[Rems]{ top_left: rems(0.625), top_right: rems(1.25), bottom_right: rems(1.875), bottom_left: rems(2.5) }
}

// Upstream documentation starting at geometry.rs:2729.
fn test_api_example_53() {
	// Define a length of 10 pixels
	length := px(10.0)

	// Define a length and scale it by a factor of 2
	scaled_length := length.scale(2.0)
	assert scaled_length == scaled_pixels_from_f32(20.0)
}

// Upstream documentation starting at geometry.rs:3084.
fn test_api_example_54() {
	pixels := DevicePixels{10} // 10 device pixels
	bytes_per_pixel := u8(4) // Assume each pixel is represented by 4 bytes (e.g., RGBA)
	total_bytes := pixels.to_bytes(bytes_per_pixel)
	assert total_bytes == 40 // 10 pixels * 4 bytes/pixel = 40 bytes
}

// Upstream documentation starting at geometry.rs:3439.
fn test_api_example_55() {
	length_in_pixels := absolute_pixels(px(42.0))
	length_in_rems := absolute_rems(rems(2.0))
	rem_size := px(16.0)

	assert length_in_pixels.to_pixels(rem_size) == px(42.0)
	assert length_in_rems.to_pixels(rem_size) == px(32.0)
}

// Upstream documentation starting at geometry.rs:3579.
fn test_api_example_56() {
	length_in_pixels := definite_absolute(absolute_pixels(px(42.0)))
	length_in_rems := definite_absolute(absolute_rems(rems(2.0)))
	length_as_fraction := relative(0.5)
	base_size := absolute_pixels(px(100.0))
	rem_size := px(16.0)

	assert length_in_pixels.to_pixels(base_size, rem_size) == px(42.0)
	assert length_in_rems.to_pixels(base_size, rem_size) == px(32.0)
	assert length_as_fraction.to_pixels(base_size, rem_size) == px(50.0)
}
