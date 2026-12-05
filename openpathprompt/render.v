module openpathprompt

import sync.arc

// Directory entries and string matches can briefly go out of sync during
// async updates. When that happens, render the row without highlights.
pub fn (delegate &OpenPathDelegate) render_match(index int, selected bool, mut host Host) []Element {
	candidate := delegate.get_entry(index) or { return []Element{} }
	state := &delegate.directory_state
	mut match_index := index
	if state.kind == .create && state.user_input.len > 0 && (!state.user_input[0].exists || !state.user_input[0].is_dir) {
		match_index--
	}
	mut positions := []int{}
	if match_index >= 0 && match_index < delegate.string_matches.len && delegate.string_matches[match_index].candidate_id == candidate.path.id && delegate.string_matches[match_index].string == candidate.path.string {
		positions = delegate.string_matches[match_index].positions.clone()
	}
	is_current := candidate.path.string == delegate.current_dir()
	mut icons := []Element{}
	if host.file_icons_enabled() {
		if candidate.is_dir && is_current {
			icons << Element{
				kind:  'icon'
				text:  'ReplyArrowRight'
				attrs: [
					'color:muted',
					'slot:start',
				]
			}
		} else {
			icon_path := if candidate.is_dir {
				host.folder_icon(false, &candidate.path.string)
			} else {
				host.file_icon(&candidate.path.string)
			}
			if path := icon_path {
				icons << Element{
					kind:  'icon-from-path'
					text:  path
					attrs: [
						'color:muted',
						'slot:start',
					]
				}
			}
		}
	}
	mut children := []Element{}
	if icons.len > 0 { children << icons.pop() }
	if state.kind == .list {
		mut label := ''.to_owned()
		if is_current {
			label = 'open this directory'.to_owned()
			positions = []int{}
		} else if state.parent_path == delegate.prompt_root {
			for i in 0 .. positions.len { positions[i] += delegate.prompt_root.len }
			label = delegate.prompt_root + candidate.path.string
		} else {
			label = candidate.path.string
		}
		children << Element{ kind: 'highlighted-label', text: label, positions: positions }
	} else if state.kind == .create {
		delta := if state.parent_path == delegate.prompt_root {
			delegate.prompt_root.len
		} else {
			0
		}
		if delta > 0 {
			for i in 0 .. positions.len { positions[i] += delta }
		}
		label := if delta > 0 {
			delegate.prompt_root + candidate.path.string
		} else {
			candidate.path.string.clone()
		}
		label_len := label.len
		mut content := Element{}
		if state.user_input.len > 0 && state.user_input[0].file.string == candidate.path.string {
			input := &state.user_input[0]
			if input.exists {
				content = Element{
					kind:       'styled-text'
					text:       if input.is_dir {
						label
					} else {
						'${label} (replace)'
					}
					highlights: [Highlight{ start: delta, end: label_len, color: 'conflict' }]
				}
			} else {
				content = Element{ kind: 'styled-text', text: '${label} (create)', highlights: [Highlight{ start: delta, end: label_len, color: 'created' }] }
			}
		} else {
			content = Element{ kind: 'highlighted-label', text: label, positions: positions }
		}
		children << Element{ kind: 'label-like', children: [content] }
	} else {
		return []Element{}
	}
	return [Element{
		kind:     'list-item'
		id:       index.str()
		attrs:    ['spacing:sparse', 'inset:true', 'toggle:${selected}']
		children: children
	}]
}

pub fn (delegate &OpenPathDelegate) render_footer(mut host Host) []Element {
	footer := delegate.footer.get()
	match footer.kind {
		.none { return []Element{} }
		.custom {
			if footer.owners.len == 0 { return []Element{} }
			return host.custom_footer(footer.owners[0].get())
		}
		.buttons {
			primary := if footer.mode == .new_window { 'New Window' } else { 'This Window' }
			secondary := if footer.mode == .new_window { 'This Window' } else { 'New Window' }
			return [Element{
				kind:     'h-flex'
				attrs:    ['flex:1', 'p:1.5', 'gap:1', 'justify-end', 'border-t:1',
					'border-color:border_variant']
				children: [Element{ kind: 'button', id: 'open_secondary', text: secondary, attrs: ['key-binding:menu::SecondaryConfirm'], action: 'menu::SecondaryConfirm' },
					Element{ kind: 'button', id: 'open_primary', text: primary, attrs: ['key-binding:menu::Confirm'], action: 'menu::Confirm' }]
			}]
		}
	}
}

pub fn dispatch_footer(element &Element, mut host Host) {
	if element.action.len > 0 { host.dispatch_action(element.action.clone()) }
}

pub fn (delegate &OpenPathDelegate) no_matches_text() ?string {
	state := &delegate.directory_state
	if state.kind == .create { return 'Type a path…'.to_owned() }
	if state.kind == .list && state.error_message.len > 0 { return state.error_message[0].clone() }
	return 'No such file or directory'.to_owned()
}

pub fn (delegate &OpenPathDelegate) placeholder_text() arc.Arc[string] {
	return arc.new('[directory${if delegate.path_style == .unix { '/' } else { '\\' }}]filename.ext')
}

pub fn (delegate &OpenPathDelegate) separators_after_indices() []int {
	if delegate.string_matches.len > 0 && delegate.string_matches[0].string == delegate.current_dir() {
		return [0]
	}
	return []int{}
}
