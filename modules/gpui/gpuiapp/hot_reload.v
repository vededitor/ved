// SPDX-License-Identifier: Apache-2.0
module gpuiapp

import modules.gpui.gpuihotreload

// The platform polls app.hot_reload on readiness and calls this between renders.
pub fn (mut app App) apply_hot_reload(mut host gpuihotreload.Host) bool {
	if !app.hot_reload.apply_next(mut host) {
		return false
	}
	app.refresh_windows()
	return true
}
