// vtest vflags: -ownership
module uialertmodal

import modules.ui.componentpreview as cp
import modules.gpui.geometry
import sync.arc
import modules.ui.uimodal

fn test_empty_and_default_sections() {
	empty := new('empty').render()
	assert empty.root.id == 'empty'
	assert empty.root.properties['width'] == '440px'
	assert empty.root.properties['elevation'] == '3'
	assert empty.root.properties['background'] == 'elevated_surface_background'
	assert empty.root.properties['overflow'] == 'hidden'
	assert empty.root.children.len == 0
	assert empty.focus == none && empty.handlers.len == 0
	mut modal := new('question').title('Continue?'.to_owned()).primary_action('Proceed'.to_owned())
	modal.extend([cp.Node{text: 'first'.to_owned()}, cp.Node{text: 'second'.to_owned()}])
	view := modal.render()
	assert view.root.children.len == 3
	assert view.root.children[0].children[0].kind == 'headline'
	assert view.root.children[0].children[0].text == 'Continue?'
	assert view.root.children[1].properties['color'] == 'muted'
	assert view.root.children[1].children[0].text == 'first'
	assert view.root.children[1].children[1].text == 'second'
	footer := &view.root.children[2]
	assert footer.children[0].text == 'Cancel'
	assert footer.children[0].properties['color'] == 'muted'
	assert footer.children[1].id == 'Proceed' && footer.children[1].text == 'Proceed'
}

fn test_dismiss_only_and_explicit_empty_label() {
	view := new('question').dismiss_label('Back'.to_owned()).render()
	assert view.root.children.len == 1
	assert view.root.children[0].children[0].text == 'Back'
	assert view.root.children[0].children[1].text == 'OK'
	blank := new('blank').primary_action('').render()
	assert blank.root.children[0].children[1].text == ''
}

fn test_custom_sections_override_title_and_actions() {
	view := new('dialog').title('unused').header(cp.Node{kind: 'banner'.to_owned()})
		.footer(cp.Node{kind: 'custom'.to_owned()}).dismiss_label('unused')
		.width(geometry.relative(0.625)).render()
	assert view.root.children.len == 2
	assert view.root.children[0].kind == 'banner'
	assert view.root.children[1].kind == 'custom'
	assert view.width.fraction == f32(0.625)
	assert view.root.properties['width'] == '62.5%'
}

struct Host {
mut:
	calls []u64
}

fn (mut h Host) invoke(id u64, action &string, payload u64) ! {
	assert *action == 'Confirm' && payload == 42
	h.calls << id
}

fn release(_ u64) {}

fn consume(view RenderedAlert) {
	drop_owned(view)
}

fn test_focus_and_ordered_actions_are_retained() ! {
	focus := arc.new(uimodal.NativeLease{id: 7, release: release})
	first := arc.new(uimodal.NativeLease{id: 1, release: release})
	view := new('focus').key_context('Alert'.to_owned()).track_focus(&focus)
		.on_action('Confirm'.to_owned(), first.clone())
		.on_action('Cancel', arc.new(uimodal.NativeLease{id: 2, release: release}))
		.on_action('Confirm', arc.new(uimodal.NativeLease{id: 3, release: release})).render()
	assert view.root.properties['key_context'] == 'Alert'
	assert focus.strong_count() == 2 && first.strong_count() == 2
	mut host := Host{}
	action := 'Confirm'
	view.dispatch(&action, 42, mut host)!
	view.dispatch(&action, 42, mut host)!
	assert host.calls == [u64(1), 3, 1, 3]
	consume(view)
	assert focus.strong_count() == 1 && first.strong_count() == 1
}

fn test_registered_preview() {
	data := cp.init_components([cp.new_component_fn(component)])
	registry := data.snapshot()
	item := &registry.components[0]
	assert item.name == 'AlertModal' && item.scope == 'Notification'
	assert item.status == .work_in_progress
	assert item.description == description()
	mut host := cp.Host{}
	page := item.preview(mut host)
	assert page.children.len == 2
	basic := &page.children[0].children[0].children[0]
	assert basic.id == 'simple-modal'
	assert basic.children[2].children[1].text == 'Leave Call'
	custom := &page.children[1].children[0].children[0]
	assert custom.properties['width'] == '40rem'
	assert custom.children[0].children[0].children[1].text == 'Unrecognized Workspace'
	assert custom.children[1].children[1].children.len == 4
	assert custom.children[2].children[0].id == 'trust-parent'
	assert custom.children[2].children[1].children[1].properties['style'] == 'filled'
}
