module pickershape

// Expansion of relative_size! for both axes. Scalar measurements remain copyable.
pub struct RelativeWidth {
pub:
	viewport_fraction f32
	rems              f32
}

pub const relative_width_full = RelativeWidth{ viewport_fraction: 1 }

pub fn relative_width_from_rems(value f32) RelativeWidth { return relative_width_rems(value) }

pub fn relative_width_viewport(fraction f32) RelativeWidth {
	assert fraction >= 0 && fraction <= 1
	return RelativeWidth{ viewport_fraction: clamp_value(fraction, 0, 1) }
}

pub fn relative_width_rems(value f32) RelativeWidth { return RelativeWidth{ rems: value } }

pub fn (size RelativeWidth) as_pixels(window &Window) f32 {
	return size.viewport_fraction * window.viewport_width + size.rems * window.rem_size
}

pub fn relative_width_from_pixels(pixels f32, window &Window) RelativeWidth {
	return RelativeWidth{ viewport_fraction: pixels / window.viewport_width }
}

pub fn (size RelativeWidth) as_rems() ?f32 {
	if size.viewport_fraction == 0 { return size.rems }
	return none
}

pub fn (size RelativeWidth) as_viewport_fraction(window &Window) ViewportFraction {
	return ViewportFraction{ value: size.viewport_fraction + size.rems * window.rem_size / window.viewport_width }
}

pub fn (size RelativeWidth) add(rhs RelativeWidth) RelativeWidth {
	return RelativeWidth{ viewport_fraction: size.viewport_fraction + rhs.viewport_fraction, rems: size.rems + rhs.rems }
}

pub fn (size RelativeWidth) sub(rhs RelativeWidth) RelativeWidth {
	return RelativeWidth{ viewport_fraction: size.viewport_fraction - rhs.viewport_fraction, rems: size.rems - rhs.rems }
}

pub fn (size RelativeWidth) sub_rems(rhs f32) RelativeWidth {
	return RelativeWidth{ viewport_fraction: size.viewport_fraction, rems: size.rems - rhs }
}

pub fn (size RelativeWidth) div(rhs f32) RelativeWidth {
	return RelativeWidth{ viewport_fraction: size.viewport_fraction / rhs, rems: size.rems / rhs }
}

pub fn (size RelativeWidth) mul(rhs f32) RelativeWidth {
	return RelativeWidth{ viewport_fraction: size.viewport_fraction * rhs, rems: size.rems * rhs }
}

pub struct RelativeHeight {
pub:
	viewport_fraction f32
	rems              f32
}

pub const relative_height_full = RelativeHeight{ viewport_fraction: 1 }

pub fn relative_height_from_rems(value f32) RelativeHeight { return relative_height_rems(value) }

pub fn relative_height_viewport(fraction f32) RelativeHeight {
	assert fraction >= 0 && fraction <= 1
	return RelativeHeight{ viewport_fraction: clamp_value(fraction, 0, 1) }
}

pub fn relative_height_rems(value f32) RelativeHeight { return RelativeHeight{ rems: value } }

pub fn (size RelativeHeight) as_pixels(window &Window) f32 {
	return size.viewport_fraction * window.viewport_height + size.rems * window.rem_size
}

pub fn relative_height_from_pixels(pixels f32, window &Window) RelativeHeight {
	return RelativeHeight{ viewport_fraction: pixels / window.viewport_height }
}

pub fn (size RelativeHeight) as_rems() ?f32 {
	if size.viewport_fraction == 0 { return size.rems }
	return none
}

pub fn (size RelativeHeight) as_viewport_fraction(window &Window) ViewportFraction {
	return ViewportFraction{ value: size.viewport_fraction + size.rems * window.rem_size / window.viewport_height }
}

pub fn (size RelativeHeight) add(rhs RelativeHeight) RelativeHeight {
	return RelativeHeight{ viewport_fraction: size.viewport_fraction + rhs.viewport_fraction, rems: size.rems + rhs.rems }
}

pub fn (size RelativeHeight) sub(rhs RelativeHeight) RelativeHeight {
	return RelativeHeight{ viewport_fraction: size.viewport_fraction - rhs.viewport_fraction, rems: size.rems - rhs.rems }
}

pub fn (size RelativeHeight) sub_rems(rhs f32) RelativeHeight {
	return RelativeHeight{ viewport_fraction: size.viewport_fraction, rems: size.rems - rhs }
}

pub fn (size RelativeHeight) div(rhs f32) RelativeHeight {
	return RelativeHeight{ viewport_fraction: size.viewport_fraction / rhs, rems: size.rems / rhs }
}

pub fn (size RelativeHeight) mul(rhs f32) RelativeHeight {
	return RelativeHeight{ viewport_fraction: size.viewport_fraction * rhs, rems: size.rems * rhs }
}
