// SPDX-License-Identifier: GPL-3.0-or-later
module extensionsui

import sync.arc

// Typed recipes for untranslated GPUI/ui builders. Styles retain source units;
// the native renderer consumes the tree and its callback/editor/list owners.
pub enum UiKind {
	column
	row
	div
	button
	label
	headline
	icon
	banner
	divider
	switch_
	editor
	toggle_group
	toggle_button
	list
	list_item
	uniform_picker
	highlighted_label
}

pub enum ColorRole {
	text
	muted
	disabled
	error
	border
	border_variant
	editor_background
	accent
	warning
	success
}

pub enum ButtonStyle {
	normal
	outlined
	filled
	subtle
}

pub enum Severity {
	none
	warning
	success
}

pub enum StyleFlag {
	size_full
	width_full
	flex_1
	flex_grow_1
	flex_wrap
	justify_between
	items_center
	justify_center
	overflow_x_scroll
	overflow_y_hidden
	rounded_md
	inset
	sparse
	py_px
}

pub struct UiStyle implements IClone {
pub:
	flags               []StyleFlag
	gap                 f32
	px                  ?f32
	py                  ?f32
	pt                  ?f32
	pb                  ?f32
	pl                  ?f32
	pr                  ?f32
	mt                  ?f32
	height_spacing      ?f32
	min_width_px_to_rem ?f32
	height_px_to_rem    ?f32
	border_width        f32
	border_bottom_width f32
	border              ColorRole = .border
	background          ?ColorRole
}

pub struct TextInputStyle implements IClone {
pub:
	color                ColorRole
	font_family          string
	font_features        []string
	font_fallbacks       []string
	font_weight          f32
	font_size_rem        f32       = 0.875
	line_height_relative f32       = 1.3
	background           ColorRole = .editor_background
	local_player         string
}

pub struct UiNode implements IClone {
pub:
	kind               UiKind
	id                 string
	id_index           ?int
	text               string
	icon               string
	icon_size          string
	icon_at_end        bool
	color              ColorRole
	label_size         string
	button_style       ButtonStyle
	button_size        string
	severity           Severity
	style              UiStyle
	rotation_seconds   ?int
	disabled           bool
	positions          []int
	selected           bool
	toggle             ToggleState
	selected_index     int
	auto_width         bool
	key_context_os     string
	key_contexts       []string
	children           []UiNode
	callbacks          []UiCallback
	text_styles        []TextInputStyle
	entities           []arc.Arc[Entity]
	list_count         int
	vertical_scrollbar bool
	processors         []ListProcessor
}

pub enum PageActionKind {
	filter
	provides
	focus
	retry
	version
	vim
}

pub struct PageAction implements IClone {
pub mut:
	kind      PageActionKind
	filter    ExtensionFilter
	provides  ?ExtensionProvides
	text      string
	selection ToggleState
}

pub enum CallbackKind {
	page
	docs
	clipboard
	install
}

pub struct UiCallback implements IClone, Drop {
pub mut:
	kind   CallbackKind
	action PageAction
	text   string
mut:
	runtime arc.Arc[Runtime] @[required]
	owner   []arc.Weak[Entity]
}

fn (page &ExtensionsPage) callback(action PageAction) UiCallback {
	return UiCallback{ runtime: page.runtime.clone(), owner: [page.identity.downgrade()], action: action }
}

pub fn (callback &UiCallback) invoke(selection ToggleState) {
	api := &callback.runtime.get().api
	match callback.kind {
		.page {
			mut owner := callback.owner[0].upgrade() or { return }
			defer { owner.drop() }
			mut action := callback.action.clone()
			action.selection = selection
			api.effect(Effect{ kind: .page_action, target: owner.get().id, page_action: action })
		}
		.docs {
			api.effect(Effect{ kind: .telemetry, text: 'Documentation Viewed', detail: 'Feature Upsell', strings: [callback.text.clone()] })
			api.effect(Effect{ kind: .open_url, text: callback.text.clone() })
		}
		.clipboard { api.effect(Effect{ kind: .copy_clipboard, text: callback.text.clone() }) }
		.install { api.effect(Effect{ kind: .dispatch_action, action: .install_dev_extension }) }
	}
}

@[markused]
pub fn (mut callback UiCallback) drop() {
	callback.owner = []arc.Weak[Entity]{}
	callback.action = PageAction{}
	callback.text = ''
	callback.runtime.drop()
}

pub fn (mut page ExtensionsPage) handle_action(action &PageAction) {
	match action.kind {
		.filter {
			page.filter = action.filter
			page.rebuild_displayed_extensions()
			page.scroll_to_top()
		}
		.provides { page.change_provides_filter(action.provides) }
		.focus { page.focus_extension(&action.text) }
		.retry { page.fetch_extensions(.immediate, []FetchCompletion{}) }
		.version { page.show_extension_version_list(action.text.clone()) }
		.vim {
			page.runtime.get().api.effect(Effect{ kind: .telemetry, text: 'Vim Mode Toggled', detail: 'Feature Upsell' })
			page.update_settings(action.selection, VimMutation{})
		}
	}
}

pub enum CardKind {
	dev
	installed
	remote
}

pub struct ExtensionCard implements IClone {
pub:
	kind            CardKind
	manifests       []arc.Arc[ExtensionManifest]
	metadata        []ExtensionMetadata
	repository_icon ?string
	context_openers []RemoteContextOpener
	store           []arc.Arc[Entity]
}

pub struct RemoteContextOpener implements IClone, Drop {
mut:
	runtime arc.Arc[Runtime] @[required]
	page    arc.Weak[Entity] @[required]
}

pub fn (opener &RemoteContextOpener) open(extension_id string, authors string) ?UiNode {
	mut page := opener.page.upgrade() or { return none }
	defer { page.drop() }
	return render_remote_extension_context_menu(&opener.runtime, &page, extension_id, authors)
}

@[markused]
pub fn (mut opener RemoteContextOpener) drop() {
	opener.page.drop()
	opener.runtime.drop()
}

pub struct ListProcessor implements IClone, Drop {
mut:
	runtime arc.Arc[Runtime] @[required]
	page    arc.Weak[Entity] @[required]
}

pub fn (processor &ListProcessor) render(start int, end int) []ExtensionCard {
	mut page := processor.page.upgrade() or { return []ExtensionCard{} }
	defer { page.drop() }
	mut cards := processor.runtime.get().api.render_cards(page.get().id, start, end)
	mut result := []ExtensionCard{}
	for cards.len > 0 { result << cards.pop() }
	drop_owned(cards)
	result.reverse_in_place()
	return result
}

@[markused]
pub fn (mut processor ListProcessor) drop() {
	processor.page.drop()
	processor.runtime.drop()
}
