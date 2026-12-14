// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/prompt_store/src/prompt_store.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module promptstorecore

import encoding.hex
import os
import rand
import sync
import sync.arc

pub enum BuiltInPrompt { commit_message }

pub fn (builtin BuiltInPrompt) title() string {
	return match builtin { .commit_message { 'Commit message' } }
}

/// Returns the default content for this built-in prompt.
pub fn (builtin BuiltInPrompt) default_content() string {
	return match builtin { .commit_message { $embed_file('commit_message_prompt.txt').to_string().clone() } }
}

pub fn (builtin BuiltInPrompt) str() string { return builtin.title() }

pub struct UserPromptId implements Copy {
pub:
	bytes [16]u8
}

pub fn user_id_from_uuid(bytes [16]u8) UserPromptId { return UserPromptId{bytes: bytes} }

pub fn new_user_prompt_id() UserPromptId {
	value := rand.uuid_v4()
	decoded := hex.decode(value.replace('-', '')) or { panic(err) }
	mut bytes := [16]u8{}
	for i in 0 .. 16 { bytes[i] = decoded[i] }
	return UserPromptId{bytes: bytes}
}

pub fn (id UserPromptId) str() string {
	text := hex.encode(id.bytes[..])
	return '${text[..8]}-${text[8..12]}-${text[12..16]}-${text[16..20]}-${text[20..]}'
}

pub enum PromptIdKind { user built_in }

pub struct PromptId implements Copy {
pub:
	kind PromptIdKind
	user UserPromptId
	builtin BuiltInPrompt
}

pub fn new_prompt_id() PromptId { return user_prompt_id(new_user_prompt_id()) }
pub fn builtin_prompt_id(builtin BuiltInPrompt) PromptId { return PromptId{kind: .built_in, builtin: builtin} }
pub fn user_prompt_id(id UserPromptId) PromptId { return PromptId{kind: .user, user: id} }

pub fn (id PromptId) as_user() ?UserPromptId {
	if id.kind == .user { return id.user }
	return none
}

pub fn (id PromptId) as_built_in() ?BuiltInPrompt {
	if id.kind == .built_in { return id.builtin }
	return none
}

pub fn (id PromptId) str() string {
	return if id.kind == .user { id.user.str() } else { id.builtin.str() }
}

// The key is private to the V cache adapter. The database adapter receives the
// typed ID and is responsible for the pinned SerdeJson/SerdeBincode wire keys.
fn (id PromptId) key() string { return '${id.kind}:${id.str()}' }

pub struct Timestamp implements Copy {
pub:
	seconds i64
	nanoseconds u32
}

fn compare_timestamp(a Timestamp, b Timestamp) int {
	if a.seconds < b.seconds { return -1 }
	if a.seconds > b.seconds { return 1 }
	if a.nanoseconds < b.nanoseconds { return -1 }
	if a.nanoseconds > b.nanoseconds { return 1 }
	return 0
}

pub struct PromptMetadata implements IClone {
pub:
	id PromptId
	title ?string
	default_prompt bool
	saved_at Timestamp
}

pub fn builtin_metadata(builtin BuiltInPrompt) PromptMetadata {
	return PromptMetadata{id: builtin_prompt_id(builtin), title: builtin.title(), saved_at: Timestamp{}}
}

/// Deprecated: Legacy V1 prompt ID format, used only for migrating data from old databases. Use `PromptId` instead.
pub struct PromptIdV1 implements Copy {
pub:
	uuid UserPromptId
}

pub fn legacy_id_from_user(id UserPromptId) PromptIdV1 { return PromptIdV1{uuid: id} }

/// Deprecated: Legacy V1 prompt metadata format, used only for migrating data from old databases. Use `PromptMetadata` instead.
pub struct PromptMetadataV1 implements IClone {
pub:
	id PromptIdV1
	title ?string
	default_prompt bool
	saved_at Timestamp
}

pub struct MetadataRow implements IClone {
pub:
	id PromptId
	metadata PromptMetadata
	readable bool = true
	decode_error string
}

// A database key is independent of the id serialized inside its metadata.
// Migration follows the key, including when an older/corrupt payload disagrees.
pub struct LegacyMetadataRow implements IClone {
pub:
	id PromptIdV1
	metadata PromptMetadataV1
}

pub struct LegacySnapshot {
pub:
	has_bodies bool
	has_metadata bool
	bodies map[string]string
	metadata []LegacyMetadataRow
	current_metadata []MetadataRow
}

pub struct UpgradeRecord implements IClone {
pub:
	id PromptId
	metadata PromptMetadata
	body string
}

pub struct BodyLookup {
pub:
	found bool
	body string
}

// Heed/LMDB is an external dependency. A database implementation must provide
// atomic commit_upgrade: either every metadata/body pair is stored or none is.
// Read/decode errors are explicit; invalid current metadata rows can be skipped.
pub interface PromptDatabase {
	initialize_v2() !
	legacy_snapshot() !LegacySnapshot
	commit_upgrade(records []UpgradeRecord) !
	metadata_rows() ![]MetadataRow
	load_body(id PromptId) !BodyLookup
}

pub struct OpenOptions {
pub:
	map_size u64 = 1024 * 1024 * 1024 // 1GB
	max_dbs u32 = 4 // Metadata and bodies (possibly v1 of both as well)
	metadata_name string = 'metadata.v2'
	bodies_name string = 'bodies.v2'
}

pub interface StoreHost {
mut:
	create_dir_all(path &string) !
	open(path string, options OpenOptions) !PromptDatabase
}

struct DatabaseHandle {
	database PromptDatabase
}

pub struct MetadataCache implements IClone {
pub:
	metadata_by_id map[string]PromptMetadata
	warnings []string
pub mut:
	metadata []PromptMetadata
}

pub fn metadata_cache_from_db(rows []MetadataRow) MetadataCache {
	mut metadata := []PromptMetadata{}
	mut by_id := map[string]PromptMetadata{}
	mut warnings := []string{}
	for row in rows {
		// Fail-open: skip records that can't be decoded (e.g. from a different branch)
		// rather than failing the entire prompt store initialization.
		if !row.readable {
			warnings << 'Skipping unreadable prompt record in database: ${row.decode_error}'
			continue
		}
		metadata << row.metadata.clone()
		by_id[row.id.key()] = row.metadata.clone()
	}
	// Insert all the built-in prompts that were not customized by the user
	for builtin in [BuiltInPrompt.commit_message] {
		id := builtin_prompt_id(builtin)
		if id.key() !in by_id {
			value := builtin_metadata(builtin)
			metadata << value.clone()
			by_id[id.key()] = value
		}
	}
	mut cache := MetadataCache{metadata: metadata, metadata_by_id: by_id, warnings: warnings}
	cache.sort()
	return cache
}

fn compare_metadata(a &PromptMetadata, b &PromptMetadata) int {
	if a.title == none && b.title != none { return -1 }
	if a.title != none && b.title == none { return 1 }
	atitle := (a.title or { '' }).clone()
	btitle := (b.title or { '' }).clone()
	if atitle < btitle { return -1 }
	if atitle > btitle { return 1 }
	return -compare_timestamp(a.saved_at, b.saved_at)
}

pub fn (mut cache MetadataCache) sort() { cache.metadata.sort_with_compare(compare_metadata) }

pub struct PromptStore implements IClone {
	env arc.Arc[DatabaseHandle]
	metadata_cache arc.Arc[MetadataCache]
pub:
	upgrade_warning string
}

pub fn new(db_path string, mut host StoreHost) !PromptStore {
	host.create_dir_all(&db_path)!
	database := host.open(db_path, OpenOptions{})!
	database.initialize_v2()!
	mut warning := ''
	upgrade_dbs(&database) or { warning = err.msg() }
	rows := database.metadata_rows()!
	cache := metadata_cache_from_db(rows)
	return PromptStore{
		env: arc.new(DatabaseHandle{database: database})
		metadata_cache: arc.new(cache)
		upgrade_warning: warning
	}
}

pub fn upgrade_dbs(database &PromptDatabase) ! {
	snapshot := database.legacy_snapshot()!
	if !snapshot.has_bodies || !snapshot.has_metadata { return }
	mut bodies := snapshot.bodies.clone()
	mut current := map[string]MetadataRow{}
	for row in snapshot.current_metadata {
		current[row.id.key()] = row.clone()
	}
	mut updates := []UpgradeRecord{}
	for row in snapshot.metadata {
		legacy := &row.metadata
		id := user_prompt_id(row.id.uuid)
		body_key := row.id.uuid.str()
		if body_key !in bodies { continue }
		body := bodies[body_key].clone()
		bodies.delete(body_key)
		key := id.key()
		if key in current {
			// The Rust transaction decodes only the v2 record corresponding to
			// this legacy ID, after confirming that its legacy body exists.
			// Unrelated unreadable rows must not block otherwise valid upgrades.
			if !current[key].readable { return error('unable to decode existing v2 metadata during upgrade') }
			if compare_timestamp(legacy.saved_at, current[key].metadata.saved_at) <= 0 { continue }
		}
		updates << UpgradeRecord{
			id: id
			metadata: PromptMetadata{id: id, title: if title := legacy.title { title.clone() } else { none },
				default_prompt: legacy.default_prompt, saved_at: legacy.saved_at}
			body: body
		}
	}
	database.commit_upgrade(updates)!
}

fn normalize_line_endings(text &string) string {
	mut bytes := []u8{cap: text.len}
	mut index := 0
	for index < text.len {
		if (*text)[index] == `\r` {
			bytes << `\n`
			if index + 1 < text.len && (*text)[index + 1] == `\n` { index++ }
		} else { bytes << (*text)[index] }
		index++
	}
	return bytes.bytestr()
}

pub fn (store &PromptStore) load(id PromptId) !string {
	lookup := store.env.get().database.load_body(id)!
	if lookup.found { return normalize_line_endings(&lookup.body) }
	if builtin := id.as_built_in() {
		content := builtin.default_content()
		return normalize_line_endings(&content)
	}
	return error('prompt not found')
}

pub fn (store &PromptStore) all_prompt_metadata() []PromptMetadata {
	return store.metadata_cache.get().metadata.clone()
}

pub fn (store &PromptStore) metadata_warnings() []string {
	return store.metadata_cache.get().warnings.clone()
}

pub enum FuturePhase { pending ready failed }

struct FutureState implements Drop {
mut:
	lock sync.Mutex
	phase FuturePhase
	stores []PromptStore
	failure string
}

fn (mut state FutureState) drop() {
	state.lock.destroy()
	unsafe { state.stores.free(); state.failure.free() }
}

/// Wraps a shared future to a prompt store so it can be assigned as a context global.
pub struct GlobalPromptStore implements IClone {
	state arc.Arc[FutureState]
}

pub struct App {
mut:
	stores []GlobalPromptStore
}

pub struct InitTask implements Drop {
	path string
	future GlobalPromptStore
mut:
	finished bool
}

fn (mut task InitTask) drop() {
	if !task.finished { task.future.fail('prompt store initialization task was cancelled') }
	task.future.state.drop()
	unsafe { task.path.free() }
}

/// Init starts loading the PromptStore in the background and assigns
/// a shared future to a global.
// The GPUI executor adapter owns the returned job and runs it in its background
// pool. Every global clone polls the same state; the job owns all captured data.
pub fn init(prompts_dir &string, mut app App) InitTask {
	future := GlobalPromptStore{state: arc.new(FutureState{})}
	app.stores = [future.clone()]
	return InitTask{path: os.join_path(*prompts_dir, 'prompts-library-db.0.mdb'), future: future}
}

pub fn global(app &App) GlobalPromptStore {
	if app.stores.len == 0 { panic('PromptStore global is not initialized') }
	return app.stores[0].clone()
}

fn (future &'a GlobalPromptStore) state_ref['a]() &'a FutureState {
	return unsafe { &FutureState(future.state.get()) }
}

pub fn (future &GlobalPromptStore) phase() FuturePhase {
	mut state := future.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	return state.phase
}

pub fn (future &GlobalPromptStore) result() !PromptStore {
	mut state := future.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	match state.phase {
		.pending { return error('prompt store initialization is pending') }
		.failed { return error(state.failure.clone()) }
		.ready { return state.stores[0].clone() }
	}
}

fn (future &GlobalPromptStore) fail(message string) {
	mut state := future.state_ref()
	state.lock.lock()
	defer { state.lock.unlock() }
	state.phase = .failed
	state.failure = message
}

pub fn (job InitTask) run(mut host StoreHost) {
	mut task := job
	store := new(task.path.clone(), mut host) or {
		task.future.fail(err.msg())
		task.finished = true
		return
	}
	mut state := task.future.state_ref()
	state.lock.lock()
	state.stores = [store]
	state.phase = .ready
	state.lock.unlock()
	task.finished = true
}
