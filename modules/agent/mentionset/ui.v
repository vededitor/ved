module mentionset

import modules.agent.acp.acpmention
import sync.arc

// These descriptors are the typed boundary to GPUI. Captured values remain
// owned until the renderer/hover is dropped; editor/workspace captures are weak.
pub struct Element implements IClone {
pub:
	kind ElementKind
	id u64
	id_name string
	label string
	icon string
	tooltip ?string
	uri []acpmention.MentionUri
	workspace []arc.Weak[Entity]
	toggled bool
	loading bool
	preview []ImagePreviewTask
	image []Image
	padding f32
	elevation int
	height_auto bool
	max_width int
	rounded_small bool
}
pub enum ElementKind { empty mention image }
pub struct Crease implements IClone {
pub:
	range AnchorRange
	label string
	icon string
	merge_adjacent bool
	renderer FoldRenderer
	toggle []FoldToggle
	empty_trailer bool
}
pub struct FoldRenderer implements IClone {
pub:
	icon string
	label string
	tooltip ?string
	uri []acpmention.MentionUri
	workspace []arc.Weak[Entity]
	editor arc.Weak[Entity]
	loading []arc.Arc[LoadingContext]
}
pub fn (renderer &FoldRenderer) render(fold_id u64, range AnchorRange) Element {
	if renderer.loading.len > 0 { return renderer.loading[0].get().render() }
	mut selected := false
	if mut editor := renderer.editor.upgrade() { selected = editor.get().runtime.get().api.is_range_selected(editor.get().id, range); editor.drop() }
	return Element{ kind: .mention, id: fold_id, icon: renderer.icon.clone(), label: renderer.label.clone(),
		tooltip: if text := renderer.tooltip { ?string(text.clone()) } else { none }, uri: renderer.uri.clone(), workspace: renderer.workspace.clone(), toggled: selected }
}
pub fn render_fold_icon_button(icon string, label string, tooltip ?string,
	uri []acpmention.MentionUri, workspace []arc.Weak[Entity], editor arc.Weak[Entity]) FoldRenderer {
	return FoldRenderer{ icon: icon, label: label, tooltip: tooltip, uri: uri, workspace: workspace, editor: editor }
}
pub struct FoldToggle implements IClone { pub: name string }
pub interface FoldCallback { invoke(folded bool) }
pub struct Disclosure {
pub:
	name string
	row u64
	expanded bool
	toggle_state bool
	callback FoldCallback @[required]
}
pub fn fold_toggle(name string) FoldToggle { return FoldToggle{ name: name } }
pub fn (toggle &FoldToggle) render(row u64, is_folded bool, callback FoldCallback) Disclosure {
	return Disclosure{ name: toggle.name.clone(), row: row, expanded: !is_folded, toggle_state: is_folded, callback: callback }
}
pub fn (disclosure &Disclosure) click() { disclosure.callback.invoke(!disclosure.toggle_state) }
pub fn crease_for_mention(label string, icon string, tooltip ?string, uri []acpmention.MentionUri,
	workspace []arc.Weak[Entity], range AnchorRange, editor arc.Weak[Entity]) Crease {
	renderer := render_fold_icon_button(icon.clone(), label.clone(), tooltip, uri, workspace, editor)
	return Crease{ range: range, label: label, icon: icon, renderer: renderer, toggle: [fold_toggle('mention')], empty_trailer: true }
}

struct LoadingFlag { mut: done bool }
struct LoadingSignal { mut: value shared LoadingFlag }
pub struct LoadingSender implements Drop {
mut:
	signal arc.Arc[LoadingSignal] @[required]
	runtime arc.Arc[Runtime] @[required]
	id u64
	observer []arc.Weak[LoadingContext]
	released bool
}
@[markused]
pub fn (mut sender LoadingSender) drop() {
	if sender.released { return }
	sender.released = true
	state := sender.signal.get()
	lock state.value { state.value.done = true }
	if sender.observer.len > 0 {
		if mut context := sender.observer[0].upgrade() { sender.runtime.get().api.notify_loading(sender.id); context.drop() }
	}
	sender.observer = []arc.Weak[LoadingContext]{}
	sender.signal.drop()
	sender.runtime.drop()
}
struct LoadingLabel { mut: label string }
pub struct LoadingContext implements Drop {
pub:
	id u64
mut:
	runtime arc.Arc[Runtime] @[required]
	label shared LoadingLabel
	icon string
	tooltip ?string
	uri []acpmention.MentionUri
	workspace []arc.Weak[Entity]
	range AnchorRange
	editor arc.Weak[Entity]
	signal arc.Arc[LoadingSignal] @[required]
	image []ImagePreviewTask
}
@[markused]
pub fn (mut context LoadingContext) drop() {
	context.runtime.drop()
	lock context.label { context.label.label = '' }
	context.icon = ''
	context.tooltip = none
	context.uri = []acpmention.MentionUri{}
	context.workspace = []arc.Weak[Entity]{}
	context.editor.drop()
	context.signal.drop()
	context.image = []ImagePreviewTask{}
}
pub fn (context &LoadingContext) set_label(label &string) {
	mut changed := false
	lock context.label { if context.label.label != *label { context.label.label = label.clone(); changed = true } }
	if changed { context.runtime.get().api.notify_loading(context.id) }
}
pub fn (context &LoadingContext) render() Element {
	mut selected := false
	if mut editor := context.editor.upgrade() { selected = context.runtime.get().api.is_range_selected(editor.get().id, context.range); editor.drop() }
	mut loading := true
	signal := context.signal.get()
	rlock signal.value { loading = !signal.value.done }
	mut label := ''
	rlock context.label { label = context.label.label.clone() }
	return Element{ kind: .mention, id: context.id, id_name: 'loading_context', icon: context.icon.clone(), label: label,
		tooltip: if text := context.tooltip { ?string(text.clone()) } else { none }, uri: context.uri.clone(), workspace: context.workspace.clone(),
		toggled: selected, loading: loading, preview: context.image.clone() }
}
// Single-element arrays make ownership transfer explicit via pop. This also
// keeps the oneshot sender from being destroyed while moving sibling fields.
pub struct LoadingRenderer { pub mut: renderer []FoldRenderer context []arc.Arc[LoadingContext] sender []LoadingSender }
pub fn render_mention_fold_button(runtime &arc.Arc[Runtime], label string, icon string, tooltip ?string,
	uri []acpmention.MentionUri, workspace []arc.Weak[Entity], range AnchorRange,
	image []ImagePreviewTask, editor arc.Weak[Entity]) LoadingRenderer {
	id := runtime.get().api.new_loading_id()
	signal := arc.new(LoadingSignal{ value: LoadingFlag{} })
	context := arc.new(LoadingContext{ id: id, runtime: runtime.clone(), label: LoadingLabel{ label: label },
		icon: icon, tooltip: tooltip, uri: uri, workspace: workspace, range: range, editor: editor, signal: signal.clone(), image: image })
	observer := context.downgrade()
	return LoadingRenderer{ renderer: [FoldRenderer{ loading: [context.clone()], editor: context.get().editor.clone() }], context: [context],
		sender: [LoadingSender{ signal: signal, runtime: runtime.clone(), id: id, observer: [observer] }] }
}
pub struct InsertedCrease { pub: id u64 pub mut: sender []LoadingSender context []arc.Arc[LoadingContext] }
pub fn insert_crease_for_mention(anchor Anchor, content_len int, label string, icon string,
	tooltip ?string, uri []acpmention.MentionUri, workspace []arc.Weak[Entity], image []ImagePreviewTask,
	editor arc.Arc[Entity]) ?InsertedCrease {
	mut owned_editor := editor
	defer { owned_editor.drop() }
	mut runtime := owned_editor.get().runtime.clone()
	defer { runtime.drop() }
	initial := runtime.get().api.anchor_in_excerpt(owned_editor.get().id, anchor) or { return none }
	start := runtime.get().api.bias_right(owned_editor.get().id, initial)
	end := runtime.get().api.anchor_before(owned_editor.get().id, start.offset + content_len)
	mut render := render_mention_fold_button(&runtime, label.clone(), icon.clone(), tooltip, uri, workspace,
		AnchorRange{ start: start, end: end }, image, owned_editor.downgrade())
	crease := Crease{ range: AnchorRange{ start: start, end: end }, label: label, icon: icon, renderer: render.renderer.pop() }
	id := runtime.get().api.insert_crease(owned_editor.get().id, &crease)
	runtime.get().api.fold_crease(owned_editor.get().id, &crease)
	return InsertedCrease{ id: id, sender: [render.sender.pop()], context: [render.context.pop()] }
}

pub struct ImagePreviewPoll implements IClone { pub: pending bool images []Image failure string }
pub struct ImagePreviewTask implements Drop { mut: state arc.Arc[PreviewCell] @[required] }
struct PreviewCell implements Drop { mut: value shared PreviewState }
struct PreviewState { mut: runtime []arc.Arc[Runtime] retained []arc.Arc[Entity] operation []Operation images []Image failure string done bool }
@[markused]
fn (mut cell PreviewCell) drop() {
	lock cell.value { cell.value.runtime = []arc.Arc[Runtime]{}; cell.value.retained = []arc.Arc[Entity]{}; cell.value.operation = []Operation{}; cell.value.images = []Image{}; cell.value.failure = '' }
}
@[markused]
pub fn (mut task ImagePreviewTask) drop() { task.state.drop() }
pub fn (task &ImagePreviewTask) clone() ImagePreviewTask { return ImagePreviewTask{ state: task.state.clone() } }
pub fn ready_image_preview(image Image) ImagePreviewTask { return ImagePreviewTask{ state: arc.new(PreviewCell{ value: PreviewState{ images: [image], done: true } }) } }
pub fn open_image_preview(runtime &arc.Arc[Runtime], project &arc.Arc[Entity], path ProjectPath) ImagePreviewTask {
	operation := start_operation(runtime, Request{ kind: .open_image, project_id: project.get().id, path: path }) or {
		return ImagePreviewTask{ state: arc.new(PreviewCell{ value: PreviewState{ done: true, failure: err.msg() } }) }
	}
	return ImagePreviewTask{ state: arc.new(PreviewCell{ value: PreviewState{ runtime: [runtime.clone()], retained: [project.clone()], operation: [operation] } }) }
}
pub fn (task &ImagePreviewTask) peek() ImagePreviewPoll {
	state := task.state.get()
	rlock state.value { return ImagePreviewPoll{ pending: !state.value.done, images: state.value.images.clone(), failure: state.value.failure.clone() } }
}
pub fn (task &ImagePreviewTask) poll() ImagePreviewPoll {
	state := task.state.get()
	lock state.value {
		if !state.value.done {
			response := state.value.operation[0].poll() or { state.value.failure = err.msg(); NativePoll{} }
			if !response.pending {
				state.value.operation[0].complete()
				state.value.operation = []Operation{}
				if state.value.failure.len == 0 {
					state.value.images = [Image{ format: response.format, bytes: response.bytes,
						entity: [own_entity(&state.value.runtime[0], response.entity_id, .image)] }]
				}
				state.value.runtime = []arc.Arc[Runtime]{}
				state.value.retained = []arc.Arc[Entity]{}
				state.value.done = true
			}
		}
		return ImagePreviewPoll{ pending: !state.value.done, images: state.value.images.clone(), failure: state.value.failure.clone() }
	}
}
pub struct ImageHover {
mut:
	runtime arc.Arc[Runtime] @[required]
	id u64
	image []Image
	task ImagePreviewTask @[required]
}
pub fn (element &Element) open_preview(runtime &arc.Arc[Runtime]) ?ImageHover {
	if element.preview.len == 0 { return none }
	peek := element.preview[0].peek()
	return ImageHover{ runtime: runtime.clone(), id: runtime.get().api.new_loading_id(), image: peek.images.clone(), task: element.preview[0].clone() }
}
pub fn (mut hover ImageHover) poll() bool {
	response := hover.task.poll()
	if response.pending { return false }
	if response.failure.len == 0 && response.images.len > 0 {
		was_empty := hover.image.len == 0
		hover.image = response.images.clone()
		if was_empty { hover.runtime.get().api.notify_loading(hover.id) }
	}
	return true
}
pub fn (hover &ImageHover) render() Element {
	if hover.image.len == 0 { return Element{} }
	return Element{ kind: .image, image: hover.image.clone(), padding: 1.5, elevation: 2, height_auto: true, max_width: 96, rounded_small: true }
}
