// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum PatchState {
	undefined
	null
	value
}

pub enum ProtocolVersion {
	v1
	v2
}

pub struct TextPatch implements Owned {
pub:
	state  PatchState
	values []string
}

pub struct Timestamp {
pub:
	seconds     i64
	nanoseconds int
}

pub struct OptionalTimestamp {
pub:
	present bool
	value   Timestamp
}

pub struct Metadata implements Owned {
pub:
	values map[string]JsonValue
}

pub struct MetadataPatch implements Owned {
pub:
	state  PatchState
	values []Metadata
}

pub struct SessionInfoUpdateV1 implements Owned {
pub:
	title      TextPatch
	updated_at TextPatch
	meta       []Metadata
}

pub struct SessionInfoUpdateV2 implements Owned {
pub:
	title      TextPatch
	updated_at TextPatch
	meta       MetadataPatch
}

pub struct AgentSessionInfoUpdate implements Owned {
pub:
	version    ProtocolVersion
	title      TextPatch
	updated_at TextPatch
	meta       MetadataPatch
}

pub fn session_info_update_from_v1(update SessionInfoUpdateV1) AgentSessionInfoUpdate {
	return AgentSessionInfoUpdate{
		version:    .v1
		title:      update.title
		updated_at: update.updated_at
		meta:       MetadataPatch{ state: if update.meta.len == 0 {
			PatchState.undefined
		} else {
			PatchState.value
		}, values: update.meta }
	}
}

pub fn session_info_update_from_v2(update SessionInfoUpdateV2) AgentSessionInfoUpdate {
	return AgentSessionInfoUpdate{ version: .v2, title: update.title, updated_at: update.updated_at, meta: update.meta }
}

pub fn (update &AgentSessionInfoUpdate) has_title() bool { return update.title.state != .undefined }

pub struct AgentSessionInfo implements Owned {
pub:
	session_id SharedText
	work_dirs  []PathList
	created_at OptionalTimestamp
pub mut:
	title      []SharedText
	updated_at OptionalTimestamp
	meta       []Metadata
}

pub fn new_agent_session_info(session_id SharedText) AgentSessionInfo {
	return AgentSessionInfo{ session_id: session_id }
}

pub struct SessionUpdateAdapters {
pub:
	parse_rfc3339  fn (&string) !Timestamp = missing_rfc3339
	apply_metadata fn (ProtocolVersion, &MetadataPatch, mut []Metadata) !bool = missing_metadata_update
	warn           fn (&string) = default_warn
}

fn missing_rfc3339(value &string) !Timestamp {
	return error('Missing dependency: chrono::DateTime::parse_from_rfc3339')
}

fn missing_metadata_update(version ProtocolVersion, patch &MetadataPatch, mut stored []Metadata) !bool {
	return error('Missing dependency: acp_thread::MetadataUpdate::apply')
}

fn default_warn(message &string) { eprintln(*message) }

pub fn (mut info AgentSessionInfo) apply_update(update AgentSessionInfoUpdate, adapters &SessionUpdateAdapters) !bool {
	defer { drop_owned(update) }
	mut changed := false
	if update.title.state != .undefined {
		mut title := []SharedText{}
		if update.title.state == .value {
			if update.title.values.len != 1 { return error('ACP title value requires one string') }
			title << shared_text(update.title.values[0].clone())
		}
		changed = changed || !optional_text_equal(&info.title, &title)
		release_texts(mut info.title)
		info.title = title
	}
	mut assign_timestamp := false
	mut updated_at := OptionalTimestamp{}
	match update.updated_at.state {
		.undefined {}
		.null { assign_timestamp = true }
		.value {
			if update.updated_at.values.len != 1 {
				return error('ACP timestamp value requires one string')
			}
			if adapters.parse_rfc3339 == missing_rfc3339 {
				return error('Missing dependency: chrono::DateTime::parse_from_rfc3339')
			}
			if timestamp := adapters.parse_rfc3339(&update.updated_at.values[0]) {
				assign_timestamp = true
				updated_at = OptionalTimestamp{ present: true, value: timestamp }
			} else {
				message := 'Ignoring invalid session information timestamp'
				adapters.warn(&message)
			}
		}
	}
	if assign_timestamp {
		changed = changed || info.updated_at != updated_at
		info.updated_at = updated_at
	}
	// Bitwise-or assignment in Rust evaluates metadata even when changed is
	// already true. Do not short-circuit this imported mutation.
	metadata_changed := adapters.apply_metadata(update.version, &update.meta, mut info.meta)!
	changed = changed || metadata_changed
	return changed
}

fn optional_text_equal(left &[]SharedText, right &[]SharedText) bool {
	if left.len != right.len { return false }
	if left.len == 0 { return true }
	return (*left)[0].equals(&(*right)[0])
}

pub struct AgentSessionListRequest implements Owned {
pub:
	cwd    []string
	cursor []string
	meta   []Metadata
}

pub struct AgentSessionListResponse implements Owned {
pub:
	sessions    []AgentSessionInfo
	next_cursor []string
	meta        []Metadata
}

pub fn new_agent_session_list_response(sessions []AgentSessionInfo) AgentSessionListResponse {
	return AgentSessionListResponse{ sessions: sessions }
}

pub enum SessionListUpdateKind {
	refresh
	session_info
}

pub struct SessionListUpdate implements Owned {
pub:
	kind       SessionListUpdateKind
	session_id []SharedText
	update     []AgentSessionInfoUpdate
}
