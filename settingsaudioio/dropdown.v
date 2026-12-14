// Port of crates/settings_ui/src/pages/audio_input_output_setup.rs (Zed rank 1250).
module settingsaudioio

import ui

pub const system_default = 'System Default'

pub struct AudioDevice {
pub:
	id string
	name string
	display_name string
	input bool
	output bool
}

pub struct DeviceSelection {
pub:
	id ?string
}

pub struct MenuEntry {
pub:
	label string
	selection DeviceSelection
	checked bool
}

pub struct DeviceDropdown {
pub:
	id string
	label string
	entries []MenuEntry
	aria_label ?string
	aria_description ?string
	outlined bool = true
	full_width bool = true
}

pub struct SettingsField {
pub:
	file string
	json_path string
}

// Typed placeholder for audio enumeration, DeviceId parsing, and settings writes.
pub interface AudioSettingsHost {
mut:
	initialize_devices()
	devices() []AudioDevice
	parse_device_id(value &string) ?string
	read_setting(field &SettingsField) ?string
	write_setting(field &SettingsField, value DeviceSelection) !
	log_error(message &string)
}

fn direction_matches(device &AudioDevice, input bool) bool {
	return if input { device.input } else { device.output }
}

pub fn get_current_device(current ?string, input bool, devices &[]AudioDevice) ?AudioDevice {
	id := current or { return none }
	for device in devices {
		if device.id == id && direction_matches(&device, input) {
			return device.clone()
		}
	}
	return none
}

pub fn render_audio_device_dropdown(id string, current ?string, input bool, aria_label ?string, aria_description ?string, mut host AudioSettingsHost) DeviceDropdown {
	host.initialize_devices()
	devices := host.devices()
	selected := get_current_device(current, input, &devices)
	mut entries := [MenuEntry{label: system_default, checked: selected == none}]
	mut label := system_default
	if device := selected {
		label = device.name.clone()
	}
	for device in devices {
		if !direction_matches(&device, input) { continue }
		checked := if active := selected { active.id == device.id } else { false }
		entries << MenuEntry{
			label: device.display_name.clone()
			selection: DeviceSelection{id: device.id.clone()}
			checked: checked
		}
	}
	return DeviceDropdown{id: id, label: label, entries: entries, aria_label: aria_label, aria_description: aria_description}
}

// The caller's V UI event dispatcher owns the dropdown and routes selected indices here.
pub fn (dropdown &DeviceDropdown) render(frame ui.Rect) ui.Element {
	return ui.Element{
		kind: .button
		id: dropdown.id.clone()
		action_id: dropdown.id.clone()
		frame: frame
		text: dropdown.label.clone() + ' ▾'
		enabled: true
	}
}

pub fn select_device(dropdown &DeviceDropdown, index int, field &SettingsField, mut host AudioSettingsHost) {
	if index < 0 || index >= dropdown.entries.len { return }
	host.write_setting(field, dropdown.entries[index].selection.clone()) or {
		message := err.msg()
		host.log_error(&message)
	}
}

pub fn render_settings_audio_device_dropdown(field &SettingsField, input bool, title string, description string, mut host AudioSettingsHost) DeviceDropdown {
	current := if value := host.read_setting(field) { host.parse_device_id(&value) } else { none }
	id := if input { 'input-audio-device-dropdown' } else { 'output-audio-device-dropdown' }
	desc := if description.len == 0 { none } else { ?string(description) }
	return render_audio_device_dropdown(id, current, input, title, desc, mut host)
}

pub fn render_input_audio_device_dropdown(field &SettingsField, title string, description string, mut host AudioSettingsHost) DeviceDropdown {
	return render_settings_audio_device_dropdown(field, true, title, description, mut host)
}

pub fn render_output_audio_device_dropdown(field &SettingsField, title string, description string, mut host AudioSettingsHost) DeviceDropdown {
	return render_settings_audio_device_dropdown(field, false, title, description, mut host)
}
