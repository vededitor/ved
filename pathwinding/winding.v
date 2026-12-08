module pathwinding

import math

// Translation of crates/gpui/src/path_winding.rs. Geometry records are value
// adapters for the sibling GPUI ABI; arrays and PathTiles retain unique owners.
pub const margin = f32(0.5 + 1.0 / 256.0)

pub struct Point {
pub mut:
	x f32
	y f32
}

pub struct Bounds {
pub:
	min Point
	max Point
}

pub struct PathCurve {
pub:
	p0 Point
	p1 Point
	a Point
	b Point
	sign f32
	pad u32
}

pub struct PathTile {
pub:
	paint u32
	curve_start u32
	curve_count u32
	reference Point
	backdrop int
	curves_top_left Point
	curves_bottom_right Point
pub mut:
	top_left Point
	bottom_right Point
}

pub struct PathTiles {
	path_bounds Bounds
mut:
	path_tiles []PathTile
	path_curves []PathCurve
}

fn fast_min(a f32, b f32) f32 { return if a < b { a } else { b } }
fn fast_max(a f32, b f32) f32 { return if a > b { a } else { b } }
fn fast_clamp(x f32, low f32, high f32) f32 { return fast_min(fast_max(x, low), high) }

pub fn (p &PathTiles) bounds() Bounds { return p.path_bounds }
pub fn (p &PathTiles) painted_bounds() Bounds {
	if p.path_tiles.len == 0 { return p.path_bounds }
	return Bounds{Point{p.path_bounds.min.x - margin, p.path_bounds.min.y - margin},
		Point{p.path_bounds.max.x + margin, p.path_bounds.max.y + margin}}
}

pub fn (p &'a PathTiles) tiles['a]() &'a []PathTile { return &p.path_tiles }
pub fn (p &'a PathTiles) curves['a]() &'a []PathCurve { return &p.path_curves }

pub fn (mut p PathTiles) retain_visible(mask Bounds) {
	mut kept := []PathTile{cap: p.path_tiles.len}
	for tile in p.path_tiles {
		if tile.top_left.x < mask.max.x && tile.top_left.y < mask.max.y
			&& tile.bottom_right.x > mask.min.x && tile.bottom_right.y > mask.min.y {
			kept << tile
		}
	}
	p.path_tiles = kept
}

pub fn bin(curves &[]PathCurve, even_odd bool, scale f32) PathTiles {
	assert scale > 0 && math.is_finite(scale)
	if curves.len == 0 { return PathTiles{} }
	// Rust's thread-local cache is represented by a call-local unique workspace.
	// Reuse is available through Binner.bin; no shared mutable storage is needed.
	mut binner := Binner{}
	return binner.bin(curves, even_odd, scale)
}

pub fn (mut binner Binner) bin(curves &[]PathCurve, even_odd bool, scale f32) PathTiles {
	assert scale > 0 && math.is_finite(scale)
	if curves.len == 0 { return PathTiles{} }
	min, max, length := binner.scale(curves, scale)
	grid := grid_covering(min, max, curves.len, length) or { return PathTiles{} }
	binner.find_spans(&grid)
	binner.fill_cells()
	tiles, listed_curves := binner.merge_cells(&grid, even_odd)
	return PathTiles{path_bounds: Bounds{min, max}, path_tiles: tiles, path_curves: listed_curves}
}

fn grid_cells(cell_size f32, size Point) f32 {
	return f32(math.floor(size.x / cell_size) + 1) * f32(math.floor(size.y / cell_size) + 1)
}

fn cell_size(curves f32, length f32, size Point) f32 {
	mut size_of_cell := f32(16)
	for grid_cells(size_of_cell, size) > 4096 { size_of_cell *= 2 }
	extent := fast_max(size.x, size.y)
	mut best_cost := f32(math.inf(1))
	mut best_size := size_of_cell
	for {
		listings := if size_of_cell >= extent { curves } else { curves + length / size_of_cell }
		area := fast_min(size_of_cell, size.x) * fast_min(size_of_cell, size.y) / 2
		empty_cells := fast_max(grid_cells(size_of_cell, size) - listings, 0)
		cost := listings * (320 + area) + empty_cells * 95
		if cost < best_cost { best_cost = cost; best_size = size_of_cell }
		if size_of_cell >= extent { return best_size }
		size_of_cell *= 2
	}
	return best_size
}

fn fills(winding int, even_odd bool) bool {
	return if even_odd { winding % 2 != 0 } else { winding != 0 }
}

pub struct Binner {
mut:
	input []PathCurve
	spans []Span
	cell_ends []int
	steps []int
	keys []u64
	runs []Run
	above []Run
}

struct Span { cell int count int key u64 }
struct IndexRange { start int end int }
struct Quad { min Point max Point }

fn (mut b Binner) scale(curves &[]PathCurve, factor f32) (Point, Point, f32) {
	mut min := Point{f32(math.inf(1)), f32(math.inf(1))}
	mut max := Point{f32(math.inf(-1)), f32(math.inf(-1))}
	mut length := f32(0)
	b.input.clear()
	for source in curves {
		curve := source.scaled(factor)
		min.x = fast_min(min.x, curve.min_x())
		max.x = fast_max(max.x, curve.max_x())
		min.y = fast_min(min.y, curve.p0.y)
		max.y = fast_max(max.y, curve.p1.y)
		length += curve.max_x() - curve.min_x() + curve.p1.y - curve.p0.y
		b.input << curve
	}
	return min, max, length
}

fn (mut b Binner) find_spans(grid &Grid) {
	cells := grid.rows * grid.columns
	b.spans.clear()
	b.cell_ends = []int{len: cells}
	b.steps = []int{len: cells}
	for index, curve in b.input {
		key := (u64(ordered_bits(curve.min_x())) << 32) | u64(index)
		for row in grid.row_of(curve.p0.y - margin) .. grid.row_of(curve.p1.y + margin) + 1 {
			row_top := grid.y(row)
			low, high := curve.x_range(row_top - margin, grid.y(row + 1) + margin)
			first := grid.column_of(low - margin)
			last := grid.column_of(high + margin)
			cell := row * grid.columns + first
			count := last + 1 - first
			b.spans << Span{cell, count, key}
			if cell >= 0 && cell + count <= b.cell_ends.len {
				for at in cell .. cell + count { b.cell_ends[at]++ }
			}
			if curve.crosses(row_top) && last + 1 < grid.columns && cell + count < b.steps.len {
				b.steps[cell + count] += curve.step()
			}
		}
	}
}

fn (mut b Binner) fill_cells() {
	mut total := 0
	for i in 0 .. b.cell_ends.len {
		count := b.cell_ends[i]
		b.cell_ends[i] = total
		total += count
	}
	b.keys = []u64{len: total}
	for span in b.spans {
		if span.cell < 0 || span.cell + span.count > b.cell_ends.len { continue }
		for cell in span.cell .. span.cell + span.count {
			cursor := b.cell_ends[cell]
			if cursor >= 0 && cursor < b.keys.len { b.keys[cursor] = span.key }
			b.cell_ends[cell]++
		}
	}
	mut start := 0
	for end in b.cell_ends {
		if start >= 0 && end >= start && end <= b.keys.len {
			// Sort the actual backing range; an ordinary ownership-mode slice owns a copy.
			mut sorted := b.keys[start..end].clone()
			sorted.sort()
			for index, key in sorted { b.keys[start + index] = key }
		}
		start = end
	}
}

fn (mut b Binner) merge_cells(grid &Grid, even_odd bool) ([]PathTile, []PathCurve) {
	mut tiles := []PathTile{}
	mut curves := []PathCurve{cap: b.keys.len}
	b.above.clear()
	mut cell_start := 0
	for row in 0 .. grid.rows {
		b.runs.clear()
		mut backdrop := 0
		for column in 0 .. grid.columns {
			index := row * grid.columns + column
			if index < b.steps.len { backdrop += b.steps[index] }
			cell_end := if index < b.cell_ends.len { b.cell_ends[index] } else { cell_start }
			list := IndexRange{cell_start, cell_end}
			cell_start = cell_end
			cell := grid.cell(column, row)
			mut quad := ?Quad(none)
			if list.start == list.end {
				if fills(backdrop, even_odd) { quad = Quad{cell.top_left(), cell.bottom_right()} }
			} else {
				mut measure := new_measure(cell, backdrop)
				mut iterator := listed(&b.keys, &b.input, list)
				for { curve := iterator.next() or { break }; measure.add(curve) }
				quad = measure.quad(even_odd)
			}
			q := quad or { continue }
			run := Run{start: column, end: column + 1, backdrop: backdrop, list: list,
				top_left: q.min, bottom_right: q.max}
			last_index := b.runs.len - 1
			if last_index >= 0 && b.runs[last_index].end == run.start
				&& b.runs[last_index].shades_like(&run, &b.keys) {
				b.runs[last_index].end = run.end
				mut left := b.runs[last_index].top_left
				mut right := b.runs[last_index].bottom_right
				extend_quad(mut left, mut right, &run)
				b.runs[last_index].top_left = left
				b.runs[last_index].bottom_right = right
			} else { b.runs << run }
		}
		mut above_index := 0
		for run_index in 0 .. b.runs.len {
			run := b.runs[run_index]
			for above_index < b.above.len && b.above[above_index].start < run.start { above_index++ }
			if above_index < b.above.len && b.above[above_index].start == run.start
				&& b.above[above_index].end == run.end && b.above[above_index].shades_like(&run, &b.keys) {
				tile_index := b.above[above_index].tile
				above_index++
				if tile_index >= 0 && tile_index < tiles.len {
					mut left := tiles[tile_index].top_left
					mut right := tiles[tile_index].bottom_right
					extend_quad(mut left, mut right, &run)
					tiles[tile_index].top_left = left
					tiles[tile_index].bottom_right = right
				}
				b.runs[run_index].tile = tile_index
			} else {
				curve_start := curves.len
				mut curves_min := Point{f32(math.inf(1)), f32(math.inf(1))}
				mut curves_max := Point{f32(math.inf(-1)), f32(math.inf(-1))}
				mut iterator := listed(&b.keys, &b.input, run.list)
				for {
					curve := iterator.next() or { break }
					box_margin := margin + f32(1.0 / 16.0)
					curves_min.x = fast_min(curves_min.x, curve.min_x() - box_margin)
					curves_min.y = fast_min(curves_min.y, curve.p0.y - box_margin)
					curves_max.x = fast_max(curves_max.x, curve.max_x() + box_margin)
					curves_max.y = fast_max(curves_max.y, curve.p1.y + box_margin)
					curves << *curve
				}
				tiles << PathTile{curve_start: u32(curve_start), curve_count: u32(curves.len - curve_start),
					top_left: run.top_left, bottom_right: run.bottom_right,
					reference: grid.cell(run.start, row).top_left(), backdrop: run.backdrop,
					curves_top_left: curves_min, curves_bottom_right: curves_max}
				b.runs[run_index].tile = tiles.len - 1
			}
		}
		// Move the two unique Vec-equivalent workspaces instead of aliasing them.
		previous := b.above
		b.above = b.runs
		b.runs = previous
	}
	return tiles, curves
}

fn ordered_bits(x f32) u32 {
	bits := math.f32_bits(x)
	return if bits >> 31 == 1 { ~bits } else { bits | (u32(1) << 31) }
}

struct Run {
	start int
	backdrop int
	list IndexRange
mut:
	end int
	top_left Point
	bottom_right Point
	tile int
}

fn (run &Run) shades_like(other &Run, keys &[]u64) bool {
	if run.backdrop != other.backdrop { return false }
	valid_a := run.list.start >= 0 && run.list.end >= run.list.start && run.list.end <= keys.len
	valid_b := other.list.start >= 0 && other.list.end >= other.list.start && other.list.end <= keys.len
	if !valid_a || !valid_b { return valid_a == valid_b }
	if run.list.end - run.list.start != other.list.end - other.list.start { return false }
	for index in 0 .. run.list.end - run.list.start {
		if keys[run.list.start + index] != keys[other.list.start + index] { return false }
	}
	return true
}

fn extend_quad(mut top_left Point, mut bottom_right Point, run &Run) {
	top_left.x = fast_min(top_left.x, run.top_left.x)
	top_left.y = fast_min(top_left.y, run.top_left.y)
	bottom_right.x = fast_max(bottom_right.x, run.bottom_right.x)
	bottom_right.y = fast_max(bottom_right.y, run.bottom_right.y)
}

struct Listed['a] {
	keys &'a []u64
	input &'a []PathCurve
	end int
mut:
	cursor int
}

fn listed['a](keys &'a []u64, input &'a []PathCurve, list IndexRange) Listed['a] {
	valid := list.start >= 0 && list.end >= list.start && list.end <= keys.len
	return Listed['a]{keys: keys, input: input, cursor: if valid { list.start } else { 0 }, end: if valid { list.end } else { 0 }}
}

fn (mut iter Listed['a]) next['a]() ?&'a PathCurve {
	for iter.cursor < iter.end {
		index := u32((*iter.keys)[iter.cursor])
		iter.cursor++
		if u64(index) < u64(iter.input.len) { return &(*iter.input)[int(index)] }
	}
	return none
}

struct Grid { left f32 top f32 cell_size f32 columns int rows int }

fn grid_covering(min Point, max Point, curves int, length f32) ?Grid {
	left := f32(math.floor(min.x - margin))
	top := f32(math.floor(min.y - margin))
	size := Point{max.x + margin - left, max.y + margin - top}
	if !math.is_finite(size.x) || !math.is_finite(size.y) { return none }
	width := cell_size(f32(curves), length, size)
	return Grid{left, top, width, int(size.x / width) + 1, int(size.y / width) + 1}
}

fn (g &Grid) column_of(x f32) int { return int(fast_clamp((x - g.left) / g.cell_size, 0, f32(g.columns - 1))) }
fn (g &Grid) row_of(y f32) int { return int(fast_clamp((y - g.top) / g.cell_size, 0, f32(g.rows - 1))) }
fn (g &Grid) x(column int) f32 { return g.left + f32(column) * g.cell_size }
fn (g &Grid) y(row int) f32 { return g.top + f32(row) * g.cell_size }
fn (g &Grid) cell(column int, row int) Cell { return Cell{g.x(column), g.y(row), g.x(column + 1), g.y(row + 1)} }

struct Cell { left f32 top f32 right f32 bottom f32 }
fn (cell Cell) top_left() Point { return Point{cell.left, cell.top} }
fn (cell Cell) bottom_right() Point { return Point{cell.right, cell.bottom} }

struct Measure {
	cell Cell
	backdrop int
mut:
	min Point
	max Point
	right_winding int
	bottom_winding int
}

fn new_measure(cell Cell, backdrop int) Measure {
	return Measure{cell: cell, backdrop: backdrop,
		min: Point{f32(math.inf(1)), f32(math.inf(1))}, max: Point{f32(math.inf(-1)), f32(math.inf(-1))},
		right_winding: backdrop, bottom_winding: backdrop}
}

fn (mut m Measure) add(curve &PathCurve) {
	m.min.x = fast_min(m.min.x, curve.min_x()); m.max.x = fast_max(m.max.x, curve.max_x())
	m.min.y = fast_min(m.min.y, curve.p0.y); m.max.y = fast_max(m.max.y, curve.p1.y)
	if curve.crosses(m.cell.top) { m.right_winding += curve.step() }
	for end in curve.endpoints() {
		if end.point.x <= m.cell.left && end.point.y > m.cell.top { m.bottom_winding -= end.step }
	}
}

fn (m &Measure) quad(even_odd bool) ?Quad {
	unfilled := !fills(m.backdrop, even_odd)
	left := if unfilled { fast_clamp(m.min.x - margin, m.cell.left, m.cell.right) } else { m.cell.left }
	top := if unfilled { fast_clamp(m.min.y - margin, m.cell.top, m.cell.bottom) } else { m.cell.top }
	right := if fills(m.right_winding, even_odd) { m.cell.right } else { fast_clamp(m.max.x + margin, m.cell.left, m.cell.right) }
	bottom := if fills(m.bottom_winding, even_odd) { m.cell.bottom } else { fast_clamp(m.max.y + margin, m.cell.top, m.cell.bottom) }
	if left < right && top < bottom { return Quad{Point{left, top}, Point{right, bottom}} }
	return none
}

fn (c &PathCurve) scaled(scale f32) PathCurve {
	return PathCurve{p0: Point{c.p0.x * scale, c.p0.y * scale}, p1: Point{c.p1.x * scale, c.p1.y * scale},
		a: Point{c.a.x * scale, c.a.y * scale}, b: Point{c.b.x * scale, c.b.y * scale}, sign: c.sign}
}
fn (c &PathCurve) min_x() f32 { return fast_min(c.p0.x, c.p1.x) }
fn (c &PathCurve) max_x() f32 { return fast_max(c.p0.x, c.p1.x) }
fn (c &PathCurve) step() int { return if c.sign < 0 { -1 } else { 1 } }
fn (c &PathCurve) crosses(y f32) bool { return c.p0.y <= y && y < c.p1.y }
struct Endpoint { point Point step int }
fn (c &PathCurve) endpoints() [2]Endpoint { return [Endpoint{c.p0, c.step()}, Endpoint{c.p1, -c.step()}]! }

fn (c &PathCurve) x_range(top f32, bottom f32) (f32, f32) {
	low := fast_max(top, c.p0.y); high := fast_min(bottom, c.p1.y)
	x_top := if low <= c.p0.y { c.p0.x } else { c.x_at_y(low) }
	x_bottom := if high >= c.p1.y { c.p1.x } else { c.x_at_y(high) }
	return fast_max(fast_min(x_top, x_bottom), c.min_x()), fast_min(fast_max(x_top, x_bottom), c.max_x())
}

fn (c &PathCurve) x_at_y(y f32) f32 {
	if c.a.y == 0 {
		if c.b.y == 0 { return c.p0.x }
		t := fast_clamp((y - c.p0.y) / c.b.y, 0, 1)
		return (c.a.x * t + c.b.x) * t + c.p0.x
	}
	t := monotone_quadratic_root(c.a.y, c.b.y, c.p0.y - y, 1)
	return (c.a.x * t + c.b.x) * t + c.p0.x
}

fn monotone_quadratic_root(a f32, b f32, c f32, direction f32) f32 {
	discriminant := fast_max(b * b - 4 * a * c, 0)
	denominator := b + direction * f32(math.sqrt(discriminant))
	if denominator == 0 { return 0 }
	return fast_clamp(-2 * c / denominator, 0, 1)
}
