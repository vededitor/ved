// Zed crates/ui/src/styles/elevation.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uielevation

import modules.gpui.gpuicolor

// Today, elevation is primarily used to add shadows to elements, and set the correct background for elements like buttons.
//
// Elevation can be thought of as the physical closeness of an element to the
// user. Elements with lower elevations are physically further away on the
// z-axis and appear to be underneath elements with higher elevations.
//
// In the future, a more complete approach to elevation may be added.
pub enum ElevationIndex {
	// On the layer of the app background. This is under panels, panes, and
	// other surfaces.
	background
	// The primary surface – Contains panels, panes, containers, etc.
	surface
	// The same elevation as the primary surface, but used for the editable areas, like buffers
	editor_surface
	// A surface that is elevated above the primary surface. but below washes, models, and dragged elements.
	elevated_surface
	// A surface above the ElevatedSurface that is used for dialogs, alerts, modals, etc.
	modal_surface
}

// Value-only V UI style adapter; the rendering host consumes the shadow list.
pub struct BoxShadow {
pub:
	x f32
	y f32
	color gpuicolor.Hsla
	blur_radius f32
}

pub struct ThemeColors {
pub:
	background gpuicolor.Hsla
	surface_background gpuicolor.Hsla
	editor_background gpuicolor.Hsla
	elevated_surface_background gpuicolor.Hsla
}

pub struct ActiveTheme {
pub:
	is_light bool
	colors ThemeColors
}

pub fn (index ElevationIndex) str() string {
	return match index {
		.background { 'Background' }
		.surface { 'Surface' }
		.editor_surface { 'Editor Surface' }
		.elevated_surface { 'Elevated Surface' }
		.modal_surface { 'Modal Surface' }
	}
}

fn black_shadow(y f32, alpha f32, blur f32) BoxShadow {
	return BoxShadow{y: y, color: gpuicolor.Hsla{a: alpha}, blur_radius: blur}
}

// Returns an appropriate shadow for the given elevation index.
pub fn (index ElevationIndex) shadow(theme &ActiveTheme) []BoxShadow {
	return match index {
		.elevated_surface {
			[black_shadow(2, 0.12, 3), black_shadow(1, if theme.is_light { f32(0.03) } else { f32(0.06) }, 0)]
		}
		.modal_surface {
			[
				black_shadow(2, if theme.is_light { f32(0.06) } else { f32(0.12) }, 3),
				black_shadow(3, if theme.is_light { f32(0.06) } else { f32(0.08) }, 6),
				black_shadow(6, 0.04, 12),
				black_shadow(1, if theme.is_light { f32(0.04) } else { f32(0.12) }, 0),
			]
		}
		else { []BoxShadow{} }
	}
}

// Returns the background color for the given elevation index.
pub fn (index ElevationIndex) bg(theme &ActiveTheme) gpuicolor.Hsla {
	return match index {
		.background { theme.colors.background }
		.surface { theme.colors.surface_background }
		.editor_surface { theme.colors.editor_background }
		.elevated_surface, .modal_surface { theme.colors.elevated_surface_background }
	}
}

// Returns a color that is appropriate a filled element on this elevation
pub fn (index ElevationIndex) on_elevation_bg(theme &ActiveTheme) gpuicolor.Hsla {
	return match index {
		.background, .editor_surface { theme.colors.surface_background }
		.surface, .elevated_surface, .modal_surface { theme.colors.background }
	}
}

// Attempts to return a darker background color than the current elevation index's background.
// If the current background color is already dark, it will return a lighter color instead.
pub fn (index ElevationIndex) darker_bg(theme &ActiveTheme) gpuicolor.Hsla {
	return match index {
		.background, .editor_surface { theme.colors.surface_background }
		.surface, .elevated_surface, .modal_surface { theme.colors.editor_background }
	}
}
