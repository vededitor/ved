// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

pub enum WindowVisibility {
	visible
	hidden
}

pub enum ActivationPolicy {
	regular
	accessory
}

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}

pub enum ResizeEdge {
	top
	top_right
	right
	bottom_right
	bottom
	bottom_left
	left
	top_left
}

pub enum WindowDecorations {
	server
	client
}

pub enum WindowButton {
	minimize
	maximize
	close
}

pub enum FrameRequestSource {
	native_callback
	local_schedule
}

pub enum AppLifecyclePhase {
	active
	inactive
	background
	foreground
	disconnected
}

pub enum TextInputStateChange {
	focus_gained
	focus_lost
	selection_changed
	content_changed
}

pub enum Autocapitalize {
	none
	words
	sentences
	characters
}

pub enum TextInputAction {
	unspecified
	enter
	done
	go
	next
	previous
	search
	send
}

pub enum WindowAppearance {
	light
	vibrant_light
	dark
	vibrant_dark
}

pub enum WindowBackgroundAppearance {
	opaque
	transparent
	blurred
	mica_backdrop
	mica_alt_backdrop
}

pub enum TextRenderingMode {
	platform_default
	subpixel
	grayscale
}

pub enum PromptLevel {
	info
	warning
	critical
}

pub enum CursorStyle {
	arrow
	i_beam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left
	resize_right
	resize_left_right
	resize_up
	resize_down
	resize_up_down
	resize_up_left_down_right
	resize_up_right_down_left
	resize_column
	resize_row
	i_beam_cursor_for_vertical_layout
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub enum ImageFormat {
	png
	jpeg
	webp
	gif
	svg
	bmp
	tiff
	ico
	pnm
}

pub enum AtlasTextureKind {
	monochrome = 0
	polychrome = 1
	subpixel   = 2
}

pub enum TasksIncluded {
	only_completed
	completed_and_running
}
