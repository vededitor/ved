// SPDX-License-Identifier: GPL-3.0-or-later
// crates/settings_ui/src/pages/skill_creator.rs:698-956.
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

// PageHost supplies this view of the imported GPUI and theme APIs. Spacing
// values retain GPUI's spacing units; min_height is measured in source pixels.
pub interface RenderHost {
mut:
	theme() PageTheme
	editor_focus(editor &api.Handle) api.Handle
	contains_focused(focus &api.Handle) bool
	focus_with_tab(focus api.Handle, index int, stop bool) api.Handle
	focus_next()
	focus_previous()
	boxed_clone_action(action &api.Handle) api.Handle
	dispatch_action(action api.Handle)
}

pub fn (page &SkillCreatorPage) render_url_import() Element {
	mut status := Element{}
	match page.url_import_status.kind {
		.idle {
			status = Element{ kind: .label, label: 'Paste a GitHub .md URL to fetch it and fill out the form. For private files, Zed retries using GITHUB_TOKEN, if set.', size: .small, label_color: .muted }
		}
		.fetching {
			status = Element{ kind: .loading, label: 'Fetching and parsing…' }
		}
		.error {
			status = Element{
				kind:     .container
				layout:   Layout{ direction: .horizontal, gap: 1 }
				children: [
					Element{ kind: .icon, x_circle: true, size: .small, label_color: .error },
					Element{ kind: .label, label: page.url_import_status.error.clone(), size: .small, label_color: .error },
				]
			}
		}
	}
	return Element{
		kind:     .container
		layout:   Layout{ direction: .vertical, shrink_zero: true, gap: 2 }
		children: [
			Element{
				kind:     .container
				layout:   Layout{ direction: .horizontal, gap: 1 }
				children: [
					Element{ kind: .label, label: 'Import from URL' },
					Element{ kind: .label, label: '(optional)', label_color: .muted },
				]
			},
			Element{ kind: .entity, entities: [page.url_editor.clone()] },
			status,
		]
	}
}

pub fn (page &SkillCreatorPage) render_form_fields(mut host RenderHost) Element {
	mut content := []Element{}
	content << Element{ kind: .label, label: 'Skill Content' }
	content << page.render_body_field(mut host)
	if message := page.body_error {
		content << Element{ kind: .label, label: message.clone(), size: .small, label_color: .error }
	}
	return Element{
		kind:     .container
		id:       'skill-creator-form-fields'
		layout:   Layout{ direction: .vertical, grow_one: true, shrink_zero: true, gap: 4 }
		children: [
			Element{
				kind:     .container
				layout:   Layout{ direction: .vertical, gap: 2 }
				children: [
					Element{ kind: .label, label: 'Front-matter' },
					Element{ kind: .entity, entities: [page.name_editor.clone()] },
					Element{ kind: .entity, entities: [page.description_editor.clone()] },
				]
			},
			page.render_optional_params(),
			Element{ kind: .divider, layout: Layout{ direction: .horizontal } },
			Element{ kind: .container, layout: Layout{ direction: .vertical, grow_one: true, shrink_zero: true, gap: 2 }, children: content },
		]
	}
}

pub fn (page &SkillCreatorPage) render_optional_params() Element {
	return Element{ kind: .switch_field, id: 'disable-model-invocation', label: 'Disable model invocation', description: "Hide this skill from the model's catalog. It can still be invoked via slash command.", toggle_state: page.disable_model_invocation, direct_action: .toggle_disable_model_invocation, tab_index: disable_model_invocation_tab_index }
}

pub fn (page &SkillCreatorPage) render_body_field(mut host RenderHost) Element {
	theme := host.theme()
	has_error := page.body_error != none
	focus := host.focus_with_tab(host.editor_focus(&page.body_editor), body_field_tab_index, true)
	border_color := if has_error {
		theme.error_border
	} else if host.contains_focused(&focus) {
		theme.border_focused
	} else {
		theme.border
	}
	style := EditorAppearance{ local_player: theme.local_player.clone(), text_color: theme.text, font_family: theme.buffer_font_family.clone(), font_features: theme.buffer_font_features.clone(), font_size_rem: 0.875, font_weight: theme.buffer_font_weight, line_height_relative: theme.buffer_line_height, syntax: theme.syntax.clone(), inlay_hints_style: theme.inlay_hints_style.clone(), edit_prediction_styles: theme.edit_prediction_styles.clone(), text_defaults: true, editor_defaults: true }
	result := Element{ kind: .container, layout: Layout{ width_full: true, flex_one: true, min_height: f32(160), padding: 2.5, rounded_md: true, border_width: 1, border_color: border_color, background: theme.editor_background, overflow: .hidden }, focus_handles: [focus], children: [Element{ kind: .editor, entities: [page.body_editor.clone()], editor_styles: [style] }] }
	// Retire the temporary native theme owners after cloning the style values.
	drop_owned(theme)
	return result
}

pub fn (page &SkillCreatorPage) render_footer(mut host RenderHost) Element {
	saving := page.saving
	main_action := if saving { 'Saving…' } else { 'Save Skill' }
	theme := host.theme()
	mut children := []Element{}
	mut gap := f32(0)
	if message := page.save_error {
		gap = 2
		children << Element{ kind: .banner, error_severity: true, children: [Element{ kind: .label, label: message.clone() }] }
	}
	// Call `save_skill` directly instead of dispatching the
	// `SaveSkill` action: action dispatch follows the focused
	// element's path, so a dispatched action is silently
	// dropped whenever focus is outside the creator (e.g.
	// right after switching the settings file/scope).
	button := Element{ kind: .button, id: 'save-skill', label: main_action, size: .medium, button_style: .outlined, loading: saving, tab_index: save_button_tab_index, direct_action: .save }
	children << Element{ kind: .container, layout: Layout{ direction: .horizontal, width_full: true, gap: 1, justify_end: true }, children: [button] }
	result := Element{ kind: .container, layout: Layout{ direction: .vertical, width_full: true, padding_y: 2.5, padding_x: 8, border_top_width: 1, border_color: theme.border_variant.opacity(0.4), gap: gap }, children: children }
	// Retire the temporary native theme owners after cloning the style values.
	drop_owned(theme)
	return result
}

pub fn (mut page SkillCreatorPage) focus_next_field(mut host RenderHost) {
	host.focus_next()
}

pub fn (mut page SkillCreatorPage) focus_previous_field(mut host RenderHost) {
	host.focus_previous()
}

pub fn (mut page SkillCreatorPage) on_menu_next(mut host RenderHost) {
	host.focus_next()
}

pub fn (mut page SkillCreatorPage) on_menu_prev(mut host RenderHost) {
	host.focus_previous()
}

pub fn (page &SkillCreatorPage) focus_handle() api.Handle {
	return page.focus_owner.clone()
}

pub fn dispatch_action_sequence(actions &[]api.Handle, mut host RenderHost) {
	for action in actions {
		host.dispatch_action(host.boxed_clone_action(action))
	}
}

pub fn (mut page SkillCreatorPage) render(mut host RenderHost) Element {
	form := Element{
		kind:           .container
		id:             'skill-creator-form'
		tab_index:      0
		tab_group:      true
		tab_stop:       false
		layout:         Layout{ direction: .vertical, size_full: true, overflow: .scroll_y, gap: 4, padding_x: 8, padding_y: 4 }
		scroll_handles: [page.scroll_handle.clone()]
		children:       [
			page.render_url_import(),
			Element{ kind: .divider, layout: Layout{ direction: .horizontal, shrink_zero: true, grow_one: true } },
			page.render_form_fields(mut host),
		]
	}
	content := Element{ kind: .container, layout: Layout{ flex_one: true, min_height: f32(0), width_full: true }, vertical_scrollbar: true, scroll_handles: [page.scroll_handle.clone()], children: [form] }
	return Element{
		kind:          .container
		id:            'skill-creator'
		key_context:   'SkillCreator'
		focus_handles: [page.focus_owner.clone()]
		actions:       [
			.action_sequence,
			.save,
			.cancel,
			.focus_next,
			.focus_previous,
			.menu_next,
			.menu_previous,
		]
		layout:        Layout{ direction: .vertical, size_full: true, overflow: .hidden }
		children:      [
			content,
			page.render_footer(mut host),
		]
	}
}
