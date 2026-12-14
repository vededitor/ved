// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.ui.buttonlike
import modules.agent.contexttoolregistry
import modules.project.devcontainerapi
import modules.extensions.extensionmanifest
import modules.gpui.gpuispring
import modules.gpui.gpuisvg
import modules.gpui.keymapcontext
import modules.llm.languagemodelrequest
import modules.project.lspcodelens
import modules.project.lspdocumentlinks
import modules.foundation.relpath
import modules.remote.remotetransport
import modules.settings.sandboxsettingspage
import modules.settings.settingsinput
import sync.arc
import modules.ui.tabularparser
import modules.theme.themecolors
import modules.theme.themeselector
import modules.ui.uibutton
import modules.ui.uilistitem
import modules.vim.vimdigraph
import modules.extensions.wasmhostv010

fn main() {
	check_parsing_and_extensions() or { panic(err) }
	check_remote_and_language_services() or { panic(err) }
	check_theme_ui()
	check_settings_ui() or { panic(err) }
	check_animation_and_digraphs()
	println('All 20 after-400 batch-13 translations passed the combined example.')
}

fn check_parsing_and_extensions() ! {
	snapshot := tabularparser.new_snapshot('h\nv')!
	table := tabularparser.from_buffer_with_delimiter(&snapshot, `,`)
	assert table.rows[0].cells[0].content == 'v'
	assert table.rows[0].cells[0].source_text() or { '' } == 'v'
	context_text := 'Editor mode=normal'
	key := 'Editor'
	context := keymapcontext.parse_context(&context_text)!
	assert context.contains(&key)
	toml_text := 'id="demo"\nname="Demo"\nversion="1.0.0"\nschema_version=1'
	manifest := extensionmanifest.parse_manifest(&toml_text)!
	assert manifest.id.text() == 'demo'
	assert !manifest.allow_remote_load()
	config := devcontainerapi.default_config()
	assert config.config_path == '.devcontainer/devcontainer.json'
}

fn check_remote_and_language_services() ! {
	remote_output := 'Linux x86_64'
	remote := remotetransport.parse_platform(&remote_output)!
	assert remote.os == .linux
	server := 'local'
	tool := 'read'
	assert contexttoolregistry.mcp_tool_id(&server, &tool) == 'mcp:local:read'
	lens_old := lspcodelens.new_version(1)
	lens_new := lspcodelens.new_version(2)
	assert lens_new.changed_since(&lens_old)
	link_old := lspdocumentlinks.new_version(1)
	link_new := lspdocumentlinks.new_version(2)
	assert link_new.changed_since(&link_old)
	request := languagemodelrequest.LanguageModelRequest{ max_output_tokens: u64(50) }
	assert request.effective_max_output_tokens(u64(100)) or { panic('missing limit') } == 50
	http_request := wasmhostv010.HttpRequest{ url: 'https://example.com', body: 'payload'.bytes() }
	native_request := wasmhostv010.convert_request(&http_request, validate_example_request)!
	assert native_request.body.bytestr() == 'payload'
	assert http_request.url == 'https://example.com'
	assert wasmhostv010.http_method_from(.get) == 'GET'
}

// Supply the native request-builder boundary for this fixed example fixture.
fn validate_example_request(request &wasmhostv010.NativeRequest) ! {
	if request.url != 'https://example.com' || request.method != 'GET' {
		return error('unexpected HTTP request fixture')
	}
}

fn check_theme_ui() {
	colors := themecolors.ThemeColors{
		ghost_element_selected: themecolors.Hsla{ h: 0.6, s: 0.8, l: 0.4, a: 1 }
		border_focused:         themecolors.Hsla{ h: 0.6, s: 0.9, l: 0.6, a: 1 }
	}
	app := themecolors.new_app(themecolors.new_theme_styles(colors))
	assert themecolors.all_theme_colors(&app).len == 112
	selected_color := app.colors().color(.ghost_element_selected)
	border_color := app.colors().color(.border_focused)
	base_theme := buttonlike.Theme{ border_focused: ui_color(border_color) }
	list_theme := uilistitem.Theme{ Theme: base_theme, ghost_element_selected: ui_color(selected_color) }
	mut runtime := themeselector.Runtime{
		settings: themeselector.ThemeSettings{ theme: themeselector.ThemeSelection{ name: 'Dark' } }
		registry: [arc.new(themeselector.Theme{ name: 'Dark' }),
			arc.new(themeselector.Theme{ name: 'Light', appearance: .light })]
	}
	owner := arc.new(themeselector.SelectorToken{ id: 42 })
	initial_name := 'Dark'
	initial := runtime.get_theme(&initial_name) or { panic(err) }
	mut delegate := themeselector.new_delegate(owner.downgrade(), arc.new(themeselector.FileSystem{}), none, initial, &runtime)
	delegate.set_selected_index(1, mut runtime)
	assert runtime.settings.theme.name == 'Light'
	selected := delegate.render_match(1, true) or { panic('missing theme row') }
	context := uibutton.RenderContext{ theme: base_theme }
	button := uibutton.new_button('theme', selected.text.clone()).aria_role(.combobox).toggle_state(true).render(&context)
	assert button.label == 'Light'
	assert button.base.accessibility.value or { '' } == 'Light'
	// Node has no Clone, and current V field extraction retains parent cleanup.
	// Keep the whole button owner and transfer an independent label node.
	list := uilistitem.new_item('theme-row').child(buttonlike.label(button.label.clone())).inset(true).focused(true).toggle_state(true).render(&list_theme)
	assert list.content.len == 1
	assert list.content[0].text == 'Light'
	assert (list.inner.background or { panic('selected background') }).h == selected_color.h
	delegate.revert_theme(mut runtime)
	assert runtime.settings.theme.name == 'Dark'
}

fn ui_color(color themecolors.Hsla) buttonlike.Hsla {
	return buttonlike.hsla(color.h, color.s, color.l, color.a)
}

fn check_settings_ui() ! {
	path_text := 'a/./b'
	path := relpath.buffer_from_str(&path_text)!
	assert path.text() == 'a/b'
	requested_path := '/project/${path.text()}'
	store := sandboxsettingspage.SettingsStore{
		raw_permissions: sandboxsettingspage.Permissions{
			write_paths: [sandboxsettingspage.GrantedWritePath{ requested: requested_path.clone() }]
		}
	}
	window := sandboxsettingspage.new_window(7)
	page := sandboxsettingspage.render_sandbox_settings_page(&window, &store, 'https://zed.dev/docs/sandbox')
	assert page.switches.len == 4
	row := &page.sections[1].rows[0]
	initial_text := if row.initial_text != none {
		row.initial_text.clone()
	} else {
		panic('missing requested path')
	}
	field_id := row.id.clone()
	mut host := settingsinput.FieldHost{}
	field := settingsinput.new_field(field_id.clone()).with_initial_text(initial_text).with_buffer_font().render(mut host)
	assert field.use_buffer_font
	assert host.text(&field_id) or { '' } == requested_path
}

fn check_animation_and_digraphs() {
	state := gpuispring.new_config(100, 20, 1).step(gpuispring.SpringState{}, 1, 0)
	assert state.position == 0
	pose := gpuisvg.translate(gpuisvg.Point{ x: f32(state.position), y: 4 })
	matrix := pose.into_matrix(gpuisvg.Point{}, 2)
	assert matrix.x == 0
	assert matrix.y == 8
	assert vimdigraph.default_count() == 1363
	assert vimdigraph.lookup(`f`, `f`) or { panic('missing digraph') } == 0xfb00
}
