// SPDX-License-Identifier: Apache-2.0
// Expansions of the Rust derives. See docs/geometry_adapters.md for syntax changes.
module geometry

import json2

fn clone_option[T](value ?T) ?T {
	if item := value { return clone_value(&item) }
	return none
}

pub fn (mut value Point[T]) refine(refinement &PointRefinement[T]) {
	if item := refinement.x { value.x = clone_value(&item) }
	if item := refinement.y { value.y = clone_value(&item) }
}

pub fn (value Point[T]) refined(refinement PointRefinement[T]) Point[T] {
	mut out := value
	if item := refinement.x { out.x = item }
	if item := refinement.y { out.y = item }
	return out
}

pub fn (value &Point[T]) is_superset_of(refinement &PointRefinement[T]) bool {
	if item := refinement.x {
		if value.x != item { return false }
	}
	if item := refinement.y {
		if value.y != item { return false }
	}
	return true
}

pub fn (value &Point[T]) subtract(refinement &PointRefinement[T]) PointRefinement[T] {
	mut out := PointRefinement[T]{}
	if item := refinement.x {
		if value.x != item { out.x = clone_value(&value.x) }
	} else {
		out.x = clone_value(&value.x)
	}
	if item := refinement.y {
		if value.y != item { out.y = clone_value(&value.y) }
	} else {
		out.y = clone_value(&value.y)
	}
	return out
}

pub fn (mut value PointRefinement[T]) refine(refinement &PointRefinement[T]) {
	if item := refinement.x { value.x = clone_value(&item) }
	if item := refinement.y { value.y = clone_value(&item) }
}

pub fn (value PointRefinement[T]) refined(refinement PointRefinement[T]) PointRefinement[T] {
	mut out := value
	if item := refinement.x { out.x = item }
	if item := refinement.y { out.y = item }
	return out
}

pub fn (value &PointRefinement[T]) is_superset_of(refinement &PointRefinement[T]) bool {
	if expected := refinement.x {
		if actual := value.x {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.y {
		if actual := value.y {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	return true
}

pub fn (value &PointRefinement[T]) subtract(refinement &PointRefinement[T]) PointRefinement[T] {
	mut out := PointRefinement[T]{}
	if actual := value.x {
		if expected := refinement.x {
			if actual != expected { out.x = clone_value(&actual) }
		} else {
			out.x = clone_value(&actual)
		}
	}
	if actual := value.y {
		if expected := refinement.y {
			if actual != expected { out.y = clone_value(&actual) }
		} else {
			out.y = clone_value(&actual)
		}
	}
	return out
}

pub fn (value &PointRefinement[T]) is_empty() bool { return value.x == none && value.y == none }

// The upstream generated method returns true when ANY field is Some.
pub fn (value &PointRefinement[T]) is_some() bool { return !value.is_empty() }

pub fn (value &PointRefinement[T]) clone() PointRefinement[T] {
	return PointRefinement[T]{ x: clone_option(value.x), y: clone_option(value.y) }
}

pub fn point_from_refinement[T](value PointRefinement[T]) Point[T] {
	return Point[T]{ x: value.x or { T{} }, y: value.y or { T{} } }
}

pub fn (value &Point[T]) equal(other &Point[T]) bool { return *value == *other }

pub fn (value &Point[T]) serialize() string { return json2.encode(value) }

pub fn point_deserialize[T](text &string) !Point[T] {
	return point_deserialize_with[T](text, serde_coordinate[T])
}

pub fn (mut value Size[T]) refine(refinement &SizeRefinement[T]) {
	if item := refinement.width { value.width = clone_value(&item) }
	if item := refinement.height { value.height = clone_value(&item) }
}

pub fn (value Size[T]) refined(refinement SizeRefinement[T]) Size[T] {
	mut out := value
	if item := refinement.width { out.width = item }
	if item := refinement.height { out.height = item }
	return out
}

pub fn (value &Size[T]) is_superset_of(refinement &SizeRefinement[T]) bool {
	if item := refinement.width {
		if value.width != item { return false }
	}
	if item := refinement.height {
		if value.height != item { return false }
	}
	return true
}

pub fn (value &Size[T]) subtract(refinement &SizeRefinement[T]) SizeRefinement[T] {
	mut out := SizeRefinement[T]{}
	if item := refinement.width {
		if value.width != item { out.width = clone_value(&value.width) }
	} else {
		out.width = clone_value(&value.width)
	}
	if item := refinement.height {
		if value.height != item { out.height = clone_value(&value.height) }
	} else {
		out.height = clone_value(&value.height)
	}
	return out
}

pub fn (mut value SizeRefinement[T]) refine(refinement &SizeRefinement[T]) {
	if item := refinement.width { value.width = clone_value(&item) }
	if item := refinement.height { value.height = clone_value(&item) }
}

pub fn (value SizeRefinement[T]) refined(refinement SizeRefinement[T]) SizeRefinement[T] {
	mut out := value
	if item := refinement.width { out.width = item }
	if item := refinement.height { out.height = item }
	return out
}

pub fn (value &SizeRefinement[T]) is_superset_of(refinement &SizeRefinement[T]) bool {
	if expected := refinement.width {
		if actual := value.width {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.height {
		if actual := value.height {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	return true
}

pub fn (value &SizeRefinement[T]) subtract(refinement &SizeRefinement[T]) SizeRefinement[T] {
	mut out := SizeRefinement[T]{}
	if actual := value.width {
		if expected := refinement.width {
			if actual != expected { out.width = clone_value(&actual) }
		} else {
			out.width = clone_value(&actual)
		}
	}
	if actual := value.height {
		if expected := refinement.height {
			if actual != expected { out.height = clone_value(&actual) }
		} else {
			out.height = clone_value(&actual)
		}
	}
	return out
}

pub fn (value &SizeRefinement[T]) is_empty() bool {
	return value.width == none && value.height == none
}

// The upstream generated method returns true when ANY field is Some.
pub fn (value &SizeRefinement[T]) is_some() bool { return !value.is_empty() }

pub fn (value &SizeRefinement[T]) clone() SizeRefinement[T] {
	return SizeRefinement[T]{ width: clone_option(value.width), height: clone_option(value.height) }
}

pub fn size_from_refinement[T](value SizeRefinement[T]) Size[T] {
	return Size[T]{ width: value.width or { T{} }, height: value.height or { T{} } }
}

pub fn (value &Size[T]) equal(other &Size[T]) bool { return *value == *other }

pub fn (value &Size[T]) serialize() string { return json2.encode(value) }

pub fn size_deserialize[T](text &string) !Size[T] {
	return size_deserialize_with[T](text, serde_coordinate[T])
}

pub fn (mut value Bounds[T]) refine(refinement &BoundsRefinement[T]) {
	if item := refinement.origin { value.origin = clone_value(&item) }
	if item := refinement.size { value.size = clone_value(&item) }
}

pub fn (value Bounds[T]) refined(refinement BoundsRefinement[T]) Bounds[T] {
	mut out := value
	if item := refinement.origin { out.origin = item }
	if item := refinement.size { out.size = item }
	return out
}

pub fn (value &Bounds[T]) is_superset_of(refinement &BoundsRefinement[T]) bool {
	if item := refinement.origin {
		if value.origin != item { return false }
	}
	if item := refinement.size {
		if value.size != item { return false }
	}
	return true
}

pub fn (value &Bounds[T]) subtract(refinement &BoundsRefinement[T]) BoundsRefinement[T] {
	mut out := BoundsRefinement[T]{}
	if item := refinement.origin {
		if value.origin != item { out.origin = clone_value(&value.origin) }
	} else {
		out.origin = clone_value(&value.origin)
	}
	if item := refinement.size {
		if value.size != item { out.size = clone_value(&value.size) }
	} else {
		out.size = clone_value(&value.size)
	}
	return out
}

pub fn (mut value BoundsRefinement[T]) refine(refinement &BoundsRefinement[T]) {
	if item := refinement.origin { value.origin = clone_value(&item) }
	if item := refinement.size { value.size = clone_value(&item) }
}

pub fn (value BoundsRefinement[T]) refined(refinement BoundsRefinement[T]) BoundsRefinement[T] {
	mut out := value
	if item := refinement.origin { out.origin = item }
	if item := refinement.size { out.size = item }
	return out
}

pub fn (value &BoundsRefinement[T]) is_superset_of(refinement &BoundsRefinement[T]) bool {
	if expected := refinement.origin {
		if actual := value.origin {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.size {
		if actual := value.size {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	return true
}

pub fn (value &BoundsRefinement[T]) subtract(refinement &BoundsRefinement[T]) BoundsRefinement[T] {
	mut out := BoundsRefinement[T]{}
	if actual := value.origin {
		if expected := refinement.origin {
			if actual != expected { out.origin = clone_value(&actual) }
		} else {
			out.origin = clone_value(&actual)
		}
	}
	if actual := value.size {
		if expected := refinement.size {
			if actual != expected { out.size = clone_value(&actual) }
		} else {
			out.size = clone_value(&actual)
		}
	}
	return out
}

pub fn (value &BoundsRefinement[T]) is_empty() bool {
	return value.origin == none && value.size == none
}

// The upstream generated method returns true when ANY field is Some.
pub fn (value &BoundsRefinement[T]) is_some() bool { return !value.is_empty() }

pub fn (value &BoundsRefinement[T]) clone() BoundsRefinement[T] {
	return BoundsRefinement[T]{ origin: clone_option(value.origin), size: clone_option(value.size) }
}

pub fn bounds_from_refinement[T](value BoundsRefinement[T]) Bounds[T] {
	return Bounds[T]{ origin: value.origin or { Point[T]{} }, size: value.size or { Size[T]{} } }
}

pub fn (value &Bounds[T]) equal(other &Bounds[T]) bool { return *value == *other }

pub fn (value &Bounds[T]) serialize() string { return json2.encode(value) }

pub fn bounds_deserialize[T](text &string) !Bounds[T] {
	return bounds_deserialize_with[T](text, serde_coordinate[T])
}

pub fn (mut value Edges[T]) refine(refinement &EdgesRefinement[T]) {
	if item := refinement.top { value.top = clone_value(&item) }
	if item := refinement.right { value.right = clone_value(&item) }
	if item := refinement.bottom { value.bottom = clone_value(&item) }
	if item := refinement.left { value.left = clone_value(&item) }
}

pub fn (value Edges[T]) refined(refinement EdgesRefinement[T]) Edges[T] {
	mut out := value
	if item := refinement.top { out.top = item }
	if item := refinement.right { out.right = item }
	if item := refinement.bottom { out.bottom = item }
	if item := refinement.left { out.left = item }
	return out
}

pub fn (value &Edges[T]) is_superset_of(refinement &EdgesRefinement[T]) bool {
	if item := refinement.top {
		if value.top != item { return false }
	}
	if item := refinement.right {
		if value.right != item { return false }
	}
	if item := refinement.bottom {
		if value.bottom != item { return false }
	}
	if item := refinement.left {
		if value.left != item { return false }
	}
	return true
}

pub fn (value &Edges[T]) subtract(refinement &EdgesRefinement[T]) EdgesRefinement[T] {
	mut out := EdgesRefinement[T]{}
	if item := refinement.top {
		if value.top != item { out.top = clone_value(&value.top) }
	} else {
		out.top = clone_value(&value.top)
	}
	if item := refinement.right {
		if value.right != item { out.right = clone_value(&value.right) }
	} else {
		out.right = clone_value(&value.right)
	}
	if item := refinement.bottom {
		if value.bottom != item { out.bottom = clone_value(&value.bottom) }
	} else {
		out.bottom = clone_value(&value.bottom)
	}
	if item := refinement.left {
		if value.left != item { out.left = clone_value(&value.left) }
	} else {
		out.left = clone_value(&value.left)
	}
	return out
}

pub fn (mut value EdgesRefinement[T]) refine(refinement &EdgesRefinement[T]) {
	if item := refinement.top { value.top = clone_value(&item) }
	if item := refinement.right { value.right = clone_value(&item) }
	if item := refinement.bottom { value.bottom = clone_value(&item) }
	if item := refinement.left { value.left = clone_value(&item) }
}

pub fn (value EdgesRefinement[T]) refined(refinement EdgesRefinement[T]) EdgesRefinement[T] {
	mut out := value
	if item := refinement.top { out.top = item }
	if item := refinement.right { out.right = item }
	if item := refinement.bottom { out.bottom = item }
	if item := refinement.left { out.left = item }
	return out
}

pub fn (value &EdgesRefinement[T]) is_superset_of(refinement &EdgesRefinement[T]) bool {
	if expected := refinement.top {
		if actual := value.top {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.right {
		if actual := value.right {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.bottom {
		if actual := value.bottom {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.left {
		if actual := value.left {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	return true
}

pub fn (value &EdgesRefinement[T]) subtract(refinement &EdgesRefinement[T]) EdgesRefinement[T] {
	mut out := EdgesRefinement[T]{}
	if actual := value.top {
		if expected := refinement.top {
			if actual != expected { out.top = clone_value(&actual) }
		} else {
			out.top = clone_value(&actual)
		}
	}
	if actual := value.right {
		if expected := refinement.right {
			if actual != expected { out.right = clone_value(&actual) }
		} else {
			out.right = clone_value(&actual)
		}
	}
	if actual := value.bottom {
		if expected := refinement.bottom {
			if actual != expected { out.bottom = clone_value(&actual) }
		} else {
			out.bottom = clone_value(&actual)
		}
	}
	if actual := value.left {
		if expected := refinement.left {
			if actual != expected { out.left = clone_value(&actual) }
		} else {
			out.left = clone_value(&actual)
		}
	}
	return out
}

pub fn (value &EdgesRefinement[T]) is_empty() bool {
	return value.top == none && value.right == none && value.bottom == none && value.left == none
}

// The upstream generated method returns true when ANY field is Some.
pub fn (value &EdgesRefinement[T]) is_some() bool { return !value.is_empty() }

pub fn (value &EdgesRefinement[T]) clone() EdgesRefinement[T] {
	return EdgesRefinement[T]{ top: clone_option(value.top), right: clone_option(value.right), bottom: clone_option(value.bottom), left: clone_option(value.left) }
}

pub fn edges_from_refinement[T](value EdgesRefinement[T]) Edges[T] {
	return Edges[T]{ top: value.top or { T{} }, right: value.right or { T{} }, bottom: value.bottom or { T{} }, left: value.left or { T{} } }
}

pub fn (value &Edges[T]) equal(other &Edges[T]) bool { return *value == *other }

pub fn (value &Edges[T]) debug() string {
	return 'Edges { top: ${value.top}, right: ${value.right}, bottom: ${value.bottom}, left: ${value.left} }'
}

pub fn (mut value Corners[T]) refine(refinement &CornersRefinement[T]) {
	if item := refinement.top_left { value.top_left = clone_value(&item) }
	if item := refinement.top_right { value.top_right = clone_value(&item) }
	if item := refinement.bottom_right { value.bottom_right = clone_value(&item) }
	if item := refinement.bottom_left { value.bottom_left = clone_value(&item) }
}

pub fn (value Corners[T]) refined(refinement CornersRefinement[T]) Corners[T] {
	mut out := value
	if item := refinement.top_left { out.top_left = item }
	if item := refinement.top_right { out.top_right = item }
	if item := refinement.bottom_right { out.bottom_right = item }
	if item := refinement.bottom_left { out.bottom_left = item }
	return out
}

pub fn (value &Corners[T]) is_superset_of(refinement &CornersRefinement[T]) bool {
	if item := refinement.top_left {
		if value.top_left != item { return false }
	}
	if item := refinement.top_right {
		if value.top_right != item { return false }
	}
	if item := refinement.bottom_right {
		if value.bottom_right != item { return false }
	}
	if item := refinement.bottom_left {
		if value.bottom_left != item { return false }
	}
	return true
}

pub fn (value &Corners[T]) subtract(refinement &CornersRefinement[T]) CornersRefinement[T] {
	mut out := CornersRefinement[T]{}
	if item := refinement.top_left {
		if value.top_left != item { out.top_left = clone_value(&value.top_left) }
	} else {
		out.top_left = clone_value(&value.top_left)
	}
	if item := refinement.top_right {
		if value.top_right != item { out.top_right = clone_value(&value.top_right) }
	} else {
		out.top_right = clone_value(&value.top_right)
	}
	if item := refinement.bottom_right {
		if value.bottom_right != item { out.bottom_right = clone_value(&value.bottom_right) }
	} else {
		out.bottom_right = clone_value(&value.bottom_right)
	}
	if item := refinement.bottom_left {
		if value.bottom_left != item { out.bottom_left = clone_value(&value.bottom_left) }
	} else {
		out.bottom_left = clone_value(&value.bottom_left)
	}
	return out
}

pub fn (mut value CornersRefinement[T]) refine(refinement &CornersRefinement[T]) {
	if item := refinement.top_left { value.top_left = clone_value(&item) }
	if item := refinement.top_right { value.top_right = clone_value(&item) }
	if item := refinement.bottom_right { value.bottom_right = clone_value(&item) }
	if item := refinement.bottom_left { value.bottom_left = clone_value(&item) }
}

pub fn (value CornersRefinement[T]) refined(refinement CornersRefinement[T]) CornersRefinement[T] {
	mut out := value
	if item := refinement.top_left { out.top_left = item }
	if item := refinement.top_right { out.top_right = item }
	if item := refinement.bottom_right { out.bottom_right = item }
	if item := refinement.bottom_left { out.bottom_left = item }
	return out
}

pub fn (value &CornersRefinement[T]) is_superset_of(refinement &CornersRefinement[T]) bool {
	if expected := refinement.top_left {
		if actual := value.top_left {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.top_right {
		if actual := value.top_right {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.bottom_right {
		if actual := value.bottom_right {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	if expected := refinement.bottom_left {
		if actual := value.bottom_left {
			if actual != expected { return false }
		} else {
			return false
		}
	}
	return true
}

pub fn (value &CornersRefinement[T]) subtract(refinement &CornersRefinement[T]) CornersRefinement[T] {
	mut out := CornersRefinement[T]{}
	if actual := value.top_left {
		if expected := refinement.top_left {
			if actual != expected { out.top_left = clone_value(&actual) }
		} else {
			out.top_left = clone_value(&actual)
		}
	}
	if actual := value.top_right {
		if expected := refinement.top_right {
			if actual != expected { out.top_right = clone_value(&actual) }
		} else {
			out.top_right = clone_value(&actual)
		}
	}
	if actual := value.bottom_right {
		if expected := refinement.bottom_right {
			if actual != expected { out.bottom_right = clone_value(&actual) }
		} else {
			out.bottom_right = clone_value(&actual)
		}
	}
	if actual := value.bottom_left {
		if expected := refinement.bottom_left {
			if actual != expected { out.bottom_left = clone_value(&actual) }
		} else {
			out.bottom_left = clone_value(&actual)
		}
	}
	return out
}

pub fn (value &CornersRefinement[T]) is_empty() bool {
	return value.top_left == none && value.top_right == none && value.bottom_right == none && value.bottom_left == none
}

// The upstream generated method returns true when ANY field is Some.
pub fn (value &CornersRefinement[T]) is_some() bool { return !value.is_empty() }

pub fn (value &CornersRefinement[T]) clone() CornersRefinement[T] {
	return CornersRefinement[T]{ top_left: clone_option(value.top_left), top_right: clone_option(value.top_right), bottom_right: clone_option(value.bottom_right), bottom_left: clone_option(value.bottom_left) }
}

pub fn corners_from_refinement[T](value CornersRefinement[T]) Corners[T] {
	return Corners[T]{ top_left: value.top_left or { T{} }, top_right: value.top_right or { T{} }, bottom_right: value.bottom_right or { T{} }, bottom_left: value.bottom_left or { T{} } }
}

pub fn (value &Corners[T]) equal(other &Corners[T]) bool { return *value == *other }

pub fn (value &Corners[T]) debug() string {
	return 'Corners { top_left: ${value.top_left}, top_right: ${value.top_right}, bottom_right: ${value.bottom_right}, bottom_left: ${value.bottom_left} }'
}

pub fn (value &Pixels) to_json() string { return json2.encode(value.value) }

pub fn (mut value Pixels) from_json_number(raw string) ! { value.value = parse_float(&raw)! }

pub fn (value &DevicePixels) to_json() string { return json2.encode(value.value) }

pub fn (mut value DevicePixels) from_json_number(raw string) ! {
	value.value = serde_integer[i32](&raw)!
}

pub fn (value &Radians) to_json() string { return json2.encode(value.value) }

pub fn (mut value Radians) from_json_number(raw string) ! { value.value = parse_float(&raw)! }

pub fn (value &Percentage) to_json() string { return json2.encode(value.value) }

pub fn (mut value Percentage) from_json_number(raw string) ! { value.value = parse_float(&raw)! }

pub fn (value &AbsoluteLength) to_json() string { return value.serialize() }

pub fn (mut value AbsoluteLength) from_json_string(raw string) ! {
	// json2 passes the raw string contents; decode escapes before the CSS parser.
	quoted := '"' + raw + '"'
	decoded := json2.decode[string](quoted)!
	value = absolute_visit_str(&decoded)!
}

pub fn (value &DefiniteLength) to_json() string { return value.serialize() }

pub fn (mut value DefiniteLength) from_json_string(raw string) ! {
	// json2 passes the raw string contents; decode escapes before the CSS parser.
	quoted := '"' + raw + '"'
	decoded := json2.decode[string](quoted)!
	value = definite_visit_str(&decoded)!
}

pub fn (value &Length) to_json() string { return value.serialize() }

pub fn (mut value Length) from_json_string(raw string) ! {
	// json2 passes the raw string contents; decode escapes before the CSS parser.
	quoted := '"' + raw + '"'
	decoded := json2.decode[string](quoted)!
	value = length_visit_str(&decoded)!
}

pub fn (a AbsoluteLength) == (b AbsoluteLength) bool {
	return a.unit == b.unit && a.value == b.value
}

pub fn (a DefiniteLength) == (b DefiniteLength) bool {
	return a.unit == b.unit && if a.unit == .absolute {
		a.absolute == b.absolute
	} else {
		a.fraction == b.fraction
	}
}

pub fn (a Length) == (b Length) bool {
	return a.is_auto == b.is_auto && (a.is_auto || a.definite == b.definite)
}

pub fn (a GridPlacement) == (b GridPlacement) bool {
	return a.kind == b.kind && match a.kind {
		.auto { true }
		.line { a.line == b.line }
		.span { a.span == b.span }
	}
}

pub fn (axis Axis) serialize() string {
	return if axis == .vertical { '"Vertical"'.to_owned() } else { '"Horizontal"'.to_owned() }
}

pub fn axis_deserialize(text &string) !Axis {
	return serde_axis(text)
}

pub fn (placement &GridPlacement) serialize() string {
	return match placement.kind {
		.auto { '"Auto"'.to_owned() }
		.line { '{"Line":${placement.line}}' }
		.span { '{"Span":${placement.span}}' }
	}
}

pub fn grid_placement_deserialize(text &string) !GridPlacement {
	return serde_grid_placement(text)
}

// Hashing delegates only the hasher algorithm, as Rust's generic Hasher does.
pub interface HashSink {
mut:
	write_u32(value u32)
}

pub fn (value &Pixels) hash(mut state HashSink) { state.write_u32(value.hash_bits()) }

// Explicit entry points for derive-generated defaults.
pub fn point_default[T]() Point[T] { return Point[T]{} }

pub fn size_default[T]() Size[T] { return Size[T]{} }

pub fn bounds_default[T]() Bounds[T] { return Bounds[T]{} }

pub fn edges_default[T]() Edges[T] { return Edges[T]{} }

pub fn corners_default[T]() Corners[T] { return Corners[T]{} }

pub fn (value &Point[T]) debug() string { return 'Point { x: ${value.x}, y: ${value.y} }' }

pub fn (value &Bounds[T]) debug() string {
	return 'Bounds { origin: ${value.origin.debug()}, size: ${value.size.debug()} }'
}

pub fn (value &GridLocation) clone() GridLocation { return GridLocation{value.row, value.column} }

pub fn (value &GridPlacement) clone() GridPlacement {
	return GridPlacement{value.kind, value.line, value.span}
}

pub fn (value &GridLocation) equal(other &GridLocation) bool { return *value == *other }

pub fn (value &GridPlacement) equal(other &GridPlacement) bool { return *value == *other }

pub fn (value &GridLocation) serialize() string {
	return '{"row":{"start":${value.row.start.serialize()},"end":${value.row.end.serialize()}},"column":{"start":${value.column.start.serialize()},"end":${value.column.end.serialize()}}}'
}

fn grid_range_deserialize(text &string) !GridRange {
	return serde_grid_range(text)
}

pub fn grid_location_deserialize(text &string) !GridLocation {
	return serde_grid_location(text)
}

// A generic Rust Hash bound is supplied as a typed coordinate-hasher callback.
// Values are borrowed and visited in declaration order; no coordinate moves.
pub fn (value &Point[T]) hash(mut state HashSink, coordinate fn (&T, mut HashSink)) {
	coordinate(&value.x, mut state)
	coordinate(&value.y, mut state)
}

pub fn (value &Size[T]) hash(mut state HashSink, coordinate fn (&T, mut HashSink)) {
	coordinate(&value.width, mut state)
	coordinate(&value.height, mut state)
}

pub fn (value &Bounds[T]) hash(mut state HashSink, coordinate fn (&T, mut HashSink)) {
	value.origin.hash(mut state, coordinate)
	value.size.hash(mut state, coordinate)
}

pub fn (value &DevicePixels) hash(mut state HashSink) { state.write_u32(u32(value.value)) }

// Schemars itself is external. The adapter supplies the schema for generic T;
// this module owns the geometry field names, required fields and object shape.
pub interface SchemaProvider {
	schema_for(type_name &string) !string
}

pub struct MissingSchemaProvider {}

pub fn (provider &MissingSchemaProvider) schema_for(type_name &string) !string {
	return error('missing schemars schema for ${*type_name}')
}

fn geometry_object_schema(unit_schema &string, names []string) !string {
	_ = json2.decode[json2.Any](*unit_schema)!
	mut properties := []string{}
	for name in names { properties << '${json2.encode(name)}:${*unit_schema}' }
	return '{"type":"object","properties":{${properties.join(',')}},"required":${json2.encode(names)}}'
}

pub fn point_json_schema[T](provider &SchemaProvider) !string {
	name := typeof(T{}).name
	unit_schema := provider.schema_for(&name)!
	return geometry_object_schema(&unit_schema, ['x', 'y'])
}

pub fn pixels_json_schema() string { return '{"type":"number","format":"float"}'.to_owned() }

pub fn grid_placement_json_schema() string {
	return '{"oneOf":[{"type":"object","properties":{"Line":{"type":"integer","minimum":-32768,"maximum":32767}},"required":["Line"],"additionalProperties":false},{"type":"object","properties":{"Span":{"type":"integer","minimum":0,"maximum":65535}},"required":["Span"],"additionalProperties":false},{"type":"string","enum":["Auto"]}]}'.to_owned()
}

pub fn grid_location_json_schema() string {
	placement := grid_placement_json_schema()
	range := '{"type":"object","properties":{"start":${placement},"end":${placement}},"required":["start","end"]}'
	return '{"type":"object","properties":{"row":${range},"column":${range}},"required":["row","column"]}'
}
