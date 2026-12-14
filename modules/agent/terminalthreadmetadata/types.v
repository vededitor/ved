// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/agent_ui/src/terminal_thread_metadata_store.rs.
module terminalthreadmetadata

import encoding.utf8
import modules.agent.threadmetadatastore as meta
import unicode

// TerminalId is a Rust Copy UUID; reuse the existing fixed-byte UUID storage.
pub type TerminalId = meta.ThreadId

pub fn terminal_id_from_key_string(value &string) !TerminalId {
	mut text := value.clone()
	if text.starts_with('urn:uuid:') {
		text = text[9..]
	} else if text.starts_with('{') && text.ends_with('}') {
		text = text[1..text.len - 1]
	}
	if text.len == 36 {
		for index in [8, 13, 18, 23] {
			if text[index] != `-` { return error('invalid UUID separator') }
		}
	} else if text.len != 32 {
		return error('invalid UUID length')
	}
	return TerminalId(meta.thread_id_from_string(text)!)
}

pub fn (id TerminalId) to_key_string() string {
	return meta.thread_id_to_key_string(meta.ThreadId(id))
}

pub struct TerminalThreadMetadata implements Owned, IClone {
pub mut:
	terminal_id       TerminalId
	title             string
	custom_title      ?string
	created_at        meta.Timestamp
	worktree_paths    meta.WorktreePaths
	remote_connection meta.OptionalRemote
	working_directory ?string
}

pub fn (row &'a TerminalThreadMetadata) folder_paths['a]() &'a meta.PathList {
	return &row.worktree_paths.folders
}

pub fn (row &'a TerminalThreadMetadata) main_worktree_paths['a]() &'a meta.PathList {
	return &row.worktree_paths.mains
}

pub fn (row &TerminalThreadMetadata) display_title() string {
	return compose_terminal_thread_title(&row.title, row.custom_title)
}

pub fn (row &TerminalThreadMetadata) editable_title() string {
	if custom := row.custom_title { return custom.clone() }
	return terminal_title_without_prefix(&row.title).clone()
}

pub fn compose_terminal_thread_title(title &string, custom ?string) string {
	if text := custom {
		if !whitespace_only(&text) {
			if prefix := terminal_title_prefix(title) { return '${*prefix}${text}' }
			return text.clone()
		}
	}
	return title.clone()
}

pub fn terminal_title_without_prefix['a](title &'a string) &'a string {
	if prefix := terminal_title_prefix(title) { return &title[prefix.len..] }
	return title
}

pub fn normalize_terminal_custom_title(title &string, edited string) ?string {
	if whitespace_only(&edited) || edited == *terminal_title_without_prefix(title) { return none }
	return edited
}

pub fn terminal_title_prefix['a](title &'a string) ?&'a string {
	mut prefix_byte_len := 0
	mut saw_prefix_character := false
	mut saw_whitespace_after_prefix := false
	chars := title.runes()
	mut index := 0
	for index < chars.len {
		character := chars[index]
		index++
		if unicode.is_alphabetic(character) || unicode.is_number(character) { return none }
		if utf8.is_space(character) {
			if !saw_prefix_character { return none }
			prefix_byte_len += character.length_in_bytes()
			saw_whitespace_after_prefix = true
			for index < chars.len && utf8.is_space(chars[index]) {
				prefix_byte_len += chars[index].length_in_bytes()
				index++
			}
			break
		}
		saw_prefix_character = true
		prefix_byte_len += character.length_in_bytes()
	}
	if saw_whitespace_after_prefix { return &title[..prefix_byte_len] }
	return none
}

pub enum DbOperationKind {
	upsert
	delete
}

pub struct DbOperation implements Owned {
pub:
	kind        DbOperationKind
	terminal_id TerminalId
pub mut:
	rows []TerminalThreadMetadata
}

pub fn upsert_operation(row TerminalThreadMetadata) DbOperation {
	id := row.terminal_id
	return DbOperation{ kind: .upsert, terminal_id: id, rows: [row] }
}

pub fn delete_operation(id TerminalId) DbOperation {
	return DbOperation{ kind: .delete, terminal_id: id }
}

pub fn (operation &DbOperation) id() TerminalId { return operation.terminal_id }

pub struct PathIndex implements Owned {
pub:
	paths meta.PathList
pub mut:
	ids []TerminalId
}

pub struct GlobalRegistry implements Owned {
mut:
	stores []meta.NativeHandle
}

pub fn init(mut registry GlobalRegistry, entity meta.NativeHandle) {
	init_global(mut registry, entity)
}

pub fn init_global(mut registry GlobalRegistry, entity meta.NativeHandle) {
	if registry.stores.len > 0 { return }
	registry.stores << entity
}

pub fn try_global(registry &GlobalRegistry) ?meta.NativeHandle {
	if registry.stores.len == 0 { return none }
	return registry.stores[0].clone()
}

pub fn global(registry &GlobalRegistry) meta.NativeHandle {
	return try_global(registry) or { panic('TerminalThreadMetadataStore global is not initialized') }
}

fn whitespace_only(value &string) bool {
	for character in value.runes() { if !utf8.is_space(character) { return false } }
	return true
}
