module mermaidaccentcolors

import math
import strconv

pub struct NodeRect implements Owned {
pub:
	cx         f64
	cy         f64
	accent_idx int
pub mut:
	half_height f64
}

pub struct NodeTracker {
mut:
	rects    []NodeRect
	building []NodeRect
}

pub fn (mut tracker NodeTracker) start_node(cx f64, cy f64, half_height f64, accent_idx int) {
	tracker.building.clear()
	tracker.building << NodeRect{ cx: cx, cy: cy, half_height: half_height, accent_idx: accent_idx }
}

pub fn (mut tracker NodeTracker) maybe_finish_node() {
	if tracker.building.len > 0 { tracker.rects << tracker.building.pop() }
}

pub fn (mut tracker NodeTracker) update_half_height(element &Element) {
	if tracker.building.len > 0 {
		if height := parse_path_half_height(element) {
			if height > tracker.building[0].half_height { tracker.building[0].half_height = height }
		}
	}
}

pub fn (tracker &NodeTracker) lookup_accent(element &Element) ?int {
	return lookup_position_accent(&tracker.rects, element)
}

pub struct Translation {
pub:
	x f64
	y f64
}

pub fn parse_translate(element &Element) ?Translation {
	attr := element.attribute('transform') or { return none }
	if !attr.present { return none }
	value := normalize_attribute(&attr.raw) or { return none }
	if !value.starts_with('translate(') || !value.ends_with(')') { return none }
	inner := value[10..value.len - 1]
	comma := inner.index(',') or { return none }
	x_text := inner[..comma].trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
	y_text := inner[comma + 1..].trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
	x := strict_float(&x_text) or { return none }
	y := strict_float(&y_text) or { return none }
	return Translation{ x: x, y: y }
}

pub fn parse_path_half_height(element &Element) ?f64 {
	attr := element.attribute('d') or { return none }
	if !attr.present { return none }
	value := normalize_attribute(&attr.raw) or { return none }
	if !value.starts_with('M') { return none }
	rest := value[1..].trim_left(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
	// The path data starts with `M x,y ...`; the y coordinate is the second
	// whitespace/comma-separated token.
	tokens := rest.replace(',', ' ').split(' ').filter(it.len > 0)
	if tokens.len < 2 { return none }
	y := strict_float(&tokens[1]) or { return none }
	return math.abs(y)
}

// These arrays are basically just optimized versions of `format!("zed-accent-{i}")`
const accent_classes = ['zed-accent-0', 'zed-accent-1', 'zed-accent-2', 'zed-accent-3', 'zed-accent-4',
	'zed-accent-5', 'zed-accent-6', 'zed-accent-7']!
const chart_color_classes = ['zed-chart-0', 'zed-chart-1', 'zed-chart-2', 'zed-chart-3', 'zed-chart-4',
	'zed-chart-5', 'zed-chart-6', 'zed-chart-7']!

pub fn accent_class_name(index int) string { return accent_classes[index % accent_classes.len] }

pub fn chart_color_class_name(index int) string {
	return chart_color_classes[index % chart_color_classes.len]
}

pub struct AccentStackEntry implements Copy {
	/// The accent inherited by nested text, even when the group has no layout geometry.
	accent ?int
	/// Whether this group called `NodeTracker::start_node` and must be finished later.
	tracks bool
}

pub fn no_accent() AccentStackEntry { return AccentStackEntry{} }

pub fn accent(accent_idx int, tracks_node bool) AccentStackEntry {
	return AccentStackEntry{ accent: accent_idx, tracks: tracks_node }
}

pub fn (entry AccentStackEntry) tracks_node() bool { return entry.tracks }

pub fn (entry AccentStackEntry) accent_idx() ?int { return entry.accent }

pub fn current_stack_accent(stack &[]AccentStackEntry) ?int {
	for index := stack.len - 1; index >= 0; index-- {
		if value := stack[index].accent_idx() { return value }
	}
	return none
}

// merman's fallback overlay groups intentionally preserve source classes such
// as `node` and `section-*` so host CSS can style fallback text. They are not
// layout nodes though, so accent tracking must not count them as new nodes.
pub fn is_foreign_object_fallback_group(element &Element) !bool {
	attr := element.attribute('data-merman-foreignobject')!
	return attr.present && attr.raw == 'fallback'
}

fn float_attribute(element &Element, name string) ?f64 {
	attr := element.attribute(name) or { return none }
	if !attr.present { return none }
	value := normalize_attribute(&attr.raw) or { return none }
	return strict_float(&value)
}

pub fn lookup_position_accent(rects &[]NodeRect, element &Element) ?int {
	x := float_attribute(element, 'x') or { return none }
	y := float_attribute(element, 'y') or { return none }
	for index in 0 .. rects.len {
		in_y := math.abs(y - rects[index].cy) <= rects[index].half_height + 5.0
		in_x := math.abs(x - rects[index].cx) <= rects[index].half_height * 2.0
		if in_x && in_y { return rects[index].accent_idx }
	}
	return none
}

// Rust f64 parsing rejects digit separators, but permits decimal overflow and
// signed NaN. V's generic parser has different defaults for those cases.
fn strict_float(value &string) ?f64 {
	if value.contains('_') { return none }
	lowered := value.to_lower()
	if lowered == '+nan' { return math.nan() }
	if lowered == '-nan' { return -math.nan() }
	return strconv.atof64(*value, allow_overflow: true) or { none }
}
