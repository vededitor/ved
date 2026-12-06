module ratepredictionmodal

import os

pub fn (modal &RatePredictionsModal) render_view_nav() Ui {
	return Ui{
		kind:     'h_flex'
		styles:   ['h_8', 'px_1', 'border_b_1', 'border:default', 'bg:elevated_surface_background',
			'gap_1']
		children: [
			Ui{ kind: 'button', id: 'suggested-edits', label: RatePredictionView.suggested_edits.name(), styles: ['Small'], selected: modal.current_view == .suggested_edits, actions: [.suggested_edits] },
			Ui{ kind: 'button', id: 'raw-input', label: RatePredictionView.raw_input.name(), styles: ['Small'], selected: modal.current_view == .raw_input, actions: [.raw_input] },
		]
	}
}

pub fn (modal &RatePredictionsModal) render_suggested_edits() ?Ui {
	if modal.active_prediction.len == 0 { return none }
	active := &modal.active_prediction[0]
	return Ui{
		kind:     'v_flex'
		id:       'diff'
		styles:   ['size_full', 'bg:editor_background', 'overflow_hidden']
		children: [
			Ui{
				kind:     'v_flex'
				styles:   ['flex_1', 'min_h_0']
				children: [Ui{
					kind:     'h_flex'
					styles:   [
						'h_8',
						'px_2',
						'border_b_1',
						'border:default',
					]
					children: [Ui{ kind: 'label', label: 'Predicted Patch', styles: ['Small'] }]
				}, Ui{
					kind:     'div'
					id:       'predicted-patch-diff'
					styles:   [
						'p_4',
						'flex_1',
						'min_h_0',
						'overflow_scroll',
						'whitespace_nowrap',
					]
					children: [Ui{ kind: 'editor', entity: modal.diff_editor.get().id }]
				}]
			},
			Ui{
				kind:     'v_flex'
				styles:   ['flex_1', 'min_h_0', 'border_t_1', 'border:default']
				children: [Ui{
					kind:     'h_flex'
					styles:   [
						'h_8',
						'px_2',
						'gap_2',
						'border_b_1',
						'border:default',
					]
					children: [Ui{ kind: 'label', label: 'Expected Patch', styles: ['Small'] }]
				}, Ui{
					kind:     'div'
					id:       'expected-patch'
					styles:   [
						'p_4',
						'flex_1',
						'min_h_0',
						'overflow_scroll',
						'whitespace_nowrap',
					]
					children: [Ui{ kind: 'editor', entity: active.expected_editor.get().id }]
				}]
			},
		]
	}
}

pub fn (modal &RatePredictionsModal) render_raw_input(theme &Theme) Ui {
	content := if modal.active_prediction.len > 0 {
		Ui{
			kind:   'markdown'
			entity: modal.active_prediction[0].formatted_inputs.get().id
			styles: [
				'base_text_style:window',
				'syntax:theme',
				'code_font:${theme.buffer_font}',
				'code_font_size:${theme.buffer_font_size}',
				'code_padding:8px',
				'code_margin:8,0,0,12px',
				'code_border:solid,1px,border_variant',
				'code_bg:editor_background',
			]
		}
	} else {
		Ui{ kind: 'div', label: 'No active completion' }
	}
	return Ui{
		kind:     'v_flex'
		id:       'raw-input-view'
		styles:   ['size_full', 'overflow_hidden', 'relative']
		children: [Ui{
			kind:     'div'
			id:       'raw-input'
			styles:   [
				'py_4',
				'px_6',
				'size_full',
				'bg:editor_background',
				'overflow_scroll',
			]
			children: [content]
		}]
	}
}

pub fn (modal &RatePredictionsModal) render_active_completion(store &Store, theme &Theme) ?Ui {
	if modal.active_prediction.len == 0 { return none }
	active := &modal.active_prediction[0]
	rated := store.is_rated(&active.prediction.id)
	empty_feedback := active.feedback.len == 0
	mut main := [modal.render_view_nav()]
	if modal.current_view == .suggested_edits {
		if edits := modal.render_suggested_edits() { main << edits }
	} else {
		main << modal.render_raw_input(theme)
	}
	mut children := [Ui{ kind: 'v_flex', styles: ['size_full', 'overflow_hidden', 'relative'], children: main }]
	if !rated {
		mut menu := []Ui{}
		for index, mode in failure_modes {
			menu << Ui{ kind: 'menu_entry', label: '${mode.key} ${mode.description}', index: index, actions: [.choose_failure], weak: [modal.identity.downgrade()] }
		}
		children << Ui{
			kind:     'h_flex'
			styles:   ['p_2', 'gap_2', 'border_y_1', 'border:default']
			children: [
				Ui{
					kind:     'dropdown_menu'
					id:       'failure-mode-dropdown'
					label:    'Issue'
					styles:   [
						'Outlined',
						'Compact',
					]
					children: menu
				},
				Ui{
					kind:     'h_flex'
					styles:   ['gap_2']
					children: [
						Ui{ kind: 'icon', icon: 'Info', color: 'Muted', styles: ['XSmall'] },
						Ui{
							kind:   'label'
							label:  "Explain why this completion is good or bad. If it's negative, describe what you expected instead."
							color:  'Muted'
							styles: [
								'flex_wrap',
								'Small',
							]
						},
					]
				},
			]
		}
		children << Ui{ kind: 'div', styles: ['h_40', 'pt_1', 'bg:editor_background'], children: [Ui{ kind: 'editor', entity: active.feedback_editor.get().id }] }
	}
	mut label := Ui{ kind: 'h_flex', styles: ['pl_1', 'gap_1p5'] }
	if rated {
		label.children = [
			Ui{ kind: 'icon', icon: 'Check', color: 'Success', styles: ['Small'] },
			Ui{ kind: 'label', label: 'Rated completion.', color: 'Muted' },
		]
	} else if active.prediction.edits.len == 0 {
		label.children = [
			Ui{ kind: 'icon', icon: 'Warning', color: 'Warning', styles: ['Small'] },
			Ui{ kind: 'label', label: 'No edits produced.', color: 'Muted' },
		]
	}
	children << Ui{
		kind:     'h_flex'
		styles:   ['p_1', 'h_8', 'max_h_8', 'border_t_1', 'border:default', 'max_w_full',
			'justify_between']
		children: [label, Ui{
			kind:     'h_flex'
			styles:   ['gap_1']
			children: [Ui{
				kind:     'button'
				id:       'bad'
				label:    'Bad Prediction'
				icon:     'ThumbsDown'
				disabled: rated || empty_feedback
				tooltip:  if empty_feedback {
					"Explain what's bad about it before reporting it"
				} else {
					''
				}
				styles:   ['icon:Small', 'keybinding:ThumbsDownActivePrediction']
				actions:  [.thumbs_down]
			}, Ui{
				kind:     'button'
				id:       'good'
				label:    'Good Prediction'
				icon:     'ThumbsUp'
				disabled: rated
				styles:   ['icon:Small', 'keybinding:ThumbsUpActivePrediction']
				actions:  [.thumbs_up]
			}]
		}]
	}
	return Ui{ kind: 'v_flex', styles: ['size_full', 'overflow_hidden', 'relative'], children: children }
}

pub fn trigger_meta(trigger Trigger) (string, string) {
	return match trigger {
		.testing { 'Debug', 'Testing' }
		.diagnostics { 'ToolDiagnostics', 'Diagnostics' }
		.diagnostic_navigation { 'ArrowRight', 'Diagnostic Navigation' }
		.cli { 'Terminal', 'CLI' }
		.explicit { 'Person', 'Explicit' }
		.buffer_edit { 'Pencil', 'Buffer Edit' }
		.lsp_completion_accepted { 'Code', 'LSP Completion Accepted' }
		.prediction_accepted { 'ZedPredict', 'Prediction Accepted' }
		.prediction_partially_accepted { 'CheckDouble', 'Prediction Partially Accepted' }
		.editor_created { 'File', 'Editor Created' }
		.provider_changed { 'Settings', 'Provider Changed' }
		.user_info_changed { 'Person', 'User Info Changed' }
		.vim_mode_changed { 'Keyboard', 'Vim Mode Changed' }
		.settings_changed { 'Settings', 'Settings Changed' }
		.other { 'CircleHelp', 'Other' }
	}
}

pub fn (modal &RatePredictionsModal) render_shown_completions(store &Store) []Ui {
	mut rows := []Ui{}
	for i in 0 .. store.predictions.len {
		prediction := &store.predictions[i]
		selected := modal.active_prediction.len > 0 && modal.active_prediction[0].prediction.id == prediction.id
		rated := store.is_rated(&prediction.id)
		icon := if rated {
			'Check'
		} else if prediction.edits.len == 0 {
			'File'
		} else {
			'FileDiff'
		}
		color := if rated {
			'Success'
		} else if prediction.edits.len == 0 {
			'Muted'
		} else {
			'Accent'
		}
		tooltip := if rated {
			'Rated Prediction'
		} else if prediction.edits.len == 0 {
			'No Edits Produced'
		} else {
			'Edits Available'
		}
		trigger_icon, trigger_tooltip := trigger_meta(prediction.trigger)
		mut labels := []Ui{}
		if path := prediction.buffer.get().path {
			labels << Ui{ kind: 'label', label: os.file_name(path), styles: ['Small'] }
			labels << Ui{ kind: 'label', label: path.clone(), color: 'Muted', styles: ['Small'] }
		} else {
			labels << Ui{ kind: 'label', label: 'untitled', styles: ['Small'] }
		}
		rows << Ui{
			kind:        'list_item'
			id:          prediction.id.clone()
			styles:      ['inset', 'Sparse']
			focused:     i == modal.selected_index
			selected:    selected
			index:       i
			actions:     [.choose_prediction]
			predictions: [prediction.clone()]
			tooltip:     '${tooltip} • Trigger: ${trigger_tooltip}'
			children:    [Ui{
				kind:     'h_flex'
				id:       'completion-content'
				styles:   ['gap_3']
				children: [
					Ui{ kind: 'icon', icon: icon, color: color, styles: ['Small'] },
					Ui{ kind: 'icon', icon: trigger_icon, color: 'Muted', styles: ['XSmall'] },
					Ui{ kind: 'v_flex', children: [Ui{ kind: 'h_flex', styles: ['gap_1'], children: labels }] },
				]
			}]
		}
	}
	return rows
}

pub fn (modal &RatePredictionsModal) render(store &Store, theme &Theme, viewport_width f32, viewport_height f32) Ui {
	mut children := [Ui{
		kind:     'v_flex'
		styles:   ['w_72', 'h_full', 'border_r_1', 'border:default', 'flex_shrink_0', 'overflow_hidden']
		children: [Ui{
			kind:     'h_flex'
			styles:   [
				'h_8',
				'px_2',
				'justify_between',
				'border_b_1',
				'border:default',
			]
			children: [
				Ui{ kind: 'icon', icon: theme.base_icon.clone(), styles: ['Small'] },
				Ui{ kind: 'label', label: 'From most recent to oldest', color: 'Muted', styles: ['Small'] },
			]
		}, Ui{
			kind:     'div'
			id:       'completion_list'
			styles:   [
				'p_0p5',
				'h_full',
				'overflow_y_scroll',
			]
			children: [Ui{ kind: 'list', tooltip: 'No completions yet. Use the editor to generate some, and make sure to rate them!', styles: ['empty:p_2,Muted'], children: modal.render_shown_completions(store) }]
		}]
	}]
	if active := modal.render_active_completion(store, theme) { children << active }
	return Ui{
		kind:     'h_flex'
		id:       'RatePredictionModal'
		width:    viewport_width - 320
		height:   viewport_height - 300
		styles:   [
			'key_context',
			'track_focus',
			'bg:elevated_surface_background',
			'border_1',
			'border:default',
			'rounded_lg',
			'shadow_lg',
			'outside_mouse_down',
		]
		actions:  [.dismiss, .confirm, .previous, .previous_edit, .next, .next_edit, .first, .last,
			.thumbs_up, .thumbs_down, .focus_predictions, .preview]
		children: children
	}
}

pub fn (mut modal RatePredictionsModal) dispatch(ui &Ui, action Action, mut store Store, mut cx Context, mut host Host) ! {
	if ui.disabled { return }
	if ui.weak.len > 0 {
		mut owner := ui.weak[0].upgrade() or { return }
		matches := owner.get().id == modal.identity.get().id
		owner.drop()
		if !matches { return }
	}
	match action {
		.dismiss { modal.dismiss(mut cx) }
		.confirm { modal.confirm(store, mut cx, mut host)! }
		.previous { modal.select_previous(mut cx) }
		.previous_edit { modal.select_prev_edit(store, mut cx) }
		.next { modal.select_next(store, mut cx) }
		.next_edit { modal.select_next_edit(store, mut cx) }
		.first { modal.select_first(mut cx) }
		.last { modal.select_last(store, mut cx) }
		.thumbs_up {
			if modal.active_prediction.len > 0 {
				modal.thumbs_up_active(mut store, mut cx, mut host)!
			}
		}
		.thumbs_down {
			if modal.active_prediction.len > 0 {
				modal.thumbs_down_active(mut store, mut cx, mut host)!
			}
		}
		.focus_predictions { modal.focus_completions(mut cx) }
		.preview { modal.preview_completion(store, mut cx, mut host)! }
		.suggested_edits { modal.change_view(.suggested_edits, mut cx) }
		.raw_input { modal.change_view(.raw_input, mut cx) }
		.choose_failure { modal.choose_failure_mode(ui.index) }
		.choose_prediction {
			if ui.predictions.len > 0 {
				modal.select_completion([ui.predictions[0].clone()], true, store, mut cx, mut host)!
			}
		}
	}
}
