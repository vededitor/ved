// SPDX-License-Identifier: Apache-2.0
module main

import modules.gpui.gpuiplatform

fn main() {
	layout_text := 'close:minimize,maximize'
	layout := gpuiplatform.parse_button_layout(&layout_text) or { panic(err) }
	item := gpuiplatform.clipboard_string_with_metadata('Zed in V', '{"language":"V"}')
	text := gpuiplatform.clipboard_text(&item) or { '' }
	metadata := gpuiplatform.copy_clipboard_metadata(&item) or { panic('metadata') }
	system := gpuiplatform.NoopTextSystem{}
	runs := []gpuiplatform.FontRun{}
	line := system.layout_line(&text, 14, &runs)
	interval := gpuiplatform.refresh_interval_from_hz(120) or { panic('refresh') }
	println('GPUI platform: ${text}; titlebar close=${layout.left[0].button == .close}; width=${line.width}; refresh=${interval.seconds}s ${interval.nanoseconds}ns')
	println('Metadata: ${metadata}')
}
