// SPDX-License-Identifier: GPL-3.0-or-later
module inlineprompt

import sync.arc

pub fn (view &PromptEditor) render(window &Window, host &Host) Element {
	theme := host.theme()
	defer { drop_owned(theme) }
	mut buttons := []Element{}
	mut left := f32(40)
	mut right := f32(24)
	mut explanation := OptionalText{}
	if view.mode.kind == .buffer {
		snapshot := host.codegen_snapshot(view.mode.codegen.get(), .buffer)
		if snapshot.alternative_count > 1 { buttons << view.render_cycle_controls(&snapshot, host) }
		margins := view.mode.margins[0].get().snapshot()
		left = margins.gutter_full_width + margins.gutter_margin / 2
		right = margins.right + 9
		explanation = if snapshot.description.present {
			snapshot.description.clone()
		} else {
			snapshot.failure.clone()
		}
	} else {
		// Give the equivalent of the same left-padding that we're using on the right
		left = 40
		right = 24
	}
	bottom := if view.mode.kind == .buffer { f32(2) } else { f32(4) }
	buttons << view.render_buttons(host)
	menu_visible := view.is_completions_menu_visible(host)
	add_context := Element{
		kind:         .icon_button
		id:           'add-context'
		icon:         'AtSign'
		style:        Style{ small: true }
		color:        .muted
		tooltip:      if !menu_visible {
			'Add Context'
		} else {
			''
		}
		tooltip_meta: if !menu_visible {
			some_text('Or type @ to include context')
		} else {
			OptionalText{}
		}
		action:       Action{ kind: .trigger_completion }
	}
	markdown := host.markdown_state(view.owner.get(), window)
	if explanation.present { host.reset_markdown(markdown.get(), &explanation.text) }
	label := view.render_markdown(markdown, markdown_style(window, host))
	mut gutter := [view.render_close_button(host)]
	status := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	if status.status.kind == .error {
		gutter << Element{ kind: .empty, id: 'error', tooltip: status.status.error.clone(), children: [Element{ kind: .icon, icon: 'XCircle', style: Style{ small: true }, color: .error }] }
	}
	mut controls := [add_context, Element{ kind: .native, resources: [view.model_selector.clone()] }]
	controls << buttons
	mut children := [Element{
		kind:            .horizontal
		actions:         [.confirm, .secondary_confirm, .cancel, .move_up, .move_down, .thumbs_up,
			.thumbs_down, .toggle_model_selector, .cycle_favorite_models]
		capture_actions: [.cycle_prev, .cycle_next]
		children:        [
			Element{ kind: .with_rem, style: Style{ rem_size_px: theme.ui_font_size, height_full: true, width_px: left, flex_row: true, flex_shrink_zero: true, items_center: true, justify_center: true, gap: 1 }, children: gutter },
			Element{
				kind:     .horizontal
				style:    Style{ width_full: true, justify_between: true }
				children: [
					Element{ kind: .empty, style: Style{ flex_1: true }, children: [view.render_editor(host)] },
					Element{ kind: .with_rem, style: Style{ rem_size_px: theme.ui_font_size, flex_row: true, items_center: true, gap: 1 }, children: controls },
				]
			},
		]
	}]
	if explanation.present {
		children << Element{
			kind:     .horizontal
			style:    Style{ width_full: true, height_full: true, justify_center: true }
			children: [
				Element{ kind: .empty, style: Style{ width_px: left + 6 } },
				Element{ kind: .empty, style: Style{ width_full: true, height_full: true, min_width_zero: true, pad_top_px: 3, pad_left: 0.5, flex_1: true, border_top: 1, border_color: .border_variant }, children: [label] },
			]
		}
	} else {
		drop_owned(label)
	}
	return Element{ kind: .vertical, owner: [view.owner.downgrade()], key_context: 'InlineAssistant', capture_actions: [.paste], style: Style{ block_mouse_except_scroll: true, width_full: true, height_full: true, pad_top: 0.5, pad_bottom_px: bottom, pad_right_px: right, gap: 0.5, justify_center: true, border_y: 1, border_color: .border, background: .editor_background }, children: children }
}

pub fn markdown_style(window &Window, host &Host) MarkdownStyle {
	theme := host.theme()
	defer { drop_owned(theme) }
	current := host.window_text_style(window)
	return MarkdownStyle{
		base_text_style:                TextStyle{ font: FontSpec{ family: theme.ui_font.family.clone(), fallbacks: current.font.fallbacks.clone(), features: current.font.features.clone() }, color: .text, font_size: current.font_size, relative_line_height: current.relative_line_height }
		syntax:                         theme.syntax.clone()
		selection_color:                .selection
		heading_sizes:                  [
			f32(1.15),
			1.1,
			1.05,
			1,
			0.95,
			0.875,
		]
		inline_code_font:               theme.buffer_font.clone()
		inline_code_background:         .editor_foreground
		inline_code_background_opacity: 0.08
	}
}

pub fn (view &PromptEditor) render_editor(host &Host) Element {
	theme := host.theme()
	defer { drop_owned(theme) }
	text := TextStyle{ color: .editor_foreground, font: FontSpec{ family: theme.buffer_font.family.clone(), features: theme.buffer_font.features.clone() }, font_size: theme.buffer_font_size, relative_line_height: theme.buffer_line_height }
	return Element{ kind: .empty, style: Style{ width_full: true, height_full: true, pad: 2, pad_left: 1, background: .editor_background }, children: [Element{ kind: .editor, resources: [view.editor.clone()], editor_styles: [EditorStyle{ background: .editor_background, local_player: theme.local_player.clone(), syntax: theme.syntax.clone(), text: text }] }] }
}

pub fn (_ &PromptEditor) render_markdown(markdown arc.Arc[inlineprompt.Resource], style MarkdownStyle) Element {
	return Element{ kind: .markdown, resources: [markdown], markdown_styles: [style], resolve_agent_images: true }
}

pub fn (element &Element) resolve_image(url &string, host &Host) OptionalText {
	if !element.resolve_agent_images { return OptionalText{} }
	return host.resolve_agent_image(url)
}

pub fn (view &PromptEditor) render_close_button(host &Host) Element {
	return Element{ kind: .icon_button, id: 'cancel', icon: 'Close', style: Style{ square: true }, color: .muted, tooltip: 'Close Assistant', tooltip_action: 'editor::Cancel', action: Action{ kind: .close, focus: [host.editor_focus(view.editor.get())] } }
}

pub fn (view &PromptEditor) render_cycle_controls(codegen &CodegenSnapshot, host &Host) Element {
	disabled := codegen.status.kind == .idle
	registry := host.model_registry()
	defer { drop_owned(registry) }
	total := registry.alternative_models.len + 1
	if total <= 1 { return Element{} }
	current := codegen.active_alternative
	prev := (current + total - 1) % total
	next := (current + 1) % total
	prev_name := model_name_at(&registry, prev)
	next_name := model_name_at(&registry, next)
	return Element{
		kind:     .horizontal
		children: [
			Element{
				kind:           .icon_button
				id:             'previous'
				icon:           'ChevronLeft'
				color:          .muted
				style:          Style{ square: true }
				disabled:       disabled || current == 0
				tooltip:        'Previous Alternative'
				tooltip_action: 'CyclePreviousInlineAssist'
				tooltip_meta:   if !disabled && current != 0 {
					some_text(prev_name)
				} else {
					OptionalText{}
				}
				action:         Action{ kind: .cycle_prev, focus: [host.editor_focus(view.editor.get())] }
			},
			Element{
				kind:  .label
				text:  '${current + 1}/${codegen.alternative_count}'
				style: Style{ small: true }
				color: if disabled {
					Color.disabled
				} else {
					Color.muted
				}
			},
			Element{
				kind:           .icon_button
				id:             'next'
				icon:           'ChevronRight'
				color:          .muted
				style:          Style{ square: true }
				disabled:       disabled || current == total - 1
				tooltip:        'Next Alternative'
				tooltip_action: 'CycleNextInlineAssist'
				tooltip_meta:   if !disabled && current != total - 1 {
					some_text(next_name)
				} else {
					OptionalText{}
				}
				action:         Action{ kind: .cycle_next, focus: [host.editor_focus(view.editor.get())] }
			},
		]
	}
}

fn model_name_at(registry &ModelRegistry, index int) string {
	if index == 0 {
		return if registry.default_model.len > 0 {
			registry.default_model[0].name.clone()
		} else {
			''
		}
	}
	if index > 0 && index <= registry.alternative_models.len {
		return registry.alternative_models[index - 1].name.clone()
	}
	return ''
}

pub fn (view &PromptEditor) render_buttons(host &Host) []Element {
	snapshot := host.codegen_snapshot(view.mode.codegen.get(), view.mode.kind)
	mode := if view.mode.kind == .buffer && !snapshot.is_insertion {
		GenerationMode.transform
	} else {
		GenerationMode.generate
	}
	match snapshot.status.kind {
		.idle {
			return [Element{ kind: .button, id: 'start', text: mode.start_label(), style: Style{ small: true }, children: [Element{ kind: .icon, icon: 'Return', style: Style{ xsmall: true }, color: .muted }], action: Action{ kind: .start } }]
		}
		.pending {
			return [Element{ kind: .icon_button, id: 'stop', icon: 'Stop', color: .error, style: Style{ square: true }, tooltip: mode.tooltip_interrupt(), tooltip_action: 'menu::Cancel', tooltip_meta: some_text("Changes won't be discarded"), action: Action{ kind: .stop } }]
		}
		.done, .error {
			if snapshot.status.kind == .error || view.edited_since_done {
				return [Element{ kind: .icon_button, id: 'restart', icon: 'RotateCw', color: .info, style: Style{ square: true }, tooltip: mode.tooltip_restart(), tooltip_action: 'menu::Confirm', tooltip_meta: some_text('Changes will be discarded'), action: Action{ kind: .start } }]
			}
			rated := view.session.completion.kind == .rated
			mut buttons := []Element{}
			if host.feedback_enabled() {
				buttons << Element{
					kind:     .horizontal
					style:    Style{ pad_left: 1, gap: 1, border_left: 1, border_color: .border_variant }
					children: [
						feedback_button(true, rated),
						feedback_button(false, rated),
					]
				}
			}
			buttons << Element{ kind: .icon_button, id: 'accept', icon: 'Check', color: .info, style: Style{ square: true }, tooltip: mode.tooltip_accept(), tooltip_action: 'menu::Confirm', action: Action{ kind: .accept } }
			if view.mode.kind == .terminal {
				buttons << Element{ kind: .icon_button, id: 'confirm', icon: 'PlayFilled', color: .info, style: Style{ square: true }, tooltip: 'Execute Generated Command', tooltip_action: 'menu::SecondaryConfirm', action: Action{ kind: .execute } }
			}
			return buttons
		}
	}
}

fn feedback_button(positive bool, rated bool) Element {
	return Element{
		kind:           .icon_button
		id:             if positive { 'thumbs-up' } else { 'thumbs-down' }
		icon:           if positive {
			'ThumbsUp'
		} else {
			'ThumbsDown'
		}
		style:          Style{ square: true }
		color:          if rated { Color.disabled } else { Color.muted }
		disabled:       rated
		tooltip:        if positive {
			'Good Result'
		} else {
			'Bad Result'
		}
		tooltip_action: if rated {
			''
		} else if positive {
			'ThumbsUpResult'
		} else {
			'ThumbsDownResult'
		}
		tooltip_meta:   if rated {
			some_text('You already rated this result')
		} else {
			OptionalText{}
		}
		action:         Action{
			kind: if positive {
				ActionKind.thumbs_up
			} else {
				ActionKind.thumbs_down
			}
		}
	}
}
