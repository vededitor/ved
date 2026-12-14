module settingspage

// The selector owns only the Rust enum discriminant; the stored setting also
// carries the Custom payload. Reads return owned values under V -ownership.
// page_data.rs:4647–4657.
fn layout_pick_button_variant(content &SettingsContent, _ &PageContext) ?Value {
	button_layout := content.read('title_bar.button_layout')?
	return match button_layout.variant_name() {
		'PlatformDefault' { sv_variant('PlatformDefault', map[string]Value{}) }
		'Standard' { sv_variant('Standard', map[string]Value{}) }
		'Custom' { sv_variant('Custom', map[string]Value{}) }
		else { return none }
	}
}

// page_data.rs:4658–4698.
fn layout_write_button_variant(mut content SettingsContent, value ?Value, _ &PageContext) {
	if requested := value {
		match requested.variant_name() {
			'PlatformDefault' {
				content.write('title_bar.button_layout', sv_variant('PlatformDefault', map[string]Value{}))
			}
			'Standard' {
				content.write('title_bar.button_layout', sv_variant('Standard', map[string]Value{}))
			}
			'Custom' {
				mut custom_layout := sv_text('close:minimize,maximize')
				if current := content.read('title_bar.button_layout') {
					if current.variant_name() == 'Custom' {
						if current_layout := current.fields['value'] {
							custom_layout = current_layout.clone()
						}
					}
				}
				content.write('title_bar.button_layout', sv_variant('Custom', {
					'value': custom_layout
				}))
			}
			else {}
		}
	} else {
		content.write('title_bar.button_layout', none)
	}
}

// page_data.rs:4702–4711.
fn layout_pick_button_discriminant(content &SettingsContent, _ &PageContext) ?int {
	button_layout := content.read('title_bar.button_layout')?
	return match button_layout.variant_name() {
		'PlatformDefault' { 0 }
		'Standard' { 1 }
		'Custom' { 2 }
		else { return none }
	}
}

// page_data.rs:4728–4738.
fn layout_pick_custom_buttons(content &SettingsContent, _ &PageContext) ?Value {
	button_layout := content.read('title_bar.button_layout')?
	if button_layout.variant_name() == 'Custom' {
		if custom_layout := button_layout.fields['value'] {
			return custom_layout.clone()
		}
		return none
	}
	// DEFAULT_EMPTY_STRING is reached only after both optional ancestors exist.
	return sv_text('')
}

// page_data.rs:4739–4745.
fn layout_write_custom_buttons(mut content SettingsContent, value ?Value, _ &PageContext) {
	if requested := value {
		content.write('title_bar.button_layout', sv_variant('Custom', {
			'value': requested.clone()
		}))
	} else {
		content.write('title_bar.button_layout', none)
	}
}

// page_data.rs:5286–5289.
fn layout_write_title_format(mut content SettingsContent, value ?Value, _ &PageContext) {
	if requested := value {
		// Rust Option::filter rejects only the empty string, preserving whitespace.
		if requested.text.len > 0 {
			content.write('workspace.window_title_format', requested.clone())
		} else {
			content.write('workspace.window_title_format', none)
		}
	} else {
		content.write('workspace.window_title_format', none)
	}
}
