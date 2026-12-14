// External ACP/GPUI/Markdown/image dependencies used by acp_thread.rs:2201-3194.
// The data and entity identity are retained; graphical layout, Markdown AST parsing,
// image codec dimension readers, and MentionUri resolution are explicit adapters.
module acpthread

import sync.stdatomic
import json2

__global (
	message_content_version_counter u64
	markdown_entity_counter         u64
)

pub enum AcpContentKind {
	text
	resource_link
	resource
	image
	audio
	other
}

pub struct AcpTextContent implements IClone {
pub mut:
	text        string
	annotations ?JsonValue
	meta        ?Metadata
}

pub struct AcpImageContent implements IClone {
pub mut:
	data        string
	mime_type   string
	uri         ?string
	annotations ?JsonValue
	meta        ?Metadata
}

pub struct AcpAudioContent implements IClone {
pub mut:
	data        string
	mime_type   string
	annotations ?JsonValue
	meta        ?Metadata
}

pub struct AcpResourceLink implements IClone {
pub mut:
	icons         []JsonValue
	icons_present bool
	uri           string
	name          string
	title         ?string
	description   ?string
	mime_type     ?string
	size          ?u64
	annotations   ?JsonValue
	meta          ?Metadata
}

pub struct AcpTextResourceContents implements IClone {
pub mut:
	uri       string
	mime_type ?string
	text      string
	meta      ?Metadata
}

pub struct AcpBlobResourceContents implements IClone {
pub mut:
	uri       string
	mime_type ?string
	blob      string
	meta      ?Metadata
}

pub enum AcpEmbeddedResourceKind {
	text
	blob
	other
}

pub struct AcpEmbeddedResource implements IClone {
pub mut:
	kind        AcpEmbeddedResourceKind
	text        AcpTextResourceContents
	blob        AcpBlobResourceContents
	other       JsonValue = json2.Null{}
	annotations ?JsonValue
	meta        ?Metadata
}

pub struct AcpContentBlock implements IClone {
pub mut:
	kind          AcpContentKind
	text          AcpTextContent
	resource_link AcpResourceLink
	resource      AcpEmbeddedResource
	image         AcpImageContent
	audio         AcpAudioContent
	other         JsonValue = json2.Null{}
}

pub fn acp_text(text string) AcpContentBlock {
	return AcpContentBlock{ kind: .text, text: AcpTextContent{ text: text } }
}

// Markdown is a GPUI Entity<Markdown> stand-in: callers share this heap allocation.
// append/reset/parse_pending preserve source and parsing state. Rendering is external.
@[heap]
pub struct Markdown {
pub mut:
	id                        u64
	text                      string
	plain_text                bool
	parse_pending_flag        bool
	render_mermaid_diagrams   bool
	render_metadata_blocks    bool
	mermaid_cache_invalidated bool
	append_count              u64
	reset_count               u64
}

pub fn new_markdown(text string) &Markdown {
	return &Markdown{ id: stdatomic.fetch_add_u64(&markdown_entity_counter, 1), text: text }
}

pub fn new_text_markdown(text string, mut cx App) &Markdown {
	mut result := new_markdown(text)
	result.plain_text = true
	return result
}

pub fn new_deferred_markdown(text string, language_registry &LanguageRegistry, mut cx App) &Markdown {
	mut result := new_markdown(text)
	result.parse_pending_flag = true
	return result
}

pub fn (markdown &Markdown) source() string {
	return markdown.text.clone()
}

pub fn (mut markdown Markdown) append(text string, mut cx App) {
	markdown.text += text
	markdown.parse_pending_flag = true
	markdown.append_count++
}

pub fn (mut markdown Markdown) reset(text string, mut cx App) {
	markdown.text = text
	markdown.parse_pending_flag = true
	markdown.reset_count++
}

pub fn (mut markdown Markdown) replace(text string, mut cx App) {
	markdown.reset(text, mut cx)
}

pub fn (mut markdown Markdown) parse_pending(mut cx App) {
	// External Markdown parser placeholder: acknowledge the pending source revision.
	markdown.parse_pending_flag = false
}

pub fn (markdown &Markdown) parsed() bool {
	return !markdown.parse_pending_flag
}

pub enum ImageFormat {
	png
	jpeg
	webp
	gif
	svg
	bmp
	tiff
	ico
	pnm
}

pub struct ImageSize {
pub:
	width  u32
	height u32
}

@[heap]
pub struct Image {
pub:
	format ImageFormat
	bytes  []u8
}

pub struct ImageView {
pub:
	image      &Image
	dimensions ?ImageSize
}

pub fn image_format_from_mime_type(mime_type string) ?ImageFormat {
	return match mime_type {
		'image/png' { ImageFormat.png }
		'image/jpeg', 'image/jpg' { ImageFormat.jpeg }
		'image/webp' { ImageFormat.webp }
		'image/gif' { ImageFormat.gif }
		'image/svg+xml' { ImageFormat.svg }
		'image/bmp' { ImageFormat.bmp }
		'image/tiff', 'image/tif' { ImageFormat.tiff }
		'image/ico' { ImageFormat.ico }
		'image/x-portable-anymap', 'image/x-portable-bitmap', 'image/x-portable-graymap',
		'image/x-portable-pixmap' {
			ImageFormat.pnm
		}
		else { none }
	}
}

fn external_image_dimensions(_bytes []u8, _format ImageFormat) ?ImageSize {
	// Placeholder for image::ImageReader::with_format(...).into_dimensions().
	// The decoded image bytes remain available even when this external codec is absent.
	return none
}

fn external_mention_link(_uri string, _path_style PathStyle) ?string {
	// Placeholder for MentionUri::parse(...).as_link(); the original raw-URI fallback
	// in ContentBlock.resource_link_md remains active when no resolver is installed.
	return none
}

pub enum AcpPlanEntryPriority {
	high
	medium
	low
	other
}

pub enum AcpPlanEntryStatus {
	pending
	in_progress
	completed
	cancelled
	other
}

pub struct AcpPlanEntry implements IClone {
pub mut:
	content        string
	priority       AcpPlanEntryPriority
	status         AcpPlanEntryStatus
	priority_other string
	status_other   string
	meta           ?Metadata
}

pub struct AcpPlan implements IClone {
pub mut:
	entries []AcpPlanEntry
	meta    ?Metadata
}

pub struct AcpPlanItems implements IClone {
pub mut:
	plan_id string
	entries []AcpPlanEntry
	meta    ?Metadata
}

pub struct AcpPlanMarkdown implements IClone {
pub mut:
	plan_id string
	content string
	path    ?string
	meta    ?Metadata
}

pub enum AcpPlanUpdateKind {
	items
	markdown
	other
}

pub struct AcpPlanUpdate implements IClone {
pub mut:
	kind     AcpPlanUpdateKind
	items    AcpPlanItems
	markdown AcpPlanMarkdown
	meta     ?Metadata
	other    JsonValue = json2.Null{}
}

// invalidate_mermaid_cache records the external Markdown renderer's cache event.
pub fn (mut markdown Markdown) invalidate_mermaid_cache(mut cx App) {
	markdown.mermaid_cache_invalidated = true
	cx.notify()
}
