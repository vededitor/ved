// SPDX-License-Identifier: GPL-3.0-or-later
module uiupdatebutton

import modules.gpui.gpuicolor
import modules.ui.uicircularprogress

fn (color Rgba) hsla() gpuicolor.Hsla {
	return gpuicolor.hsla_from_rgba(gpuicolor.Rgba{color.r, color.g, color.b, color.a})
}

pub fn (icon IconView) progress_canvas() ?uicircularprogress.Canvas {
	value := icon.circular_progress?
	theme := uicircularprogress.Theme{ border_variant: icon.background.hsla(), info: icon.foreground.hsla() }
	return uicircularprogress.new(value, 1, icon.box_size, theme).stroke_width(icon.stroke_width).radius(icon.radius).render()
}
