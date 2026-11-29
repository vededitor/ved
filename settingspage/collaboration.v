// SPDX-License-Identifier: GPL-3.0-or-later
module settingspage

// Generated declarative data; see scripts/emit_settings_services.py.
// Nontrivial field callbacks are translated explicitly in the *_behavior.v files.

// page_data.rs:9000 — calls_section
fn collaboration_calls_section(_ &PageContext) []SettingsPageItem {
	return [
		section('Calls'),
		setting(services_setting_9003()),
		setting(services_setting_9017()),
	]
}

// page_data.rs:9036 — audio_settings
fn collaboration_audio_settings(_ &PageContext) []SettingsPageItem {
	return [
		action(ActionLink{
			source_line: 9038
			title:       'Test Audio'
			description: 'Test your microphone and speaker setup'
			button_text: 'Test Audio'
			files:       user
			handler:     collaboration_test_audio
		}),
		setting(services_setting_9047()),
		setting(services_setting_9071()),
	]
}

// page_data.rs:8999 — collaboration_page
pub fn collaboration_page(cx &PageContext) SettingsPage {
	mut items := []SettingsPageItem{}
	items << collaboration_calls_section(cx)
	items << collaboration_audio_settings(cx)
	return SettingsPage{
		title: 'Collaboration'
		items: items
	}
}

// page_data.rs:9003
fn services_setting_9003() SettingItem {
	return SettingItem{
		source_line: 9003
		title:       'Mute On Join'
		description: 'Whether the microphone should be muted when joining a channel or a call.'
		field:       SettingField{
			source_line: 9003
			json_path:   'calls.mute_on_join'
			path:        'calls.mute_on_join'
		}
		files:       user
	}
}

// page_data.rs:9017
fn services_setting_9017() SettingItem {
	return SettingItem{
		source_line: 9017
		title:       'Share On Join'
		description: 'Whether your current project should be shared when joining an empty channel.'
		field:       SettingField{
			source_line: 9017
			json_path:   'calls.share_on_join'
			path:        'calls.share_on_join'
		}
		files:       user
	}
}

// page_data.rs:9047
fn services_setting_9047() SettingItem {
	return SettingItem{
		source_line: 9047
		title:       'Output Audio Device'
		description: 'Select output audio device'
		field:       SettingField{
			source_line: 9047
			json_path:   'audio.experimental.output_audio_device'
			path:        'audio.output_audio_device'
			pick_fn:     collaboration_pick_audio_output
		}
		files:       user
	}
}

// page_data.rs:9071
fn services_setting_9071() SettingItem {
	return SettingItem{
		source_line: 9071
		title:       'Input Audio Device'
		description: 'Select input audio device'
		field:       SettingField{
			source_line: 9071
			json_path:   'audio.experimental.input_audio_device'
			path:        'audio.input_audio_device'
			pick_fn:     collaboration_pick_audio_input
		}
		files:       user
	}
}
