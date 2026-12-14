// SPDX-License-Identifier: GPL-3.0-or-later
// crates/which_key/src/pending_keystrokes_indicator.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module pendingkeystrokes

import sync.arc

pub const popover_hide_delay_ms = u64(300)

pub struct Resource implements Drop {
pub:
	id     u64
	cancel fn (u64) = ignore_cancel
}

fn ignore_cancel(_ u64) {}

fn (mut resource Resource) drop() { resource.cancel(resource.id) }

pub struct Keystroke implements IClone {
pub:
	key       string
	modifiers u32
}

pub struct PendingBindingRow implements IClone {
pub:
	keystrokes []Keystroke
	action_id  string
	label      string
}

pub struct IndicatorTimeout implements Copy {
pub:
	timeout_duration_ms   u64
	remaining_duration_ms u64
	timeout_paused        bool
}

pub struct PendingInput implements IClone {
pub:
	keystrokes []Keystroke
	timeout    ?IndicatorTimeout
}

pub struct IndicatorRenderState implements IClone {
pub:
	keystrokes               []Keystroke
	pending_input_generation u64
	bindings                 []PendingBindingRow
	timeout                  ?IndicatorTimeout
}

pub struct PopoverState {
pub mut:
	indicator_pointer_over bool
	pointer_over           bool
	visible                bool
	opened_by_keyboard     bool
	hide_task              ?Resource
}

pub fn (popover &PopoverState) is_pointer_over() bool {
	return popover.indicator_pointer_over || popover.pointer_over
}

pub struct Settings implements Copy {
pub:
	show_status_bar              bool = true
	pending_keystrokes_indicator bool = true
	vim_mode                     bool
	helix_mode                   bool
	which_key_enabled            bool
}

pub struct Window implements Copy {
pub:
	id              u64
	viewport_width  f32
	viewport_height f32
	rem_size        f32 = 16
}

pub struct KeystrokeEvent implements IClone {
pub:
	character_input bool
	keystroke       Keystroke
	context_stack   []string
}

/// A status bar item shown while pending input can complete a multi-stroke key binding.
pub struct PendingKeystrokesIndicator {
pub mut:
	state                      []arc.Arc[IndicatorRenderState]
	pending_input_generation   u64
	popover                    PopoverState
	scroll_offset_x            f32
	scroll_offset_y            f32
	scroll_handle              []Resource
	pending_input_subscription ?Resource
	settings_subscription      ?Resource
	observed_enabled           bool
	observed_popover_enabled   bool
}

pub enum CountdownKind {
	absent
	icon
	progress
	animated_progress
}

// Typed GPUI element construction plan. The native renderer consumes it and
// retains its Arc, preserving Rc captures from both source render closures.
pub struct RenderPlan implements Owned {
pub:
	hidden                              bool
	state                               []arc.Arc[IndicatorRenderState]
	wrapper_id                          string = 'pending-keystrokes-indicator-wrapper'
	wrapper_debug_selector              string = 'PENDING_KEYSTROKES_INDICATOR'
	button_id                           string = 'pending-keystrokes-indicator'
	keybinding_size_rem                 f32    = f32(12) / 16
	keybinding_label_style              bool   = true
	countdown                           CountdownKind
	remaining_fraction                  f32
	progress_max                        f32 = 1
	progress_size_px                    f32
	stroke_width_px                     f32
	progress_muted_color                bool   = true
	icon_name                           string = 'CountdownTimer'
	icon_xsmall                         bool   = true
	animation_id                        string = 'pending-keystrokes-countdown'
	animation_generation                u64
	animation_duration_ms               u64
	animation_max_fps                   f32 = 30
	popover_visible                     bool
	popover_id                          string = 'pending-keystrokes-popover'
	popover_debug_selector              string = 'PENDING_KEYSTROKES_POPOVER'
	content_id                          string = 'pending-keystrokes-popover-content'
	max_panel_width                     f32
	max_content_height                  f32
	popover_bottom_right                bool = true
	window_margin_px                    f32  = 8
	popover_padding_bottom_units        f32  = 2
	popover_occludes                    bool = true
	popover_tooltip_padding             f32
	popover_overflow_hidden             bool = true
	deferred_priority                   int  = 1
	anchor_absolute_top_right_zero_size bool = true
	wrapper_relative                    bool = true
	hover_input_modality_independent    bool = true
}

pub struct UserStatusBarSettings {
pub mut:
	pending_keystrokes_indicator ?bool
}

pub struct UserSettings {
pub mut:
	status_bar ?UserStatusBarSettings
}

pub struct HideStatusItem {
pub:
	apply fn (mut UserSettings) = hide_pending_keystrokes_setting
}
