// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn example_summary() string {
	refresh := mode_refresh_rate(ModeInfo{ dot_clock: 148_500_000, htotal: 2200, vtotal: 1125 })
	scale := get_dpi_factor(3840, 2160, 508, 285)
	shifted := make_scroll_wheel_event(Point{}, Point{ x: 2, y: 3 }, Modifiers{ shift: true })
	return 'X11 ownership port: refresh ' + refresh.str() + 'us; scale ' + scale.str() + '; shift-scroll ' + shifted.delta.x.str() + ',' + shifted.delta.y.str()
}
