// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed write_file_tool.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module writefiletool

import json2
import sync.arc

pub const name = 'write_file'
pub const default_ui_text = 'Writing file'

pub enum ToolKind {
	edit
}

pub struct Input implements IClone {
pub:
	path    string
	content string
}

struct PartialInput {
	path    ?string
	content ?string
}

// Typed missing GPUI entities. Arc/Weak preserve actual shared/weak ownership;
// id is the host entity identity, not a stand-in reference counter.
pub struct Project {
pub:
	id u64
}

pub struct ThreadState {
pub:
	id u64
}

pub struct ActionLog {
pub:
	id u64
}

pub struct LanguageRegistry {
pub:
	id u64
}

pub struct EventStream implements Owned {
pub:
	id u64
}

pub struct PartialJson {
pub:
	json string
}

pub struct FullInput {
pub:
	input Input
}

pub struct InvalidJson {
pub:
	error_message string
}

pub struct Cancelled {}

pub type InputEvent = Cancelled | FullInput | InvalidJson | PartialJson
pub type TitleInput = FullInput | PartialJson

// select_next awaits whichever becomes ready first: input.next or user
// cancellation. Its error is the transport-error branch of futures::select!.
// Hosts must preserve that race; buffering all input before calling is invalid.
pub interface InputSource {
mut:
	select_next(&EventStream) !InputEvent
}

pub struct EditSessionOutput {
pub:
	success       bool
	error_message string
	input_path    ?string
	new_text      string
	old_text      ?arc.Arc[string]
	diff          string
}

pub struct SessionResult {
pub:
	completed     bool
	error_message string
	session       EditSession
}

// Missing edit_session module boundary. Defaults fail explicitly; hosts supply
// the same create/process/finalize/run_session/replay operations as Rust.
// process_write carries Option<&str> as a presence bit plus an immutable borrow.
// This avoids a current V optional-reference callback C-codegen limitation.
pub struct SessionServices {
pub:
	create         fn (&string, &EditSessionContext, &EventStream) !u64 = missing_create
	process_write  fn (u64, bool, &string) ! = missing_process
	finalize_write fn (u64, &string) !       = missing_finalize
	finish         fn (SessionResult, &EventStream) !EditSessionOutput = missing_finish
	replay         fn (EditSessionOutput, &EventStream) !              = missing_replay
	initial_title  fn (&string, &string) string                        = default_title
	release        fn (u64)     = release_unconnected
	log_error      fn (&string) = log_error
}

pub struct EditSessionContext {
pub:
	project           arc.Arc[Project]
	thread            arc.Weak[ThreadState]
	action_log        arc.Arc[ActionLog]
	language_registry arc.Arc[LanguageRegistry]
	services          SessionServices
}

pub struct WriteFileTool {
pub:
	session_context arc.Arc[EditSessionContext]
}

// An active native edit session has one owner. Moving SessionResult moves the
// session; Drop releases the native handle before releasing its shared context.
// inactive represents Rust Option::None without an invalid default Arc.
pub struct EditSession implements Drop {
pub:
	context arc.Arc[EditSessionContext]
mut:
	active     bool
	native_id  u64
	input_path string
}

fn (mut session EditSession) drop() {
	if session.active {
		session.context.get().services.release(session.native_id)
		session.active = false
	}
}

pub fn new(project arc.Arc[Project], weak_thread arc.Weak[ThreadState], action_log arc.Arc[ActionLog], language_registry arc.Arc[LanguageRegistry], services SessionServices) WriteFileTool {
	return WriteFileTool{
		session_context: arc.new(EditSessionContext{
			project:           project
			thread:            weak_thread
			action_log:        action_log
			language_registry: language_registry
			services:          services
		})
	}
}

fn (mut session EditSession) create(path &string, events &EventStream) ! {
	id := session.context.get().services.create(path, session.context.get(), events)!
	session.native_id = id
	session.input_path = path.clone()
	session.active = true
}

fn failed(message string, session EditSession) SessionResult {
	return SessionResult{
		error_message: message
		session:       session
	}
}

fn log_failure(context &EditSessionContext, prefix string, message &string) {
	text := prefix + *message
	context.services.log_error(&text)
}

pub fn (tool &WriteFileTool) process_streaming_writes(mut input InputSource, event_stream &EventStream) SessionResult {
	mut session := EditSession{ context: tool.session_context.clone() }
	mut last_path := ?string(none)
	for {
		event := input.select_next(event_stream) or {
			return failed(err.msg(), session)
		}
		match event {
			PartialJson {
				// Invalid partial JSON is ignored; an InvalidJson event below
				// represents the terminal invalid-JSON failure.
				parsed := json2.decode[PartialInput](event.json) or { continue }
				path_complete := if path := parsed.path {
					if previous := last_path { path == previous } else { false }
				} else {
					false
				}
				if path := parsed.path {
					last_path = path.clone()
				} else {
					last_path = none
				}
				if !session.active && path_complete {
					if path := parsed.path {
						session.create(&path, event_stream) or {
							message := err.msg()
							log_failure(tool.session_context.get(), 'Failed to create edit session: ', &message)
							return failed(message, session)
						}
					}
				}
				if session.active {
					if content := parsed.content {
						session.context.get().services.process_write(session.native_id, true, &content) or {
							message := err.msg()
							log_failure(tool.session_context.get(), 'Failed to process write: ', &message)
							return failed(message, session)
						}
					} else {
						empty_content := ''
						session.context.get().services.process_write(session.native_id, false, &empty_content) or {
							message := err.msg()
							log_failure(tool.session_context.get(), 'Failed to process write: ', &message)
							return failed(message, session)
						}
					}
				}
			}
			FullInput {
				if !session.active {
					session.create(&event.input.path, event_stream) or {
						message := err.msg()
						log_failure(tool.session_context.get(), 'Failed to create edit session: ', &message)
						return failed(message, session)
					}
				}
				session.context.get().services.finalize_write(session.native_id, &event.input.content) or {
					message := err.msg()
					log_failure(tool.session_context.get(), 'Failed to finalize write: ', &message)
					return failed(message, session)
				}
				return SessionResult{ completed: true, session: session }
			}
			InvalidJson {
				log_failure(tool.session_context.get(), 'Received invalid JSON: ', &event.error_message)
				return failed(event.error_message.clone(), session)
			}
			Cancelled {
				return failed('Write cancelled by user'.to_owned(), session)
			}
		}
	}
}

pub fn (session &EditSession) is_active() bool {
	return session.active
}

pub fn (session &EditSession) id() u64 {
	return session.native_id
}

pub fn (session &EditSession) path() &string {
	return &session.input_path
}

pub fn supports_input_streaming() bool {
	return true
}

pub fn kind() ToolKind {
	return .edit
}

pub fn (tool &WriteFileTool) initial_title(input &TitleInput) string {
	match input {
		FullInput {
			return tool.session_context.get().services.initial_title(&input.input.path, &default_ui_text)
		}
		PartialJson {
			// The sibling helper trims a nonempty partial path before using it.
			partial := json2.decode[PartialInput](input.json) or { return default_ui_text }
			if path := partial.path {
				trimmed := path.trim_space()
				if trimmed.len > 0 {
					return tool.session_context.get().services.initial_title(&trimmed, &default_ui_text)
				}
			}
			return default_ui_text
		}
	}
}

// A caller can spawn this function on its executor. The owned task captures,
// cancellation race and session outcome are preserved by the InputSource and
// SessionServices boundaries instead of pretending GPUI already exists in V.
pub fn run(tool arc.Arc[WriteFileTool], input_source InputSource, event_stream EventStream) !EditSessionOutput {
	mut input := input_source
	result := tool.get().process_streaming_writes(mut input, &event_stream)
	return tool.get().session_context.get().services.finish(result, &event_stream)
}

pub fn (tool &WriteFileTool) replay(input Input, output EditSessionOutput, event_stream EventStream) ! {
	// Rust intentionally ignores the original input: replay uses recorded output.
	_ = input
	tool.session_context.get().services.replay(output, &event_stream)!
}

fn missing_create(_ &string, _ &EditSessionContext, _ &EventStream) !u64 {
	return error('EditSession.new is not connected')
}

fn missing_process(_ u64, _ bool, _ &string) ! {
	return error('EditSession.process_write is not connected')
}

fn missing_finalize(_ u64, _ &string) ! {
	return error('EditSession.finalize_write is not connected')
}

fn missing_finish(_ SessionResult, _ &EventStream) !EditSessionOutput {
	return error('edit_session.run_session is not connected')
}

fn missing_replay(_ EditSessionOutput, _ &EventStream) ! {
	return error('EditSessionContext.replay_output is not connected')
}

fn default_title(_ &string, fallback &string) string {
	return fallback.clone()
}

fn release_unconnected(_ u64) {}

fn log_error(message &string) {
	eprintln(*message)
}
