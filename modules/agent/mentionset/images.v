module mentionset

import modules.agent.acp.acpmention
import log
import sync.arc

pub fn image_format_from_external_content(format ImageFormat) ?ImageFormat {
	return match format { .png, .jpeg, .webp, .gif, .bmp, .tiff, .ico, .pnm { format } else { log.debug('An unhandled image format: ${format}'); none } }
}
pub fn is_raster_image_path(runtime &arc.Arc[Runtime], path &string) bool {
	name := path.all_after_last('/').all_after_last('\\')
	dot := name.last_index('.') or { return false }
	if dot == 0 { return false }
	extension := name.all_after_last('.')
	if extension.to_lower() == 'svg' { return false }
	for known in runtime.get().api.image_extensions() { if known.to_lower() == extension.to_lower() { return true } }
	return false
}
pub fn load_external_image_from_path(runtime &arc.Arc[Runtime], path &string, default_name &string) ?NamedImage {
	content := runtime.get().api.read_file(path) or { return none }
	guessed := runtime.get().api.guess_image_format(&content) or { return none }
	format := image_format_from_external_content(guessed) or { return none }
	name := runtime.get().api.file_name(path) or { default_name.clone() }
	return NamedImage{ image: Image{ format: format, bytes: content }, name: name }
}
pub struct ImagesTask {
mut:
	runtime arc.Arc[Runtime] @[required]
	images []NamedImage
	editor []arc.Arc[Entity]
	workspace []arc.Weak[Entity]
	index int
	current []MentionTask
	sender []LoadingSender
	crease_id u64
	range AnchorRange
	done bool
}
pub fn insert_images_as_context(images []NamedImage, editor arc.Arc[Entity], workspace arc.Weak[Entity]) ImagesTask {
	return ImagesTask{ runtime: editor.get().runtime.clone(), images: images, editor: [editor], workspace: [workspace] }
}
fn (mut task ImagesTask) finish() bool {
	task.images = []NamedImage{}
	task.editor = []arc.Arc[Entity]{}
	task.workspace = []arc.Weak[Entity]{}
	task.current = []MentionTask{}
	task.sender = []LoadingSender{}
	task.done = true
	return true
}
pub fn (mut task ImagesTask) poll(mut mentions MentionSet) bool {
	if task.done { return true }
	for task.index < task.images.len {
		if task.current.len == 0 {
			image := &task.images[task.index]
			uri := acpmention.MentionUri{ kind: .pasted_image, label: image.name.clone() }
			replacement := uri.as_link().str()
			insertion := replacement + ' '
			text_anchor := task.runtime.get().api.insert_text(task.editor[0].get().id, &insertion) or { return task.finish() }
			start := task.runtime.get().api.anchor_in_excerpt(task.editor[0].get().id, text_anchor) or { task.index++; continue }
			end := task.runtime.get().api.anchor_before(task.editor[0].get().id, start.offset + replacement.len)
			mut crease := insert_crease_for_mention(text_anchor, replacement.len, image.name.clone(), 'icons/image.svg',
				none, []acpmention.MentionUri{}, []arc.Weak[Entity]{}, [ready_image_preview(image.image.clone())], task.editor[0].clone()) or { task.index++; continue }
			mut machine := TaskMachine{ runtime: task.runtime.clone(), kind: .converted_image, retained: image.image.entity.clone() }
			entity_id := if image.image.entity.len > 0 { image.image.entity[0].get().id } else { u64(0) }
			mut pending := []MentionTask{}
			machine.start(Request{ kind: .convert_image, entity_id: entity_id, bytes: image.image.bytes.clone(), image_format: image.image.format }) or {
				pending << failed_mention(err.msg())
			}
			if pending.len == 0 { pending << pending_mention(machine) }
			mentions.insert_mention(crease.id, uri, pending[0].clone(), [crease.context.pop()])
			task.current = pending
			task.sender = [crease.sender.pop()]
			task.crease_id = crease.id
			task.range = AnchorRange{ start: start, end: end }
		}
		response := task.current[0].poll()
		if response.pending { return false }
		task.sender = []LoadingSender{}
		if response.failure.len > 0 {
			if mut workspace := task.workspace[0].upgrade() { task.runtime.get().api.notify_error(workspace.get().id, &response.failure); workspace.drop() }
			empty := ''
			task.runtime.get().api.edit(task.editor[0].get().id, task.range, &empty)
			mentions.remove_mention(task.crease_id)
		}
		task.current = []MentionTask{}
		task.index++
	}
	return task.finish()
}

pub struct PasteTask {
mut:
	images []ImagesTask
	editor []arc.Arc[Entity]
	fallback_text ?string
	done bool
}
fn clipboard_text(clipboard &Clipboard) ?string {
	if text := clipboard.text { return text.clone() }
	return none
}
pub fn paste_images_as_context(editor arc.Arc[Entity], workspace arc.Weak[Entity]) ?PasteTask {
	runtime := editor.get().runtime.clone()
	clipboard := runtime.get().api.clipboard() or { return none }
	if clipboard.entries.len == 0 || clipboard.entries[0].kind == .text { return none }
	mut images := []NamedImage{}
	mut paths := []string{}
	for entry in &clipboard.entries {
		match entry.kind {
			.image { images << NamedImage{ image: entry.image.clone(), name: 'Image' } }
			.external_paths { paths << entry.paths.clone() }
			else {}
		}
	}
	if images.len == 0 && paths.len > 0 {
		default_name := 'Image'
		for path in paths { if image := load_external_image_from_path(&runtime, &path, &default_name) { images << image } }
	}
	if images.len > 0 { return PasteTask{ images: [insert_images_as_context(images, editor, workspace)] } }
	return PasteTask{ editor: [editor], fallback_text: clipboard_text(&clipboard) }
}
pub fn (mut task PasteTask) poll(mut mentions MentionSet) bool {
	if task.done { return true }
	if task.images.len > 0 {
		if !task.images[0].poll(mut mentions) { return false }
		task.images = []ImagesTask{}
	} else if text := task.fallback_text {
		task.editor[0].get().runtime.get().api.insert_text(task.editor[0].get().id, &text) or {}
	}
	task.editor = []arc.Arc[Entity]{}
	task.fallback_text = none
	task.done = true
	return true
}
