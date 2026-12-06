module mentionset

import acpmention
import sync.arc

pub enum EntityKind { project thread_store buffer image editor workspace repository connection response http_client }
pub struct Runtime { pub: api Host }

// A strong native entity reference has one release at the last Arc owner. IDs
// returned by Host operations transfer a strong native reference to this type.
pub struct Entity implements Drop {
pub:
	id u64
	kind EntityKind
mut:
	runtime arc.Arc[Runtime]
	released bool
}
pub fn own_entity(runtime &arc.Arc[Runtime], id u64, kind EntityKind) arc.Arc[Entity] {
	return arc.new(Entity{ id: id, kind: kind, runtime: runtime.clone() })
}
@[markused]
pub fn (mut value Entity) drop() {
	if value.released { return }
	value.released = true
	value.runtime.get().api.release_entity(value.kind, value.id)
	value.runtime.drop()
}

pub struct ProjectPath implements IClone { pub: worktree_id u64 path string }
pub struct Worktree implements IClone { pub: id u64 root_name string abs_path string path_style acpmention.PathStyle }
pub enum EntryKind { file directory other }
pub struct Entry implements IClone { pub: kind EntryKind path string full_path string }
pub struct Anchor implements Copy { pub: id u64 offset int }
pub struct AnchorRange implements Copy { pub: start Anchor end Anchor }
pub struct OffsetRange implements Copy { pub: start int end int }
pub struct CreaseSnapshot implements Copy { pub: id u64 start_valid bool }
pub struct EditorSnapshot implements IClone { pub: creases []CreaseSnapshot }
pub struct BufferSnapshot implements IClone { pub: text string }
pub struct Image implements IClone { pub: format ImageFormat bytes []u8 entity []arc.Arc[Entity] }
pub struct NamedImage implements IClone { pub: image Image name string }
pub enum ImageFormat { png jpeg webp gif bmp tiff ico pnm other }
pub enum ClipboardKind { text image external_paths other }
pub struct ClipboardEntry implements IClone { pub: kind ClipboardKind image Image paths []string }
pub struct Clipboard implements IClone { pub: entries []ClipboardEntry text ?string }

pub enum RequestKind {
	open_buffer open_directory_buffer open_local_buffer open_image convert_image
	outline load_skill_file thread_connect thread_summary diagnostics git_diff
	http_get read_response_body html_to_markdown
}
pub enum HtmlHandler { webpage_chrome paragraph heading list table styled_text wikipedia_chrome wikipedia_infobox wikipedia_code code }
pub struct Request implements IClone {
pub:
	kind RequestKind
	project_id u64
	entity_id u64
	related_id u64
	path ProjectPath
	text string
	bytes []u8
	image_format ImageFormat
	include_errors bool
	include_warnings bool
	follow_redirects bool
	handlers []HtmlHandler
}
pub struct NativePoll implements IClone {
pub:
	pending bool
	entity_id u64
	text string
	bytes []u8
	format ImageFormat
	present bool = true
	status int
	content_type ?string
	header_valid bool = true
}

// Required adapters for untranslated services. start/poll preserve asynchronous
// work: pending operations remain owned, register a wake and are canceled when
// their last shared task is dropped. Host implementations must never reenter a
// locked task synchronously from wake registration or notification methods.
pub interface Host {
	start(request Request) !u64
	poll(operation u64) !NativePoll
	release_operation(operation u64, cancel bool)
	register_wake(operation u64)
	release_entity(kind EntityKind, entity u64)
	project_path(project u64, path &string) ?ProjectPath
	worktrees(project u64) []Worktree
	entry_for_path(project u64, path &ProjectPath) ?Entry
	worktree(project u64, id u64) ?Worktree
	child_entries(worktree u64, path &string) []Entry
	strip_prefix(path &string, root &string, style acpmention.PathStyle) ?string
	valid_relative_path(path &string, style acpmention.PathStyle) bool
	builtin_skill(path &string) ?string
	global_skills_are_remote(project u64) bool
	global_skill_label() string
	active_repository(project u64) ?u64
	buffer_snapshot(buffer u64) BufferSnapshot
	buffer_absolute_path(project u64, buffer u64) ?string
	codeblock_fence(path &string) string
	json_pretty(body &[]u8) !string
	read_file(path &string) ![]u8
	guess_image_format(bytes &[]u8) ?ImageFormat
	image_extensions() []string
	language_model_image_format() ImageFormat
	file_name(path &string) ?string
	clipboard() ?Clipboard
	http_client(workspace u64) u64
	anchor_in_excerpt(editor u64, anchor Anchor) ?Anchor
	anchor_before(editor u64, offset int) Anchor
	anchor_after(editor u64, offset int) Anchor
	bias_right(editor u64, anchor Anchor) Anchor
	insert_text(editor u64, text &string) !Anchor
	edit(editor u64, range AnchorRange, text &string)
	insert_crease(editor u64, crease &Crease) u64
	fold_crease(editor u64, crease &Crease)
	new_loading_id() u64
	notify_loading(id u64)
	is_range_selected(editor u64, range AnchorRange) bool
	notify_error(workspace u64, message &string)
	request_autoscroll_after_frames(editor &arc.Arc[Entity], frames int)
}

pub struct Operation implements Drop {
mut:
	runtime arc.Arc[Runtime]
	id u64
	active bool
}
fn start_operation(runtime &arc.Arc[Runtime], request Request) !Operation {
	return Operation{ runtime: runtime.clone(), id: runtime.get().api.start(request)!, active: true }
}
fn (mut operation Operation) poll() !NativePoll {
	result := operation.runtime.get().api.poll(operation.id)!
	if result.pending { operation.runtime.get().api.register_wake(operation.id) }
	return result
}
fn (mut operation Operation) complete() {
	if operation.active { operation.runtime.get().api.release_operation(operation.id, false); operation.active = false }
}
@[markused]
pub fn (mut operation Operation) drop() {
	if operation.active { operation.runtime.get().api.release_operation(operation.id, true); operation.active = false }
	operation.runtime.drop()
}

pub struct SharedText implements Drop { pub mut: text string }
@[markused]
pub fn (mut value SharedText) drop() { value.text = '' }
pub struct MentionImage implements IClone { pub: data arc.Arc[SharedText] @[required] format ImageFormat }
pub enum MentionKind { text image link }
pub struct Mention implements IClone {
pub:
	kind MentionKind
	content string
	tracked_buffers []arc.Arc[Entity]
	image []MentionImage
}
pub fn text_mention(content string, buffers []arc.Arc[Entity]) Mention { return Mention{ content: content, tracked_buffers: buffers } }
pub fn image_mention(data string, format ImageFormat) Mention {
	return Mention{ kind: .image, image: [MentionImage{ data: arc.new(SharedText{ text: data }), format: format }] }
}
pub fn link_mention() Mention { return Mention{ kind: .link } }
