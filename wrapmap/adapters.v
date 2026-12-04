// SPDX-License-Identifier: GPL-3.0-or-later
module wrapmap

import sync.arc

pub struct Font implements IClone {
pub:
	family   string
	features []string
	fallback []string
	weight   int
	italic   bool
}

pub struct LineFragment implements Owned, IClone {
pub:
	text       string
	is_element bool
	width      f32
	len_utf8   int
}

pub struct Replacement implements Copy {
pub:
	present bool
	value   rune
}

pub struct OptionalWidth implements Copy {
pub:
	present bool
	value   f32
}

pub struct Boundary implements Copy {
pub:
	ix          int
	next_indent u32
}

pub struct WrapRequest implements Owned {
pub:
	font_id    u64
	font_size  f32
	fragments  []LineFragment
	wrap_width f32
	adjustment IndentAdjustment
}

// Each callback is an external sibling/native service, not wrap-map policy.
pub struct Services implements Owned {
pub:
	resource            arc.Arc[NativeResource]                                 = arc.new(NativeResource{})
	resolve_font        fn (&NativeResource, &Font) !u64                        = missing_font
	layout_width        fn (&NativeResource, u64, f32, rune) !f32               = missing_width
	is_invisible        fn (&NativeResource, rune) !bool                        = missing_invisible
	standalone_grapheme fn (&NativeResource, &string, int, int) !bool           = missing_grapheme
	replacement         fn (&NativeResource, rune) !Replacement                 = missing_replacement
	wrap_line           fn (&NativeResource, WrapRequest) ![]Boundary           = missing_wrap
	compose_patch       fn (&NativeResource, &WrapPatch, &WrapPatch) !WrapPatch = default_compose
	dispatch            fn (&NativeResource, Work, u64) !Dispatch               = missing_dispatch
	poll_task           fn (&NativeResource, &Task) !PollResult                 = missing_poll
	yield_now           fn (&NativeResource) ! = missing_yield
	notify              fn (&NativeResource) ! = missing_notify
}

fn missing_font(_ &NativeResource, _ &Font) !u64 {
	return error('wrapmap: connect TextSystem.resolve_font')
}

fn missing_width(_ &NativeResource, _ u64, _ f32, _ rune) !f32 {
	return error('wrapmap: connect TextSystem.layout_width')
}

fn missing_invisible(_ &NativeResource, _ rune) !bool {
	return error('wrapmap: connect invisibles.is_invisible')
}

fn missing_grapheme(_ &NativeResource, _ &string, _ int, _ int) !bool {
	return error('wrapmap: connect invisibles.is_standalone_grapheme')
}

fn missing_replacement(_ &NativeResource, _ rune) !Replacement {
	return error('wrapmap: connect invisibles.replacement')
}

fn missing_wrap(_ &NativeResource, _ WrapRequest) ![]Boundary {
	return error('wrapmap: connect LineWrapper.wrap_line')
}

fn missing_dispatch(_ &NativeResource, _ Work, _ u64) !Dispatch {
	return error('wrapmap: connect background executor and block_with_timeout')
}

fn missing_poll(_ &NativeResource, _ &Task) !PollResult {
	return error('wrapmap: connect pending wrapping task result')
}

fn missing_yield(_ &NativeResource) ! { return error('wrapmap: connect executor yield_now') }

fn missing_notify(_ &NativeResource) ! { return error('wrapmap: connect GPUI notify') }

pub struct Task implements Owned, Drop {
pub:
	resource arc.Arc[NativeResource] = arc.new(NativeResource{})
	id       u64
	cancel   fn (&NativeResource, u64) = no_cancel
	// Optional completed output is useful for executors that defer only delivery.
pub mut:
	outputs []WorkResult
mut:
	active bool = true
}

fn no_cancel(_ &NativeResource, _ u64) {}

@[markused]
pub fn (mut task Task) drop() {
	if !task.active { return }
	task.active = false
	task.cancel(task.resource.get(), task.id)
	task.resource.drop()
	for i in 0 .. task.outputs.len { task.outputs[i].drop() }
	task.outputs = []WorkResult{}
}

pub struct Dispatch implements Owned, Drop {
pub mut:
	results []WorkResult
	tasks   []Task
}

pub struct PollResult implements Owned, Drop {
pub mut:
	results []WorkResult
}

pub struct WorkResult implements Owned, Drop {
pub mut:
	snapshot WrapSnapshot
	edits    WrapPatch
}

@[markused]
pub fn (mut result WorkResult) drop() {
	result.snapshot.drop()
	result.edits = WrapPatch{}
}

pub struct PendingEdit implements Owned, IClone, Drop {
pub mut:
	snapshot TabSnapshot
	edits    []TabEdit
}

@[markused]
pub fn (mut edit PendingEdit) drop() {
	edit.snapshot.drop()
	edit.edits = []TabEdit{}
}

pub struct Work implements Owned, Drop {
pub mut:
	snapshot WrapSnapshot
	pending  []PendingEdit
	font     Font
pub:
	width     f32
	indent    SoftWrapIndent
	font_size f32
	services  arc.Arc[Services]
mut:
	closed bool
}

@[markused]
pub fn (mut work Work) drop() {
	if work.closed { return }
	work.closed = true
	work.snapshot.drop()
	for i in 0 .. work.pending.len { work.pending[i].drop() }
	work.pending = []PendingEdit{}
	work.font = Font{}
	work.services.drop()
}

pub fn (work Work) run() !WorkResult {
	mut owned := work
	defer { owned.drop() }
	mut fragments := new_fragment_builder(owned.services.clone(), &owned.font, owned.font_size)!
	defer { fragments.drop() }
	mut edits := WrapPatch{}
	for i in 0 .. owned.pending.len {
		update := apply_pending(mut owned.snapshot, &owned.pending[i], owned.width, owned.indent, mut fragments)!
		edits = compose(owned.services.get(), &edits, &update)!
	}
	return WorkResult{ snapshot: owned.snapshot.clone(), edits: edits }
}

fn compose(services &Services, left &WrapPatch, right &WrapPatch) !WrapPatch {
	return services.compose_patch(services.resource.get(), left, right)
}

pub struct LineFragmentBuilder implements Owned, Drop {
	services  arc.Arc[Services]
	font_id   u64
	font_size f32
mut:
	closed                    bool
	cached_replacement_widths map[rune]f32
}

pub fn new_fragment_builder(services arc.Arc[Services], font &Font, font_size f32) !LineFragmentBuilder {
	id := services.get().resolve_font(services.get().resource.get(), font)!
	return LineFragmentBuilder{ services: services, font_id: id, font_size: font_size }
}

pub fn (mut b LineFragmentBuilder) replacement_width(ch rune) !OptionalWidth {
	s := b.services.get()
	found := s.replacement(s.resource.get(), ch)!
	if !found.present { return OptionalWidth{} }
	replacement := found.value
	if replacement !in b.cached_replacement_widths {
		b.cached_replacement_widths[replacement] = s.layout_width(s.resource.get(), b.font_id, b.font_size, replacement)!
	}
	return OptionalWidth{ present: true, value: b.cached_replacement_widths[replacement] }
}

pub fn (mut b LineFragmentBuilder) push_fragments(mut fragments []LineFragment, text &string) ! {
	mut prefix := 0
	mut offset := 0
	s := b.services.get()
	for ch in text.runes() {
		end := offset + int(rune_width(ch))
		if s.is_invisible(s.resource.get(), ch)! && s.standalone_grapheme(s.resource.get(), text, offset, end)! {
			width := b.replacement_width(ch)!
			if width.present {
				if prefix < offset {
					fragments << LineFragment{ text: text[prefix..offset].clone() }
				}
				fragments << LineFragment{ is_element: true, width: width.value, len_utf8: end - offset }
				prefix = end
			}
		}
		offset = end
	}
	if prefix < text.len || text.len == 0 {
		fragments << LineFragment{ text: text[prefix..].clone() }
	}
}

@[markused]
pub fn (mut builder LineFragmentBuilder) drop() {
	if builder.closed { return }
	builder.closed = true
	builder.services.drop()
	unsafe { builder.cached_replacement_widths.free() }
}

fn apply_pending(mut snapshot WrapSnapshot, pending &PendingEdit, width f32, indent SoftWrapIndent, mut fragments LineFragmentBuilder) !WrapPatch {
	tab_size := pending.snapshot.tab_size
	return snapshot.update(pending.snapshot.clone(), &pending.edits, width, indent_adjustment_for(indent, tab_size), mut fragments)
}

@[markused]
pub fn (mut dispatch Dispatch) drop() {
	for i in 0 .. dispatch.results.len { dispatch.results[i].drop() }
	dispatch.results = []WorkResult{}
	for i in 0 .. dispatch.tasks.len { dispatch.tasks[i].drop() }
	dispatch.tasks = []Task{}
}

@[markused]
pub fn (mut result PollResult) drop() {
	for i in 0 .. result.results.len { result.results[i].drop() }
	result.results = []WorkResult{}
}
