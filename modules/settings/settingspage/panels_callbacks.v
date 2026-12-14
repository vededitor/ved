module settingspage

// page_data.rs:5558–5569.
fn panels_pick_tooltip_variant(content &SettingsContent, _ &PageContext) ?Value {
	title_delay := content.read('project_panel.title_tooltip_delay')?
	return match title_delay.variant_name() {
		'Default' { sv_variant('Default', map[string]Value{}) }
		'Disabled' { sv_variant('Disabled', map[string]Value{}) }
		'Custom' { sv_variant('Custom', map[string]Value{}) }
		else { return none }
	}
}

// page_data.rs:5570–5590.
fn panels_write_tooltip_variant(mut content SettingsContent, value ?Value, _ &PageContext) {
	if requested := value {
		match requested.variant_name() {
			'Default' {
				content.write('project_panel.title_tooltip_delay', sv_variant('Default', map[string]Value{}))
			}
			'Disabled' {
				content.write('project_panel.title_tooltip_delay', sv_variant('Disabled', map[string]Value{}))
			}
			'Custom' {
				// DelayMs is an external numeric newtype, represented by its owned u64.
				mut delay_ms := sv_uint(1500)
				if current := content.read('project_panel.title_tooltip_delay') {
					if current.variant_name() == 'Custom' {
						if previous_delay := current.fields['value'] {
							delay_ms = previous_delay.clone()
						}
					}
				}
				content.write('project_panel.title_tooltip_delay', sv_variant('Custom', {
					'value': delay_ms
				}))
			}
			else {}
		}
	} else {
		content.write('project_panel.title_tooltip_delay', none)
	}
}

// page_data.rs:5595–5604.
fn panels_pick_tooltip_discriminant(content &SettingsContent, _ &PageContext) ?int {
	title_delay := content.read('project_panel.title_tooltip_delay')?
	return match title_delay.variant_name() {
		'Default' { 0 }
		'Custom' { 1 }
		'Disabled' { 2 }
		else { return none }
	}
}

// page_data.rs:5618–5628.
fn panels_pick_tooltip_delay(content &SettingsContent, _ &PageContext) ?Value {
	title_delay := content.read('project_panel.title_tooltip_delay')?
	if title_delay.variant_name() != 'Custom' {
		return none
	}
	if custom_delay := title_delay.fields['value'] {
		return custom_delay.clone()
	}
	return none
}

// page_data.rs:5629–5642.
fn panels_write_tooltip_delay(mut content SettingsContent, value ?Value, _ &PageContext) {
	if requested := value {
		if current := content.read('project_panel.title_tooltip_delay') {
			if current.variant_name() == 'Custom' {
				content.write('project_panel.title_tooltip_delay', sv_variant('Custom', {
					'value': requested.clone()
				}))
			}
		}
	}
	// A missing value or non-Custom variant leaves the content untouched; unlike
	// a regular lens write this callback must not initialize missing ancestors.
}

// page_data.rs:7177–7184.
fn panels_pick_limit_width_discriminant(content &SettingsContent, _ &PageContext) ?int {
	if !content.has('agent') {
		return none
	}
	if limit_width := content.read('agent.limit_content_width') {
		return if limit_width.boolean { 1 } else { 0 }
	}
	// The source defaults the flag to true only when its parent is present.
	return 1
}

// page_data.rs:5878–5888.
fn panels_pick_project_scrollbar(content &SettingsContent, cx &PageContext) ?Value {
	return show_scrollbar_or_editor(content, panels_project_scrollbar_value, cx)
}

fn panels_project_scrollbar_value(content &SettingsContent, _ &PageContext) ?Value {
	return content.read('project_panel.scrollbar.show')
}

// page_data.rs:6918–6928.
fn panels_pick_git_scrollbar(content &SettingsContent, cx &PageContext) ?Value {
	return show_scrollbar_or_editor(content, panels_git_scrollbar_value, cx)
}

fn panels_git_scrollbar_value(content &SettingsContent, _ &PageContext) ?Value {
	return content.read('git_panel.scrollbar.show')
}
