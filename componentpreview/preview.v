module componentpreview

import sync.arc
import encoding.utf8

pub enum ComponentStatus {
	deprecated
	engineering_ready
	live
	work_in_progress
}

pub enum EntryKind {
	all_components
	separator
	component
	section_header
}

pub enum ItemEvent {
	update_tab
	close
	edit
}

pub struct PreviewPage implements IClone {
pub:
	all_components bool = true
	component_id   string
}

pub struct ActivePageId implements IClone {
pub:
	value string
}

pub fn default_active_page_id() ActivePageId { return ActivePageId{ value: 'AllComponents' } }

pub fn active_page_id_from(id string) ActivePageId { return ActivePageId{ value: id } }

pub struct Node implements IClone {
pub:
	kind         string
	id           string
	text         string
	properties   map[string]string
	children     []Node
	highlights   []int
	action       string
	action_value string
}

pub struct ComponentMetadata implements IClone {
pub:
	id                 string
	name               string
	scopeless_name     string
	sort_name          string
	scope              string
	description        string
	status             ComponentStatus = .live
	status_description string
	preview            fn (mut Host) Node = missing_preview
}

fn missing_preview(mut _host Host) Node { return Node{ kind: 'external_component_preview' } }

pub struct PreviewEntry implements IClone {
pub:
	kind      EntryKind
	component ComponentMetadata
	positions ?[]int
	title     string
}

pub fn entry_from_component(component ComponentMetadata) PreviewEntry {
	return PreviewEntry{ kind: .component, component: component }
}

pub fn entry_from_header(title string) PreviewEntry {
	return PreviewEntry{ kind: .section_header, title: title }
}

pub struct Registry implements IClone {
pub:
	components []ComponentMetadata
}

pub struct Project {
pub:
	id u64
}

pub struct LanguageRegistry {
pub:
	id u64
}

pub struct UserStore {
pub:
	id u64
}

pub struct Workspace {
pub:
	id          u64
	database_id ?u64
}

pub struct Dependencies {
pub:
	workspace arc.Weak[Workspace]
	project   arc.Arc[Project]
	languages arc.Arc[LanguageRegistry]
	users     arc.Arc[UserStore]
}

pub fn (deps &Dependencies) clone() Dependencies {
	return Dependencies{ workspace: deps.workspace.clone(), project: deps.project.clone(), languages: deps.languages.clone(), users: deps.users.clone() }
}

pub struct AppState {
pub:
	registry  Registry
	languages arc.Arc[LanguageRegistry]
	users     arc.Arc[UserStore]
}

pub struct Toast implements IClone {
pub:
	text         string
	icon         string
	icon_size    string
	color        string
	action_label string
	action_url   string
}

pub struct Host {
pub mut:
	registered_app         ?arc.Arc[AppState]
	registered_kind        string
	observe_new_workspaces bool
	registered_actions     map[u64]bool
	next_focus             u64
	focused                u64
	notify_count           int
	item_events            []ItemEvent
	added_items            []ComponentPreview
	toasts                 []Toast
	opened_urls            []string
	errors                 []string
	fail_input_creation    bool
}

// Native registry, window, workspace and scheduler callbacks are typed adapters.
// init retains AppState strongly; each preview retains a weak workspace handle.
pub fn init(app_state arc.Arc[AppState], mut host Host) {
	host.registered_kind = 'ComponentPreview'
	host.registered_app = app_state
	host.observe_new_workspaces = true
}

pub fn observe_workspace(workspace &Workspace, mut host Host) {
	if host.observe_new_workspaces { host.registered_actions[workspace.id] = true }
}

pub fn open_component_preview(workspace arc.Arc[Workspace], project arc.Arc[Project], mut host Host) ! {
	if workspace.get().id !in host.registered_actions {
		return error('OpenComponentPreview action is not registered')
	}
	state := (host.registered_app or { return error('AppState missing') }).clone()
	deps := Dependencies{ workspace: workspace.downgrade(), project: project, languages: state.get().languages.clone(), users: state.get().users.clone() }
	item := new(&state.get().registry, deps, none, none, mut host)!
	host.added_items << item
}

pub struct ComponentPreview implements Owned {
pub mut:
	active_page           PreviewPage
	reset_key             u64
	component_list_len    int
	component_list_scroll ?int
	entries               []PreviewEntry
	component_map         map[string]ComponentMetadata
	components            []ComponentMetadata
	cursor_index          int
	filter_editor_text    string
	filter_text           string
	preview_focus         u64
	filter_focus          u64
	nav_scroll_item       ?int
	dependencies          Dependencies
	workspace_id          ?u64
}

pub fn new(registry &Registry, dependencies Dependencies, selected_index ?int, active_page ?PreviewPage, mut host Host) !ComponentPreview {
	if host.fail_input_creation { return error('native InputField construction failed') }
	mut components := registry.components.clone()
	components.sort(a.sort_name < b.sort_name)
	mut component_map := map[string]ComponentMetadata{}
	for component in components { component_map[component.id.clone()] = component.clone() }
	host.next_focus++
	filter_focus := host.next_focus
	host.next_focus++
	mut preview := ComponentPreview{ active_page: active_page or { PreviewPage{} }, component_list_len: components.len, component_map: component_map, components: components, cursor_index: selected_index or { 0 }, preview_focus: host.next_focus, filter_focus: filter_focus, dependencies: dependencies }
	if preview.cursor_index > 0 { preview.scroll_to_preview(preview.cursor_index, mut host) }
	preview.update_component_list(mut host)
	host.focused = preview.filter_focus
	return preview
}

pub fn (preview &ComponentPreview) active_page_id() ActivePageId {
	return if preview.active_page.all_components {
		default_active_page_id()
	} else {
		active_page_id_from(preview.active_page.component_id.clone())
	}
}

pub fn (mut preview ComponentPreview) scroll_to_preview(index int, mut host Host) {
	preview.component_list_scroll = index
	preview.cursor_index = index
	host.notify_count++
}

pub fn (mut preview ComponentPreview) set_active_page(page PreviewPage, mut host Host) {
	if preview.active_page == page {
		// Force the current preview page to render again
		preview.reset_key++
	} else {
		preview.active_page = page
		host.item_events << ItemEvent.update_tab
	}
	host.notify_count++
}

fn lowercase(text &string) string { return utf8.to_lower(*text) }

pub fn (preview &ComponentPreview) filtered_components() []ComponentMetadata {
	if preview.filter_text.len == 0 { return preview.components.clone() }
	filter := lowercase(&preview.filter_text)
	mut result := []ComponentMetadata{}
	for component in preview.components {
		if lowercase(&component.name).contains(filter) || lowercase(&component.scope).contains(filter) || lowercase(&component.description).contains(filter) {
			result << component.clone()
		}
	}
	return result
}

pub fn (preview &ComponentPreview) scope_ordered_entries() []PreviewEntry {
	mut groups := map[string][]PreviewEntry{}
	filter := lowercase(&preview.filter_text)
	for component in preview.components {
		mut positions := ?[]int(none)
		if preview.filter_text.len != 0 {
			// let full_component_name = component.name();
			lowered_name := lowercase(&component.scopeless_name)
			lowered_scope := lowercase(&component.scope)
			lowered_description := lowercase(&component.description)
			if index := lowered_name.index(filter) {
				end := index + filter.len
				if end <= component.scopeless_name.len {
					mut found := []int{}
					for i in index .. end {
						if (component.scopeless_name[i] & 0xc0) != 0x80 { found << i }
					}
					if found.len > 0 { positions = found }
				}
			}
			if !lowered_name.contains(filter) && !lowered_scope.contains(filter) && !lowered_description.contains(filter) {
				continue
			}
		}
		entry := PreviewEntry{ kind: .component, component: component.clone(), positions: positions }
		mut group := groups[component.scope] or { []PreviewEntry{} }
		group << entry
		groups[component.scope.clone()] = group
	}
	// Sort the components in each group
	mut entries := []PreviewEntry{}
	// Always show all components first
	entries << PreviewEntry{ kind: .all_components }
	mut scopes := groups.keys().filter(it != 'None' && it != '')
	scopes.sort()
	for scope in scopes {
		mut group := (groups[scope] or { continue }).clone()
		if group.len == 0 { continue }
		group.sort(a.component.sort_name < b.component.sort_name)
		entries << PreviewEntry{ kind: .separator }
		entries << entry_from_header(scope.clone())
		entries << group
	}
	// Add uncategorized components last
	for key in ['None', ''] {
		if key !in groups { continue }
		mut group := (groups[key] or { continue }).clone()
		if group.len == 0 { continue }
		group.sort(a.component.sort_name < b.component.sort_name)
		entries << PreviewEntry{ kind: .separator }
		entries << entry_from_header('Uncategorized')
		entries << group
	}
	return entries
}

pub fn (mut preview ComponentPreview) update_component_list(mut host Host) {
	entries := preview.scope_ordered_entries()
	if entries.len > 0 { preview.nav_scroll_item = 0 }
	filtered := preview.filtered_components()
	if preview.filter_text.len > 0 && !preview.active_page.all_components {
		visible := filtered.any(it.id == preview.active_page.component_id)
		if !visible {
			if filtered.len > 0 {
				preview.set_active_page(PreviewPage{ all_components: false, component_id: filtered[0].id.clone() }, mut host)
			} else {
				preview.set_active_page(PreviewPage{}, mut host)
			}
		}
	}
	preview.component_list_len = entries.len
	preview.component_list_scroll = none
	preview.entries = entries
	host.item_events << ItemEvent.update_tab
}

pub fn (preview &ComponentPreview) render_sidebar_entry(index int, entry &PreviewEntry) Node {
	match entry.kind {
		.component {
			mut positions := []int{}
			if entry.positions != none {
				lowered := lowercase(&entry.component.scopeless_name)
				filter := lowercase(&preview.filter_text)
				if start := lowered.index(filter) {
					for i in start .. start + filter.len { positions << i }
				}
			}
			selected := !preview.active_page.all_components && preview.active_page.component_id == entry.component.id
			return Node{
				kind:         'list_item'
				id:           index.str()
				text:         entry.component.scopeless_name.clone()
				highlights:   positions
				properties:   {
					'selectable': 'true'
					'selected':   selected.str()
					'inset':      'true'
				}
				action:       'select_component'
				action_value: entry.component.id.clone()
			}
		}
		.all_components {
			return Node{
				kind:       'list_item'
				id:         index.str()
				text:       'All Components'
				properties: {
					'selectable': 'true'
					'selected':   preview.active_page.all_components.str()
					'inset':      'true'
				}
				action:     'select_all'
			}
		}
		.section_header {
			return Node{
				kind:       'list_subheader'
				text:       entry.title.clone()
				properties: {
					'inset': 'true'
				}
			}
		}
		.separator {
			return Node{
				kind:       'list_item'
				id:         index.str()
				properties: {
					'disabled': 'true'
				}
				children:   [Node{
					kind:       'divider'
					properties: {
						'width':     'full'
						'padding_y': '2'
						'direction': 'horizontal'
					}
				}]
			}
		}
	}
}

pub fn (preview &ComponentPreview) render_scope_header(_index int, title string) Node {
	return Node{
		kind:       'horizontal'
		properties: {
			'width':  'full'
			'height': '10'
		}
		children:   [Node{
			kind:       'headline'
			text:       title
			properties: {
				'size': 'xsmall'
			}
		}, Node{ kind: 'divider' }]
	}
}

pub fn (preview &ComponentPreview) render_preview(component &ComponentMetadata, mut host Host) Node {
	// Build the content container
	mut headline := []Node{len: 0}
	headline << Node{ kind: 'label', text: component.scopeless_name.clone() }
	if component.scope != 'None' && component.scope != '' {
		headline << Node{
			kind:       'label'
			text:       '(${component.scope})'
			properties: {
				'opacity': '0.5'
			}
		}
	}
	return Node{
		kind:       'vertical'
		properties: {
			'padding_y': '2'
		}
		children:   [
			Node{
				kind:       'vertical'
				properties: {
					'border':       '1'
					'border_color': 'border'
					'rounded':      'small'
					'width':        'full'
					'gap':          '4'
					'padding_y':    '4'
					'padding_x':    '6'
					'flex':         'none'
				}
				children:   [Node{
					kind:       'vertical'
					properties: {
						'gap': '1'
					}
					children:   [
						Node{
							kind:       'horizontal'
							properties: {
								'gap':       '1'
								'text_size': 'xl'
							}
							children:   headline
						},
						Node{
							kind:       'label'
							text:       component.description.clone()
							properties: {
								'text_size': 'ui_small'
								'color':     'text_muted'
								'max_width': '600'
							}
						},
					]
				}]
			},
			component.preview(mut host),
		]
	}
}

pub fn (preview &ComponentPreview) render_all_components(mut host Host) Node {
	mut children := []Node{}
	if preview.filtered_components().len == 0 && preview.filter_text.len > 0 {
		children << Node{
			kind:       'empty_state'
			text:       "No components matching '${preview.filter_text}'."
			properties: {
				'size':    'full'
				'items':   'center'
				'justify': 'center'
				'color':   'text_muted'
			}
		}
	} else {
		mut rows := []Node{}
		for index, entry in preview.entries {
			rows << match entry.kind {
				.component { preview.render_preview(&entry.component, mut host) }
				.section_header { preview.render_scope_header(index, entry.title.clone()) }
				else {
					Node{
						kind:       'spacer'
						properties: {
							'width':  'full'
							'height': '0'
						}
					}
				}
			}
		}
		children << Node{
			kind:       'virtual_list'
			properties: {
				'flex_grow': '1'
				'sizing':    'auto'
				'alignment': 'top'
				'overdraw':  '1500'
			}
			children:   rows
		}
	}
	return Node{
		kind:       'vertical'
		id:         'component-list'
		properties: {
			'padding_x':   '8'
			'padding_top': '4'
			'size':        'full'
		}
		children:   children
	}
}

pub fn (mut preview ComponentPreview) render_component_page(component_id &string, mut host Host) Node {
	if component := preview.component_map[*component_id] {
		page := new_page(component.clone(), preview.reset_key)
		return Node{
			kind:       'vertical'
			id:         'render-component-page'
			properties: {
				'flex': '1'
			}
			children:   [page.render(mut host)]
		}
	}
	return Node{
		kind:       'empty_state'
		text:       'Component not found'
		properties: {
			'size':    'full'
			'items':   'center'
			'justify': 'center'
		}
	}
}

pub fn (preview &ComponentPreview) test_status_toast(mut host Host) {
	if _workspace := preview.dependencies.workspace.upgrade() {
		host.toasts << Toast{ text: '`zed/new-notification-system` created!', icon: 'git_branch', icon_size: 'small', color: 'muted', action_label: 'Open Pull Request', action_url: 'https://github.com/' }
	}
}

pub fn (mut preview ComponentPreview) render(mut host Host) Node {
	// TODO: move this into the struct
	current_filter := preview.filter_editor_text.clone()
	if current_filter != preview.filter_text {
		preview.filter_text = current_filter
		preview.update_component_list(mut host)
	}
	entries := preview.scope_ordered_entries()
	mut sidebar := []Node{}
	for index, entry in entries { sidebar << preview.render_sidebar_entry(index, &entry) }
	active := preview.active_page.clone()
	content := if active.all_components {
		preview.render_all_components(mut host)
	} else {
		preview.render_component_page(&active.component_id, mut host)
	}
	return Node{
		kind:       'horizontal'
		id:         'component-preview'
		properties: {
			'key_context': 'ComponentPreview'
			'items':       'start'
			'overflow':    'hidden'
			'size':        'full'
			'focus':       preview.preview_focus.str()
			'background':  'editor_background'
		}
		children:   [
			Node{
				kind:       'vertical'
				properties: {
					'height':       'full'
					'border_right': '1'
					'border_color': 'border'
				}
				children:   [
					Node{
						kind:       'uniform_list'
						id:         'component-nav'
						properties: {
							'size':             'full'
							'padding':          '2.5'
							'width':            '231'
							'height':           'full'
							'flex':             '1'
							'scrollbar':        'vertical'
							'track_background': 'editor_background'
						}
						children:   sidebar
					},
					Node{
						kind:       'button'
						id:         'toast-test'
						text:       'Launch Toast'
						properties: {
							'full_width':   'true'
							'padding':      '2.5'
							'border_top':   '1'
							'border_color': 'border'
						}
						action:     'test_toast'
					},
				]
			},
			Node{
				kind:       'vertical'
				properties: {
					'flex': '1'
					'size': 'full'
				}
				children:   [
					Node{
						kind:       'input'
						text:       preview.filter_editor_text.clone()
						properties: {
							'placeholder':   'Find components or usages…'
							'padding':       '2'
							'width':         'full'
							'border_bottom': '1'
							'border_color':  'border'
							'focus':         preview.filter_focus.str()
						}
					},
					Node{
						kind:       'content_area'
						id:         'content-area'
						properties: {
							'flex':       '1'
							'overflow_y': 'scroll'
						}
						children:   [content]
					},
				]
			},
		]
	}
}

pub fn (mut preview ComponentPreview) activate(node &Node, mut host Host) {
	match node.action {
		'select_component' {
			preview.set_active_page(PreviewPage{ all_components: false, component_id: node.action_value.clone() }, mut host)
		}
		'select_all' { preview.set_active_page(PreviewPage{}, mut host) }
		'test_toast' {
			preview.test_status_toast(mut host)
			host.notify_count++
		}
		else {}
	}
}

pub fn (preview &ComponentPreview) focus_handle() u64 { return preview.preview_focus }

pub fn (preview &ComponentPreview) tab_content_text() string { return 'Component Preview' }

pub fn (preview &ComponentPreview) telemetry_event_text() ?string { return none }

pub fn (preview &ComponentPreview) show_toolbar() bool { return false }

pub fn (preview &ComponentPreview) can_split() bool { return true }

pub fn (preview &ComponentPreview) clone_on_split(mut host Host) ?ComponentPreview {
	registry := Registry{ components: preview.components.clone() }
	return new(&registry, preview.dependencies.clone(), preview.cursor_index, preview.active_page.clone(), mut host) or {
		host.errors << 'Failed to clone component preview: ${err}'
		none
	}
}

pub fn to_item_events(event ItemEvent, callback fn (ItemEvent)) { callback(event) }

pub fn (mut preview ComponentPreview) added_to_workspace(workspace &Workspace, mut host Host) {
	preview.workspace_id = workspace.database_id
	host.focused = preview.filter_focus
}

pub fn serialized_item_kind() string { return 'ComponentPreview' }

pub fn (preview &ComponentPreview) should_serialize(event ItemEvent) bool {
	return event == .update_tab
}
