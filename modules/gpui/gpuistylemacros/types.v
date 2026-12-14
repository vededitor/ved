module gpuistylemacros

// V has no Rust TokenStream/procedural-macro host. Owned Method values form the
// generated setter IR; v_source emits consuming V builders for a concrete owner.
// Its style field uses this typed GPUI adapter until native style integration.
pub enum Visibility {
	inherited
	public
	crate_visible
	super_visible
	restricted
}

pub struct StyleableMacroInput implements IClone {
pub:
	method_visibility Visibility
	restriction       string
}

pub enum LengthKind {
	px
	rems
	relative
	auto
}

pub struct Length implements Copy {
pub:
	kind  LengthKind
	value f64
}

pub fn (length Length) negated() Length {
	return Length{ kind: length.kind, value: -length.value }
}

pub enum LengthType {
	length
	definite_length
	absolute_length
}

pub struct BoxStylePrefix implements IClone {
pub:
	prefix            string
	auto_allowed      bool
	fields            []string
	doc_string_prefix string
}

pub struct BoxStyleSuffix implements IClone {
pub:
	suffix            string
	length_tokens     Length
	doc_string_suffix string
}

pub struct CornerStylePrefix implements IClone {
pub:
	prefix            string
	fields            []string
	doc_string_prefix string
}

pub struct CornerStyleSuffix implements IClone {
pub:
	suffix            string
	radius_tokens     Length
	doc_string_suffix string
}

pub struct BorderStylePrefix implements IClone {
pub:
	prefix            string
	fields            []string
	doc_string_prefix string
}

pub struct BorderStyleSuffix implements IClone {
pub:
	suffix            string
	width_tokens      Length
	doc_string_suffix string
}

pub enum CursorStyle {
	arrow
	pointing_hand
	i_beam
	closed_hand
	operation_not_allowed
	contextual_menu
	crosshair
	i_beam_cursor_for_vertical_layout
	drag_link
	drag_copy
	open_hand
	resize_left_right
	resize_up_down
	resize_up_right_down_left
	resize_up_left_down_right
	resize_column
	resize_row
	resize_up
	resize_right
	resize_down
	resize_left
}

pub struct Hsla implements Copy {
pub:
	h f64
	s f64
	l f64
	a f64
}

pub struct BoxShadow implements Copy {
pub:
	x             f64
	y             f64
	color         Hsla
	blur_radius   f64
	spread_radius f64
}

pub enum MethodKind {
	predefined_length
	custom_length
	visible
	invisible
	relative
	absolute
	overflow_hidden
	overflow_x_hidden
	overflow_y_hidden
	cursor
	cursor_preset
	border_color
	shadow
	shadow_preset
}

pub struct Method implements IClone, Drop {
pub mut:
	name        string
	visibility  Visibility
	kind        MethodKind
	fields      []string
	length      Length
	length_type LengthType
	cursor      CursorStyle
	shadows     []BoxShadow
	doc_string  string
}

// Typed placeholder for native GPUI refinement storage. Each present map entry
// corresponds to Some(value); absence corresponds to None. Scalar style fields
// retain their presence separately, including an explicitly empty shadow list.
pub struct Style implements IClone {
pub mut:
	lengths        map[string]Length
	visibility     ?bool
	absolute       ?bool
	overflow_x     ?bool
	overflow_y     ?bool
	cursor         ?CursorStyle
	border_color   ?Hsla
	box_shadow     []BoxShadow
	box_shadow_set bool
}

pub struct SetterValue implements IClone {
pub:
	length  Length
	cursor  CursorStyle
	color   Hsla
	shadows []BoxShadow
}

// Source custom setters clone the argument for every field except the last.
// Lengths are scalar in V, so their copies retain the same value semantics.
// The shadow vector is moved into the refinement, just as Vec<BoxShadow> is.
pub fn (method &Method) apply(mut style Style, value SetterValue) ! {
	match method.kind {
		.predefined_length, .custom_length {
			length := if method.kind == .predefined_length { method.length } else { value.length }
			if method.kind == .custom_length {
				if method.length_type != .length && length.kind == .auto {
					return error('auto is not a definite length')
				}
				if method.length_type == .absolute_length && length.kind == .relative {
					return error('relative is not an absolute length')
				}
			}
			for field in method.fields { style.lengths[field] = length }
		}
		.visible { style.visibility = true }
		.invisible { style.visibility = false }
		.relative { style.absolute = false }
		.absolute { style.absolute = true }
		.overflow_hidden {
			style.overflow_x = true
			style.overflow_y = true
		}
		.overflow_x_hidden { style.overflow_x = true }
		.overflow_y_hidden { style.overflow_y = true }
		.cursor { style.cursor = value.cursor }
		.cursor_preset { style.cursor = method.cursor }
		.border_color { style.border_color = value.color }
		.shadow {
			style.box_shadow = value.shadows
			style.box_shadow_set = true
		}
		.shadow_preset {
			style.box_shadow = method.shadows.clone()
			style.box_shadow_set = true
		}
	}
}

// A borrowed view is tied to the method owner. Emitters borrow it while creating
// fresh source storage; no returned string aliases these fields.
pub fn (method &'a Method) field_names['a]() &'a []string { return &method.fields }

@[markused]
pub fn (mut method Method) drop() {
 method.name = ''
 method.fields = []string{}
 method.shadows = []BoxShadow{}
 method.doc_string = ''
}
