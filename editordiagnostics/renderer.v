// SPDX-License-Identifier: GPL-3.0-or-later
module editordiagnostics

import sync.arc

pub interface DiagnosticRenderer {
	render_group(group DiagnosticGroup, buffer_id u64, snapshot arc.Arc[NativeHandle], editor arc.Weak[NativeHandle], language_registry []arc.Arc[NativeHandle], mut host Host) []BlockProperties
	render_hover(group DiagnosticGroup, range PointRange, buffer_id u64, language_registry []arc.Arc[NativeHandle], mut host Host) ?arc.Arc[NativeHandle]
	open_link(mut editor EditorState, link string, mut host Host)
mut:
	drop()
}

pub struct RendererOwner implements Drop {
	values []DiagnosticRenderer
}

@[markused]
fn (mut owner RendererOwner) drop() {
	for owner.values.len > 0 {
		value := owner.values.pop()
		drop_owned(value)
	}
	unsafe { owner.values.free() }
}

pub fn (owner &RendererOwner) render_group(group DiagnosticGroup, buffer_id u64, snapshot arc.Arc[NativeHandle], editor arc.Weak[NativeHandle], language_registry []arc.Arc[NativeHandle], mut host Host) []BlockProperties {
	return owner.values[0].render_group(group, buffer_id, snapshot, editor, language_registry, mut host)
}

pub fn (owner &RendererOwner) render_hover(group DiagnosticGroup, range PointRange, buffer_id u64, language_registry []arc.Arc[NativeHandle], mut host Host) ?arc.Arc[NativeHandle] {
	return owner.values[0].render_hover(group, range, buffer_id, language_registry, mut host)
}

pub fn (owner &RendererOwner) open_link(mut editor EditorState, link string, mut host Host) {
	owner.values[0].open_link(mut editor, link, mut host)
}

pub fn set_diagnostic_renderer(renderer DiagnosticRenderer, mut host Host) {
	host.set_global_renderer(arc.new(RendererOwner{ values: [renderer] }))
}

pub fn global(mut host Host) ?arc.Arc[RendererOwner] { return host.global_renderer() }
