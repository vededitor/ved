// Translation of crates/acp_thread/src/acp_thread.rs:2201-3194 and 8836-8867.
// V -ownership enforces owned protocol snapshots and borrowed/shared entity handles.
module acpthread

import encoding.base64
import sync.stdatomic
import json2

pub struct MessageContentVersion {
pub:
	value u64
}

pub fn MessageContentVersion.next() MessageContentVersion {
	return MessageContentVersion{ value: stdatomic.fetch_add_u64(&message_content_version_counter, 1) }
}

pub struct MessageContent implements IClone {
pub mut:
	source_items    []AcpContentBlock
	version         MessageContentVersion = MessageContentVersion.next()
	rendered_blocks []RenderedMessageBlock
}

pub fn (self &MessageContent) equals(other &MessageContent) bool {
	return self.source_items == other.source_items && self.rendered_blocks == other.rendered_blocks
}

pub struct RenderedMessageBlock implements IClone {
pub mut:
	render       RenderBlock
	source_index ?int
}

enum DesiredMessageBlockKind {
	markdown
	source
}

struct DesiredMessageBlock implements IClone {
mut:
	kind         DesiredMessageBlockKind
	text         string
	source_index int
}

pub fn new_message_content(chunk string, registry &LanguageRegistry, path_style PathStyle, mut cx App) MessageContent {
	return MessageContent.new(acp_text(chunk), registry, path_style, mut cx)
}

pub fn MessageContent.new(block AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) MessageContent {
	mut content := MessageContent{}
	content.append(block, registry, path_style, mut cx)
	return content
}

// Original content blocks, including text not yet revealed by streaming.
pub fn (self &MessageContent) source_blocks() []AcpContentBlock { return self.source_items.clone() }

// Lets readers retain local UI state without caching another copy of the source.
// Also distinguishes different content owners; independent of protocol message IDs.
pub fn (self &MessageContent) source_version() MessageContentVersion { return self.version }

pub fn (mut self MessageContent) shrink_source_capacity() {
	self.source_items = self.source_items.clone()
}

pub fn (self &MessageContent) blocks() []ContentBlock {
	mut result := []ContentBlock{cap: self.rendered_blocks.len}
	for block in self.rendered_blocks {
		mut source := ?AcpContentBlock(none)
		if index := block.source_index {
			if index >= 0 && index < self.source_items.len {
				source = self.source_items[index].clone()
			}
		}
		result << ContentBlock{ render: block.render.clone(), source: source }
	}
	return result
}

pub fn (self &MessageContent) markdowns() []&Markdown {
	mut result := []&Markdown{}
	for block in self.blocks() { if markdown := block.markdown() { result << markdown } }
	return result
}

pub fn (self &MessageContent) visible_content(cx &App) bool {
	for block in self.blocks() { if block.visible_content(cx) { return true } }
	return false
}

pub fn (self &MessageContent) to_markdown(cx &App) string {
	mut texts := []string{}
	for block in self.blocks() {
		text := block.to_markdown(cx)
		if text != '' { texts << text }
	}
	return texts.join('\n\n')
}

pub fn (self &MessageContent) trailing_text() ?&Markdown {
	if self.rendered_blocks.len == 0 { return none }
	last := &self.rendered_blocks[self.rendered_blocks.len - 1]
	if last.render.kind == .markdown {
		if markdown := last.render.markdown { return markdown }
	}
	return none
}

pub fn (mut self MessageContent) append(block AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) {
	self.append_rendered(&block, registry, path_style, mut cx)
	self.source_items << block
	self.version = MessageContentVersion.next()
}

pub fn (mut self MessageContent) append_compaction_summary(block AcpContentBlock, registry &LanguageRegistry, mut cx App) {
	// Compaction links remain separate blocks rather than joining streamed message text.
	if block.kind == .text {
		if mut markdown := self.trailing_text() {
			markdown.append(block.text.text.clone(), mut cx)
		} else {
			self.rendered_blocks << RenderedMessageBlock{ render: RenderBlock{ kind: .markdown, markdown: ContentBlock.create_markdown(block.text.text.clone(), registry, mut cx) } }
		}
	} else {
		self.rendered_blocks << RenderedMessageBlock{ render: ContentBlock.render_from_source(&block, registry, mut cx), source_index: self.source_items.len }
	}
	self.source_items << block
	self.version = MessageContentVersion.next()
}

pub fn (mut self MessageContent) append_rendered(block &AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) {
	if text := MessageContent.inline_text(block, path_style, false, self.rendered_blocks.len == 0) {
		self.append_text(text, registry, mut cx)
	} else {
		render := ContentBlock.render_from_source(block, registry, mut cx)
		mut source_index := ?int(none)
		if render.kind in [.embedded_resource, .unsupported, .image] {
			source_index = self.source_items.len
		}
		self.rendered_blocks << RenderedMessageBlock{ render: render, source_index: source_index }
	}
}

pub fn MessageContent.inline_text(block &AcpContentBlock, path_style PathStyle, prompt bool, leading bool) ?string {
	match block.kind {
		.text { return block.text.text.clone() }
		.resource_link {
			mut text := ContentBlock.resource_link_md(block.resource_link.uri.clone(), path_style)
			if leading {
				// A leading link separates the next streamed text chunk.
				text += '\n'
			}
			return text
		}
		.resource {
			if prompt && block.resource.kind == .text {
				return ContentBlock.embedded_resource_string_contents(&block.resource, path_style)
			}
		}
		else {}
	}
	return none
}

pub fn (mut self MessageContent) append_text(text string, registry &LanguageRegistry, mut cx App) {
	if text == '' { return }
	if mut markdown := self.trailing_text() {
		markdown.append(text, mut cx)
	} else {
		self.rendered_blocks << RenderedMessageBlock{ render: RenderBlock{ kind: .markdown, markdown: ContentBlock.create_markdown(text, registry, mut cx) } }
	}
}

pub fn (mut self MessageContent) append_deferred_text(text AcpTextContent) int {
	index := self.source_items.len
	self.source_items << AcpContentBlock{ kind: .text, text: text }
	self.version = MessageContentVersion.next()
	return index
}

pub fn (mut self MessageContent) append_prompt(block AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) {
	if text := MessageContent.inline_text(&block, path_style, true, self.rendered_blocks.len == 0) {
		self.append_text(text, registry, mut cx)
	} else {
		self.append_rendered(&block, registry, path_style, mut cx)
	}
	self.source_items << block
	self.version = MessageContentVersion.next()
}

pub fn (mut self MessageContent) replace(blocks []AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) {
	self.replace_blocks(blocks, registry, path_style, false, mut cx)
}

pub fn (mut self MessageContent) replace_prompt(blocks []AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, mut cx App) {
	self.replace_blocks(blocks, registry, path_style, true, mut cx)
}

pub fn (mut self MessageContent) replace_blocks(blocks []AcpContentBlock, registry &LanguageRegistry, path_style PathStyle, prompt bool, mut cx App) {
	if self.source_items != blocks { self.version = MessageContentVersion.next() }
	mut desired := []DesiredMessageBlock{}
	for source_index, block in blocks {
		if text := MessageContent.inline_text(&block, path_style, prompt, desired.len == 0) {
			if text == '' { continue }
			if desired.len > 0 && desired[desired.len - 1].kind == .markdown {
				desired[desired.len - 1].text += text
			} else {
				desired << DesiredMessageBlock{ kind: .markdown, text: text }
			}
		} else {
			desired << DesiredMessageBlock{ kind: .source, source_index: source_index }
		}
	}
	previous_blocks := self.rendered_blocks.clone()
	previous_sources := self.source_items.clone()
	self.source_items = blocks
	self.rendered_blocks = []RenderedMessageBlock{cap: desired.len}
	for render_index, wanted in desired {
		if wanted.kind == .markdown {
			mut markdown := ?&Markdown(none)
			if render_index < previous_blocks.len && previous_blocks[render_index].render.kind == .markdown {
				if mut previous := previous_blocks[render_index].render.markdown {
					update_markdown_in_place(mut previous, wanted.text.clone(), mut cx)
					markdown = previous
				}
			}
			if markdown == none {
				markdown = ContentBlock.create_markdown(wanted.text.clone(), registry, mut cx)
			}
			self.rendered_blocks << RenderedMessageBlock{ render: RenderBlock{ kind: .markdown, markdown: markdown } }
		} else {
			source := &self.source_items[wanted.source_index]
			mut reused := ?RenderBlock(none)
			if render_index < previous_blocks.len {
				previous := &previous_blocks[render_index]
				mut previous_source := ?AcpContentBlock(none)
				if index := previous.source_index {
					if index >= 0 && index < previous_sources.len {
						previous_source = previous_sources[index].clone()
					}
				}
				reused = MessageContent.reuse_render(&previous.render, previous_source, source, mut cx)
			}
			render := reused or { ContentBlock.render_from_source(source, registry, mut cx) }
			self.rendered_blocks << RenderedMessageBlock{ render: render, source_index: wanted.source_index }
		}
	}
}

pub fn MessageContent.reuse_render(previous &RenderBlock, previous_source ?AcpContentBlock, source &AcpContentBlock, mut cx App) ?RenderBlock {
	if old := previous_source {
		if old == *source { return previous.clone() }
		if previous.kind == .image {
			if old_data := MessageContent.image_data(&old) {
				if new_data := MessageContent.image_data(source) {
					if old_data == new_data { return previous.clone() }
				}
			}
		}
		if previous.kind == .unsupported {
			if source.kind == .image && old.kind == .image && MessageContent.image_data(&old) == MessageContent.image_data(source) {
				return previous.clone()
			}
			if source.kind == .audio && old.kind == .audio { return previous.clone() }
			if source.kind == .other && old.kind == .other { return previous.clone() }
		}
	}
	if previous.kind == .embedded_resource && source.kind == .resource {
		if mut markdown := previous.markdown {
			if source.resource.kind == .text {
				update_markdown_in_place(mut markdown, ContentBlock.text_resource_markdown(&source.resource.text), mut cx)
				return previous.clone()
			}
		} else if source.resource.kind == .blob && MessageContent.image_data(source) == none {
			return previous.clone()
		}
	}
	return none
}

pub struct ImageData implements IClone {
pub:
	data      string
	mime_type string
}

pub fn MessageContent.image_data(block &AcpContentBlock) ?ImageData {
	if block.kind == .image {
		return ImageData{ data: block.image.data.clone(), mime_type: block.image.mime_type.clone() }
	}
	if block.kind == .resource && block.resource.kind == .blob {
		if mime_type := block.resource.blob.mime_type {
			return ImageData{ data: block.resource.blob.blob.clone(), mime_type: mime_type.clone() }
		}
	}
	return none
}

pub enum RenderBlockKind {
	markdown
	embedded_resource
	resource_link
	image
	unsupported
}

pub struct RenderBlock implements IClone {
pub mut:
	kind       RenderBlockKind
	markdown   ?&Markdown
	image      ?&Image
	dimensions ?ImageSize
}

pub struct ContentBlock implements IClone {
pub mut:
	render RenderBlock
	source ?AcpContentBlock
}

// A view owns its protocol snapshot in V, while retaining the original render handle.
pub type ContentBlockView = ContentBlock

pub fn content_block_from_markdown(markdown &Markdown) ContentBlock {
	return ContentBlock.from_markdown(markdown)
}

pub fn new_tool_content(block AcpContentBlock, registry &LanguageRegistry, mut cx App) ContentBlock {
	return ContentBlock.new_tool_content(block, registry, mut cx)
}

pub fn ContentBlock.from_markdown(markdown &Markdown) ContentBlock {
	return ContentBlock{ render: RenderBlock{ kind: .markdown, markdown: markdown } }
}

pub fn ContentBlock.new_output(block AcpContentBlock, registry &LanguageRegistry, mut cx App) ContentBlock {
	if block.kind == .text {
		return ContentBlock.create_markdown_block(block.text.text.clone(), registry, mut cx)
	}
	render := ContentBlock.render_from_source(&block, registry, mut cx)
	mut source := ?AcpContentBlock(none)
	if render.kind in [.embedded_resource, .resource_link, .unsupported] { source = block.clone() }
	return ContentBlock{ render: render, source: source }
}

pub fn ContentBlock.new_tool_content(block AcpContentBlock, registry &LanguageRegistry, mut cx App) ContentBlock {
	render := ContentBlock.render_from_source(&block, registry, mut cx)
	return ContentBlock{ render: render, source: block }
}

pub fn (mut self ContentBlock) update_tool_content(block AcpContentBlock, registry &LanguageRegistry, mut cx App) {
	mut reused := false
	if old := self.source {
		if old.kind == .text && block.kind == .text && self.render.kind == .markdown {
			if old.text.text != block.text.text { self.update_text_in_place(&block, mut cx) }
			reused = true
		} else if old.kind == .image && block.kind == .image {
			reused = old.image.data == block.image.data && old.image.mime_type == block.image.mime_type
		} else if old.kind == .resource && block.kind == .resource {
			if old.resource.kind == .text && block.resource.kind == .text {
				if self.render.kind == .embedded_resource {
					if mut markdown := self.render.markdown {
						update_markdown_in_place(mut markdown, ContentBlock.text_resource_markdown(&block.resource.text), mut cx)
						reused = true
					}
				}
			} else if old.resource.kind == .blob && block.resource.kind == .blob {
				reused = old.resource.blob.blob == block.resource.blob.blob && old.resource.blob.mime_type == block.resource.blob.mime_type
			}
		} else if (old.kind == .audio && block.kind == .audio) || (old.kind == .other && block.kind == .other) {
			reused = true
		} else {
			reused = old == block
		}
	}
	if !reused { self.render = ContentBlock.render_from_source(&block, registry, mut cx) }
	self.source = block
}

pub fn ContentBlock.render_from_source(block &AcpContentBlock, registry &LanguageRegistry, mut cx App) RenderBlock {
	match block.kind {
		.resource {
			if image := ContentBlock.decode_embedded_resource_image(&block.resource) {
				return RenderBlock{ kind: .image, image: image.image, dimensions: image.dimensions }
			}
			if block.resource.kind in [.text, .blob] {
				return RenderBlock{ kind: .embedded_resource, markdown: ContentBlock.embedded_resource_markdown(&block.resource, registry, mut cx) }
			}
			return ContentBlock.unsupported(block, registry, mut cx)
		}
		.image {
			if image := ContentBlock.decode_image(&block.image) {
				return RenderBlock{ kind: .image, image: image.image, dimensions: image.dimensions }
			}
			return RenderBlock{ kind: .unsupported, markdown: ContentBlock.create_markdown('Image content could not be displayed.', registry, mut cx) }
		}
		.resource_link { return RenderBlock{ kind: .resource_link } }
		.text {
			return RenderBlock{ kind: .markdown, markdown: ContentBlock.create_markdown(block.text.text.clone(), registry, mut cx) }
		}
		.other, .audio { return ContentBlock.unsupported(block, registry, mut cx) }
	}
}

pub fn ContentBlock.unsupported(content &AcpContentBlock, registry &LanguageRegistry, mut cx App) RenderBlock {
	description := match content.kind {
		.audio { 'Audio content is not supported.' }
		.other { 'Unknown content type is not supported.' }
		else { 'This content is not supported.' }
	}
	return RenderBlock{ kind: .unsupported, markdown: ContentBlock.create_markdown(description, registry, mut cx) }
}

// Updates a Markdown block in place from a streaming text `block`, reusing
// the existing `Markdown` entity rather than recreating it. Appends only the
// new suffix when the update is a continuation (the common streaming case),
// otherwise re-sets the source. Returns `false` when an in-place update isn't
// applicable, so the caller can fall back to replacing the block wholesale.
//
// Recreating the entity on every streamed snapshot causes the rendered
// element to tear down and rebuild, which flickers badly.
pub fn (mut self ContentBlock) update_text_in_place(block &AcpContentBlock, mut cx App) bool {
	if self.render.kind != .markdown || block.kind != .text { return false }
	if mut markdown := self.render.markdown {
		update_markdown_in_place(mut markdown, block.text.text.clone(), mut cx)
		return true
	}
	return false
}

pub fn ContentBlock.decode_image(image_content &AcpImageContent) ?ImageView {
	return ContentBlock.decode_image_data(image_content.data.clone(), image_content.mime_type.clone())
}

pub fn ContentBlock.decode_embedded_resource_image(resource &AcpEmbeddedResource) ?ImageView {
	if resource.kind != .blob { return none }
	mime_type := resource.blob.mime_type or { return none }
	return ContentBlock.decode_image_data(resource.blob.blob.clone(), mime_type)
}

pub fn ContentBlock.decode_image_data(data string, mime_type string) ?ImageView {
	bytes := base64.decode(data)
	// base64::STANDARD validates required padding and canonical trailing bits.
	if base64.encode(bytes) != data { return none }
	format := image_format_from_mime_type(mime_type) or { return none }
	dimensions := ContentBlock.image_dimensions(bytes.clone(), format)
	return ImageView{ image: &Image{ format: format, bytes: bytes }, dimensions: dimensions }
}

pub fn ContentBlock.image_dimensions(bytes []u8, format ImageFormat) ?ImageSize {
	match format {
		.svg { return none }
		.png, .jpeg, .webp, .gif, .bmp, .tiff, .ico, .pnm {
			return external_image_dimensions(bytes, format)
		}
	}
}

pub fn ContentBlock.create_markdown_block(content string, registry &LanguageRegistry, mut cx App) ContentBlock {
	return ContentBlock{ render: RenderBlock{ kind: .markdown, markdown: ContentBlock.create_markdown(content, registry, mut cx) } }
}

pub fn ContentBlock.create_markdown(content string, registry &LanguageRegistry, mut cx App) &Markdown {
	mut markdown := new_deferred_markdown(content, registry, mut cx)
	markdown.render_mermaid_diagrams = true
	markdown.render_metadata_blocks = true
	return markdown
}

pub fn ContentBlock.embedded_resource_markdown(resource &AcpEmbeddedResource, registry &LanguageRegistry, mut cx App) ?&Markdown {
	if resource.kind == .text {
		return ContentBlock.create_markdown(ContentBlock.text_resource_markdown(&resource.text), registry, mut cx)
	}
	return none
}

pub fn ContentBlock.text_resource_markdown(resource &AcpTextResourceContents) string {
	mode := text_resource_render_mode(resource.mime_type)
	if mode.kind == .markdown { return resource.text.clone() }
	return ContentBlock.fenced_code_block(resource.text.clone(), mode.language)
}

pub fn (self &ContentBlock) as_view() ContentBlockView { return ContentBlockView(self.clone()) }

pub fn (self &ContentBlock) text_content(cx &App) ?string {
	match self.render.kind {
		.markdown, .unsupported {
			if markdown := self.render.markdown { return markdown.source() }
		}
		.embedded_resource {
			if source := self.source {
				if source.kind == .resource && source.resource.kind == .text {
					return source.resource.text.text.clone()
				}
			}
		}
		.resource_link, .image {}
	}
	return none
}

pub fn (self &ContentBlock) visible_content(cx &App) bool {
	match self.render.kind {
		.markdown, .unsupported {
			if markdown := self.render.markdown { return markdown.text.trim_space() != '' }
			return false
		}
		.embedded_resource {
			if markdown := self.render.markdown { return markdown.text.trim_space() != '' }
			if resource := self.embedded_resource() {
				return ContentBlock.embedded_resource_text(&resource.resource).trim_space() != ''
			}
			return false
		}
		.resource_link, .image { return true }
	}
}

pub fn (self &ContentBlock) to_markdown(cx &App) string {
	match self.render.kind {
		.markdown, .unsupported {
			if markdown := self.render.markdown { return markdown.source() }
			return ''
		}
		.embedded_resource {
			if markdown := self.render.markdown { return markdown.source() }
			if resource := self.embedded_resource() {
				return ContentBlock.embedded_resource_label(&resource.resource)
			}
			return ''
		}
		.resource_link {
			if source := self.source {
				if source.kind == .resource_link { return source.resource_link.uri.clone() }
			}
			return ''
		}
		.image { return '`Image`' }
	}
}

pub fn (self &ContentBlock) markdown() ?&Markdown {
	if self.render.kind in [.markdown, .unsupported, .embedded_resource] {
		return self.render.markdown
	}
	return none
}

pub fn (self &ContentBlock) image() ?ImageView {
	if self.render.kind == .image {
		if image := self.render.image {
			return ImageView{ image: image, dimensions: self.render.dimensions }
		}
	}
	return none
}

pub fn ContentBlock.resource_link_md(uri string, path_style PathStyle) string {
	return external_mention_link(uri.clone(), path_style) or { uri }
}

pub fn ContentBlock.fenced_code_block(text string, language ?string) string {
	mut fence_len := 3
	mut run := 0
	for byte in text.bytes() {
		if byte == `\`` {
			run++
			if run + 1 > fence_len { fence_len = run + 1 }
		} else {
			run = 0
		}
	}
	fence := '`'.repeat(fence_len)
	mut markdown := fence.clone()
	if name := language { markdown += name }
	markdown += '\n' + text
	if !text.ends_with('\n') { markdown += '\n' }
	markdown += fence
	return markdown
}

pub fn ContentBlock.embedded_resource_string_contents(resource &AcpEmbeddedResource, path_style PathStyle) string {
	return match resource.kind {
		.text { ContentBlock.resource_link_md(resource.text.uri.clone(), path_style) }
		.blob { ContentBlock.resource_link_md(resource.blob.uri.clone(), path_style) }
		.other { '' }
	}
}

pub fn ContentBlock.embedded_resource_text(resource &AcpEmbeddedResource) string {
	return match resource.kind {
		.text { resource.text.text.clone() }
		.blob { resource.blob.uri.clone() }
		.other { '' }
	}
}

pub fn ContentBlock.embedded_resource_label(resource &AcpEmbeddedResource) string {
	return match resource.kind {
		.text { resource.text.uri.clone() }
		.blob { resource.blob.uri.clone() }
		.other { '' }
	}
}

pub struct EmbeddedResourceView implements IClone {
pub:
	resource AcpEmbeddedResource
	markdown ?&Markdown
}

pub fn (self &ContentBlock) embedded_resource() ?EmbeddedResourceView {
	if self.render.kind == .embedded_resource {
		if source := self.source {
			if source.kind == .resource {
				return EmbeddedResourceView{ resource: source.resource.clone(), markdown: self.render.markdown }
			}
		}
	}
	return none
}

pub fn (self &ContentBlock) resource_link() ?AcpResourceLink {
	if self.render.kind == .resource_link {
		if source := self.source {
			if source.kind == .resource_link { return source.resource_link.clone() }
		}
	}
	return none
}

pub enum TextResourceRenderModeKind {
	markdown
	code_block
}

pub struct TextResourceRenderMode implements IClone {
pub:
	kind     TextResourceRenderModeKind
	language ?string
}

pub fn text_resource_render_mode(mime_type ?string) TextResourceRenderMode {
	raw := mime_type or { return TextResourceRenderMode{ kind: .code_block } }
	mime := raw.all_before(';').trim_space().to_lower()
	parts := mime.split('/')
	if parts.len != 2 || parts[0] == '' || parts[1] == '' || mime.contains(' ') {
		return TextResourceRenderMode{ kind: .code_block }
	}
	type_ := parts[0]
	full_subtype := parts[1]
	mut subtype := full_subtype.clone()
	mut suffix := ?string(none)
	if full_subtype.contains('+') {
		position := full_subtype.last_index('+') or { -1 }
		subtype = full_subtype[..position]
		suffix = full_subtype[position + 1..]
	}
	if type_ == 'text' && subtype in ['markdown', 'x-markdown'] {
		return TextResourceRenderMode{ kind: .markdown }
	}
	mut language := ?string(none)
	if subtype == 'json' || suffix == ?string('json') {
		language = 'json'
	} else if subtype == 'xml' || suffix == ?string('xml') {
		language = 'xml'
	} else if type_ == 'text' && subtype in ['html', 'css', 'csv'] {
		language = subtype.clone()
	} else if type_ == 'text' && subtype == 'tab-separated-values' {
		language = 'tsv'
	} else if (type_ in ['text', 'application'] && subtype == 'javascript') || (type_ == 'application' && subtype == 'x-javascript') {
		language = 'javascript'
	} else if type_ in ['text', 'application'] && subtype == 'typescript' {
		language = 'typescript'
	} else if (type_ in ['text', 'application'] && subtype == 'x-shellscript') || (type_ == 'application' && subtype == 'x-sh') {
		language = 'sh'
	} else if type_ == 'text' && subtype in ['x-python', 'x-rust', 'x-go', 'x-ruby', 'x-c'] {
		language = subtype[2..]
	}
	// `mime` parses `text/x-c++` as subtype `x-c+` with an empty suffix.
	else if type_ == 'text' && subtype == 'x-c+' && suffix == ?string('') {
		language = 'cpp'
	} else if type_ == 'text' {
		language = none
	} else if type_ == 'application' && subtype in ['graphql', 'toml'] {
		language = subtype.clone()
	} else if (type_ == 'application' && subtype in ['yaml', 'x-yaml']) || suffix == ?string('yaml') || suffix == ?string('yml') {
		language = 'yaml'
	}
	return TextResourceRenderMode{ kind: .code_block, language: language }
}

// acp_thread.rs:8836-8867.
pub fn markdown_for_raw_output(raw_output &JsonValue, registry &LanguageRegistry, mut cx App) ?&Markdown {
	text := raw_output_text(raw_output) or { return none }
	return new_deferred_markdown(text, registry, mut cx)
}

pub fn raw_output_text(raw_output &JsonValue) ?string {
	value := *raw_output
	return match value {
		json2.Null { none }
		bool, int, i8, i16, i32, i64, u8, u16, u32, u64, f32, f64 { value.str() }
		string { value.clone() }
		else { '```json\n' + json2.encode(value, prettify: true) + '\n```' }
	}
}

pub fn update_markdown_in_place(mut markdown Markdown, text string, mut cx App) {
	if text.starts_with(markdown.text) {
		suffix := text[markdown.text.len..]
		if suffix != '' { markdown.append(suffix, mut cx) }
	} else {
		markdown.reset(text, mut cx)
	}
}
