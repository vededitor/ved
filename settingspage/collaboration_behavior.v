// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// page_data.rs:9042-9044. The unavailable external audio page is an explicit
// host action, retaining the original window and application context.
fn collaboration_test_audio(mut window PageWindow, mut cx PageContext) {
	open_audio_test_window(mut window, mut cx)
}

// page_data.rs:9054-9062. The audio parent must exist before the default
// AudioOutputDeviceName(None) is supplied. An absent setting is therefore
// different from the tuple wrapper containing an absent device selection.
fn collaboration_pick_audio_output(settings &SettingsContent, _ &PageContext) ?Value {
	if !settings.has('audio') {
		return none
	}
	return settings.read('audio.output_audio_device') or {
		sv_variant('AudioOutputDeviceName', {
			'value': sv_variant('None', {})
		})
	}
}

// page_data.rs:9080-9088. AudioInputDeviceName follows the same nested Option
// representation, without merging it with a missing audio parent.
fn collaboration_pick_audio_input(settings &SettingsContent, _ &PageContext) ?Value {
	if !settings.has('audio') {
		return none
	}
	return settings.read('audio.input_audio_device') or {
		sv_variant('AudioInputDeviceName', {
			'value': sv_variant('None', {})
		})
	}
}
