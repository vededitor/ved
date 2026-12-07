// vtest vflags: -ownership
module themepreview

import math
import sync.arc

fn sample_theme() Theme {
	return Theme{
		name:        'Test Theme'
		text_colors: [17]Hsla{init: Hsla{ l: 1 }}
		all_colors:  [Swatch{ color: Hsla{ h: 0.2, s: 0.3, l: 0.4 }, name: 'text.accent', debug_text: 'accent-debug' }]
	}
}

fn test_pages_navigation_and_theme_layers() {
	theme := sample_theme()
	mut cx := PreviewContext{}
	mut preview := new_preview(mut cx)
	overview := preview.render(&theme)
	assert overview.id == 'theme-preview'
	assert overview.children[1].id == 'theme-preview-overview'
	assert overview.children[1].children.len == 5
	assert overview.children[0].children[0].selected
	assert overview.children[1].children[1].children[0].text == 'Background'
	assert overview.children[1].children[4].children[0].text == 'Elevated Surface'
	preview.select_page(.typography)
	assert preview.notifications == 1
	typography := preview.render(&theme)
	assert typography.children[1].id == 'theme-preview-typography'
	assert typography.children[1].children[0].children.len == 12
	assert typography.children[0].children[1].selected
	assert !typography.children[0].children[0].selected
	assert typography.children[0].children[1].page_action or { panic('missing action') } == .typography
}

fn test_text_contrast_and_tooltip_captures() {
	theme := sample_theme()
	mut cx := PreviewContext{}
	preview := new_preview(mut cx)
	text := preview.render_text(.background, &theme)
	assert text.children[1].children[0].children.len == 6
	assert text.children[1].children[1].children.len == 18
	assert text.children[1].children[1].children[1].text == 'Default Text (21.00)'
	assert text.children[1].children[1].children[17].text == 'Warning Text (21.00)'
	colors := preview.render_colors(.surface, &theme)
	swatch := &colors.children[1].children[0].children[0]
	assert swatch.id == 'accent-debug-preview'
	tooltip := swatch.tooltip or { panic('missing tooltip') }
	assert tooltip.name == 'text.accent' && tooltip.meta == 'accent-debug'
	assert math.abs(calculate_contrast_ratio(Hsla{}, Hsla{ l: 1 }) - 21) < 0.001
	assert calculate_contrast_ratio(Hsla{ h: 0.2, s: 0.3, l: 0.4 }, Hsla{ h: 0.2, s: 0.3, l: 0.4 }) == 1
}

fn test_item_contract_focus_and_split_reset() {
	theme := sample_theme()
	mut cx := PreviewContext{}
	mut preview := new_preview(mut cx)
	preview.select_page(.typography)
	assert preview.tab_content_text(&theme) == 'Test Theme Preview'
	assert preview.can_split() && preview.telemetry_event_text() == none
	assert to_item_events().len == 0
	first := preview.focus_handle()
	second := preview.focus_handle()
	assert arc.ptr_eq(&first, &second)
	split := preview.clone_on_split(mut cx) or { panic('missing split') }
	assert split.current_page == .overview
	assert split.focus_handle().get().id != first.get().id
	assert preview.current_page == .typography
}

struct App {
mut:
	observer ?WorkspaceObserver
}

fn (mut app App) observe_new_workspace(observer WorkspaceObserver) { app.observer = observer }

struct Workspace {
mut:
	registered bool
	active     ?ThemePreview
}

fn (mut workspace Workspace) register_open_theme_preview() { workspace.registered = true }

fn (mut workspace Workspace) add_item_to_active_pane(preview ThemePreview, destination ?int, activate bool) {
	assert destination == none && activate
	workspace.active = preview
}

fn test_workspace_observer_and_action() {
	mut app := App{}
	init(mut app)
	observer := app.observer or { panic('observer not retained') }
	mut workspace := Workspace{}
	observer.workspace_created(mut workspace)
	assert workspace.registered
	mut cx := PreviewContext{}
	open_theme_preview(mut workspace, mut cx)
	assert workspace.active != none
}

fn test_contrast_uses_the_pinned_wcag_threshold() {
	assert linear_channel(0.03928) == 0.03928 / 12.92
	channel := linear_channel(0.04)
	expected := math.pow((0.04 + 0.055) / 1.055, 2.4)
	assert math.abs(channel - expected) < 0.000000000001
	assert math.abs(channel - 0.04 / 12.92) > 0.0000001
	contrast := calculate_contrast_ratio(Hsla{ l: 0.04 }, Hsla{})
	assert math.abs(contrast - (expected + 0.05) / 0.05) < 0.000000000001
}
