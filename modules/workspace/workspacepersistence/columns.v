// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

import encoding.hex
import math
import time

// Rust: persistence.rs:64
pub fn parse_timestamp(text string) UtcTimestamp {
	parsed := time.parse_format(text, 'YYYY-MM-DD HH:mm:ss') or { return utc_now() }
	// chrono rejects trailing characters and normalized invalid calendar dates.
	if parsed.custom_format('YYYY-MM-DD HH:mm:ss') != text { return utc_now() }
	return UtcTimestamp{ seconds: parsed.unix(), nanoseconds: u32(parsed.nanosecond) }
}

// Rust: persistence.rs:82
pub fn (axis SerializedAxis) bind(mut statement Statement, start_index int) !int {
	return statement.bind(sql_text(if axis.value == .horizontal { 'Horizontal' } else { 'Vertical' }), start_index)!
}

// Rust: persistence.rs:96
pub fn serialized_axis_column(row &SqlRow, start_index int) !(SerializedAxis, int) {
	text := row.text(start_index)!
	axis := match text {
		'Horizontal' { Axis.horizontal }
		'Vertical' { Axis.vertical }
		else { return error('Stored serialized item kind is incorrect') }
	}
	return SerializedAxis{ value: axis }, start_index + 1
}

// Rust: persistence.rs:117
pub fn serialized_window_bounds_column_count() int { return 5 }

// Rust: persistence.rs:123
pub fn (value SerializedWindowBounds) bind(mut statement Statement, start_index int) !int {
	state := match value.value.state {
		.windowed { 'Windowed' }
		.maximized { 'Maximized' }
		.fullscreen { 'FullScreen' }
	}
	mut next := statement.bind(sql_text(state), start_index)!
	for pixel in [value.value.bounds.x, value.value.bounds.y, value.value.bounds.width,
		value.value.bounds.height] {
		next = SerializedPixels{ value: pixel }.bind(mut statement, next)!
	}
	return next
}

// Rust: persistence.rs:166
pub fn serialized_window_bounds_column(row &SqlRow, start_index int) !(SerializedWindowBounds, int) {
	state_text := row.text(start_index)!
	state := match state_text {
		'Windowed', 'Fixed' { WindowState.windowed }
		'Maximized' { WindowState.maximized }
		'FullScreen' { WindowState.fullscreen }
		else { return error('Window State did not have a valid string') }
	}
	value := WindowBounds{
		state:  state
		bounds: Bounds{
			x:      f32(i32(row.integer(start_index + 1)!))
			y:      f32(i32(row.integer(start_index + 2)!))
			width:  f32(i32(row.integer(start_index + 3)!))
			height: f32(i32(row.integer(start_index + 4)!))
		}
	}
	return SerializedWindowBounds{ value: value }, start_index + 5
}

fn rust_round_i32(value f32) i32 {
	if math.is_nan(f64(value)) { return 0 }
	value64 := math.round(f64(value))
	if value64 >= 2147483647.0 { return i32(2147483647) }
	if value64 <= -2147483648.0 { return i32(-2147483647 - 1) }
	return i32(value64)
}

// Rust: persistence.rs:234
pub fn window_bounds_to_json(bounds WindowBounds) WindowBoundsJson {
	return WindowBoundsJson{
		state:  bounds.state
		x:      rust_round_i32(bounds.bounds.x)
		y:      rust_round_i32(bounds.bounds.y)
		width:  rust_round_i32(bounds.bounds.width)
		height: rust_round_i32(bounds.bounds.height)
	}
}

// Rust: persistence.rs:271
pub fn window_bounds_from_json(bounds WindowBoundsJson) WindowBounds {
	return WindowBounds{ state: bounds.state, bounds: Bounds{ x: f32(bounds.x), y: f32(bounds.y), width: f32(bounds.width), height: f32(bounds.height) } }
}

// Rust: persistence.rs:401
pub fn bookmark_column_count() int { return 2 }

// Rust: persistence.rs:408
pub fn (bookmark Bookmark) bind(mut statement Statement, start_index int) !int {
	next := statement.bind(sql_int(i64(bookmark.row)), start_index)!
	return statement.bind(sql_text(bookmark.label), next)!
}

// Rust: persistence.rs:419
pub fn bookmark_column(row &SqlRow, start_index int) !(Bookmark, int) {
	position := row.integer(start_index) or { return error('Failed to read bookmark at index ${start_index}: ${err.msg()}') }
	label := row.text(start_index + 1)!
	return Bookmark{ row: u32(position), label: label }, start_index + 2
}

// Rust: persistence.rs:444
pub fn breakpoint_state_from(state BreakpointState) BreakpointStateWrapper {
	return BreakpointStateWrapper{ value: state }
}

// Rust: persistence.rs:450
pub fn breakpoint_state_column_count() int { return 1 }

// Rust: persistence.rs:456
pub fn (state BreakpointStateWrapper) bind(mut statement Statement, start_index int) !int {
	return statement.bind(sql_int(if state.value == .enabled { i64(0) } else { i64(1) }), start_index)!
}

// Rust: persistence.rs:462
pub fn breakpoint_state_column(row &SqlRow, start_index int) !(BreakpointStateWrapper, int) {
	state := i32(row.integer(start_index)!)
	return match state {
		0 { BreakpointStateWrapper{ value: .enabled }, start_index + 1 }
		1 { BreakpointStateWrapper{ value: .disabled }, start_index + 1 }
		else { return error('Invalid BreakpointState discriminant ${state}') }
	}
}

// Rust: persistence.rs:474
pub fn breakpoint_column_count() int { return 4 + breakpoint_state_column_count() }

// Rust: persistence.rs:481
pub fn (breakpoint Breakpoint) bind(mut statement Statement, start_index int) !int {
	mut next := statement.bind(sql_int(i64(breakpoint.position)), start_index)!
	next = statement.bind(sql_optional_text(breakpoint.message), next)!
	next = statement.bind(sql_optional_text(breakpoint.condition), next)!
	next = statement.bind(sql_optional_text(breakpoint.hit_condition), next)!
	return BreakpointStateWrapper{ value: breakpoint.state }.bind(mut statement, next)!
}

// Rust: persistence.rs:498
pub fn breakpoint_column(row &SqlRow, start_index int) !(Breakpoint, int) {
	position := row.integer(start_index) or { return error('Failed to read BreakPoint at index ${start_index}: ${err.msg()}') }
	message := row.optional_text(start_index + 1)!.value
	condition := row.optional_text(start_index + 2)!.value
	hit_condition := row.optional_text(start_index + 3)!.value
	state, next := breakpoint_state_column(row, start_index + 4)!
	return Breakpoint{ position: u32(position), message: message, condition: condition, hit_condition: hit_condition, state: state.value }, next
}

// Rust: persistence.rs:526
pub fn (pixel SerializedPixels) bind(mut statement Statement, start_index int) !int {
	// gpui::Pixels -> u32 uses Rust's saturating float-to-int conversion; the
	// following cast to i32 preserves the low 32 bits, including values > i32::MAX.
	mut integer := u32(0)
	if !math.is_nan(f64(pixel.value)) && pixel.value > 0 {
		integer = if f64(pixel.value) >= 4294967295.0 { u32(4294967295) } else { u32(pixel.value) }
	}
	return statement.bind(sql_int(i64(i32(integer))), start_index)!
}

// Rust: persistence.rs:539
pub fn path_list_column_count() int { return 2 }

// Rust: persistence.rs:545
pub fn path_list_column(row &SqlRow, start_index int) !(PathListColumns, int) {
	paths := row.text(start_index)!
	order := row.text(start_index + 1)!
	return PathListColumns{ value: SerializedPathList{ paths: paths, order: order } }, start_index + 2
}

fn optional_path_list_column(row &SqlRow, start_index int) !OptionalValue[PathList] {
	value := row.value(start_index)!
	if value is SqlNull { return OptionalValue[PathList]{} }
	columns, _ := path_list_column(row, start_index)!
	return OptionalValue[PathList]{ value: deserialize_path_list(columns.value) }
}

fn optional_window_bounds_column(row &SqlRow, start_index int) !OptionalValue[SerializedWindowBounds] {
	value := row.value(start_index)!
	if value is SqlNull { return OptionalValue[SerializedWindowBounds]{} }
	bounds, _ := serialized_window_bounds_column(row, start_index)!
	return OptionalValue[SerializedWindowBounds]{ value: bounds }
}

fn dock_column(row &SqlRow, start_index int) !DockData {
	visible := row.optional_bool(start_index)!.value or { false }
	active := row.optional_text(start_index + 1)!.value
	zoom := row.optional_bool(start_index + 2)!.value or { false }
	return DockData{ visible: visible, active_panel: active, zoom: zoom }
}

fn docks_column(row &SqlRow, start_index int) !DockStructure {
	return DockStructure{ left: dock_column(row, start_index)!, right: dock_column(row, start_index + 3)!, bottom: dock_column(row, start_index + 6)! }
}

fn docks_bindings(docks DockStructure) []SqlValue {
	mut result := []SqlValue{}
	for dock in [docks.left, docks.right, docks.bottom] {
		result << [sql_bool(dock.visible), sql_optional_text(dock.active_panel), sql_bool(dock.zoom)]
	}
	return result
}

pub fn parse_uuid(value string) !string {
	mut compact := value
	if value.len == 36 {
		if value[8] != `-` || value[13] != `-` || value[18] != `-` || value[23] != `-` {
			return error('Invalid UUID')
		}
		compact = value.replace('-', '')
	} else if value.len != 32 {
		return error('Invalid UUID')
	}
	decoded := hex.decode(compact.clone())!
	if decoded.len != 16 { return error('Invalid UUID') }
	canonical := compact.to_lower()
	return '${canonical[..8]}-${canonical[8..12]}-${canonical[12..16]}-${canonical[16..20]}-${canonical[20..]}'
}

fn uuid_binding(value string) !SqlValue {
	canonical := parse_uuid(value)!
	return SqlValue(hex.decode(canonical.replace('-', ''))!)
}

fn uuid_column(row &SqlRow, index int) !OptionalValue[string] {
	value := row.value(index)!
	if value is SqlNull { return OptionalValue[string]{} }
	if value is []u8 {
		if value.len != 16 { return error('Invalid UUID blob length') }
		return OptionalValue[string]{ value: parse_uuid(hex.encode(value))! }
	}
	return error('SQLite UUID column ${index} is not a blob')
}

fn utc_now() UtcTimestamp {
	value := time.utc()
	return UtcTimestamp{ seconds: value.unix(), nanoseconds: u32(value.nanosecond) }
}
