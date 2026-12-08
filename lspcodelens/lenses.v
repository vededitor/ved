module lspcodelens

import sync.arc
import log

pub struct Maybe[T] {
pub:
	value ?T
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct Version implements IClone {
pub:
	clock map[u64]u64
}

pub fn new_version(tick u64) Version {
	return Version{
		clock: {
			u64(1): tick
		}
	}
}

pub fn (current &Version) changed_since(previous &Version) bool {
	for replica, tick in current.clock { if tick > previous.clock[replica] { return true } }
	return false
}

pub struct Buffer {
pub:
	id      u64
	version Version
}

// Missing project::LspAction remains an owning opaque value; native adapters
// retain the complete command, arguments, raw lens range and extension fields.
pub struct LspActionPayload implements IClone {
pub:
	json string
}

pub struct CodeAction implements IClone {
pub:
	server_id    u64
	range        Range
	resolved     bool
	is_code_lens bool = true
	lsp_action   LspActionPayload
	title        string
	data         string
}

pub struct TaggedAction implements IClone {
pub:
	id     u64
	action CodeAction
}

pub struct ServerCache implements IClone {
pub:
	server_id u64
pub mut:
	actions []TaggedAction
}

pub struct ServerReply implements IClone {
pub:
	server_id     u64
	actions       []CodeAction
	error_message ?string
}

pub struct FetchTicket {
pub:
	id       u64
	buffer   arc.Arc[Buffer]
	servers  []u64
	filtered bool
	delay_ms int = 30
}

pub struct FetchTask {
pub:
	ticket ?arc.Arc[FetchTicket]
	cached ?[]TaggedAction
}

pub struct ResolveTicket {
pub:
	buffer_id u64
	server_id u64
	lens_id   u64
	action    CodeAction
	remote    bool
}

pub struct Resolved implements IClone {
pub:
	id     u64
	action CodeAction
}

pub struct ResolveTask {
pub:
	ticket ?arc.Arc[ResolveTicket]
	ready  ?Resolved
}

struct ResolveSlot {
	server_id u64
	lens_id   u64
	ticket    arc.Arc[ResolveTicket]
}

pub struct CodeLensData {
pub mut:
	lens            []ServerCache
	fetched_servers []u64
	next_id         u64
mut:
	update    ?arc.Arc[FetchTicket]
	resolving []ResolveSlot
}

struct BufferRecord {
	id u64
mut:
	version  Version
	data     CodeLensData
	has_data bool
}

pub struct Refresh {
pub:
	server_id ?u64
}

pub struct Store {
mut:
	buffers       []BufferRecord
	next_fetch_id u64 = 1
pub mut:
	refresh_events []Refresh
}

fn subset(values &[]u64, superset &[]u64) bool {
	for value in values { if value !in superset { return false } }
	return true
}

pub fn (mut data CodeLensData) remove_server_data(server_id u64) {
	data.lens = data.lens.filter(it.server_id != server_id)
	data.fetched_servers = data.fetched_servers.filter(it != server_id)
	data.resolving = data.resolving.filter(it.server_id != server_id)
	if data.is_querying(server_id) { data.update = none }
}

pub fn (mut data CodeLensData) evict(for_server ?u64) {
	if server := for_server {
		data.remove_server_data(server)
	} else {
		data.lens = []ServerCache{}
		data.fetched_servers = []u64{}
		data.resolving = []ResolveSlot{}
		data.update = none
	}
}

pub fn flatten_cache(lens &[]ServerCache) []TaggedAction {
	mut output := []TaggedAction{}
	for server_index in 0 .. lens.len {
		for action_index in 0 .. (*lens)[server_index].actions.len {
			output << (*lens)[server_index].actions[action_index].clone()
		}
	}
	return output
}

fn (store &Store) index(buffer_id u64) int {
	for i in 0 .. store.buffers.len { if store.buffers[i].id == buffer_id { return i } }
	return -1
}

pub fn (mut store Store) set_buffer_version(buffer_id u64, version Version) {
	i := store.index(buffer_id)
	if i >= 0 {
		if version.changed_since(&store.buffers[i].version) {
			store.buffers[i].data = CodeLensData{}
			store.buffers[i].has_data = false
			store.buffers[i].version = version
		}
	} else {
		store.buffers << BufferRecord{ id: buffer_id, version: version }
	}
}

pub fn (store &Store) cached_actions(buffer_id u64) ?[]TaggedAction {
	i := store.index(buffer_id)
	if i < 0 || !store.buffers[i].has_data { return none }
	return flatten_cache(&store.buffers[i].data.lens)
}

pub fn (mut store Store) refresh_code_lens(for_server ?u64, mut host Host) {
	for i in 0 .. store.buffers.len { store.buffers[i].data.evict(for_server) }
	store.refresh_events << Refresh{ server_id: for_server }
	host.emit_refresh(for_server)
	host.send_refresh(for_server) or { log.error('sending refresh code lens downstream: ${err.msg()}') }
}

pub fn (mut store Store) handle_refresh_code_lens(for_server ?u64, mut host Host) {
	store.refresh_code_lens(for_server, mut host)
}

pub fn (mut store Store) fetch_code_lenses(buffer &arc.Arc[Buffer], current_servers &[]u64) FetchTask {
	buffer_id := buffer.get().id
	version := buffer.get().version.clone()
	mut i := store.index(buffer_id)
	mut filtered := false
	mut missing := []u64{}
	if i >= 0 {
		if store.buffers[i].has_data && !version.changed_since(&store.buffers[i].version) {
			store.buffers[i].data.lens = store.buffers[i].data.lens.filter(it.server_id in current_servers)
			store.buffers[i].data.fetched_servers = store.buffers[i].data.fetched_servers.filter(it in current_servers)
			for server in current_servers {
				if server !in store.buffers[i].data.fetched_servers { missing << server }
			}
			if missing.len == 0 {
				return FetchTask{ cached: flatten_cache(&store.buffers[i].data.lens) }
			}
			filtered = true
		}
		if running := store.buffers[i].data.matching_pending(&version, filtered, &missing) {
			return FetchTask{ ticket: running }
		}
		// latest_lsp_data replaces all non-semantic-token caches on a buffer edit.
		if version.changed_since(&store.buffers[i].version) {
			store.buffers[i].data = CodeLensData{}
			store.buffers[i].has_data = false
			store.buffers[i].version = version.clone()
		}
	} else {
		store.buffers << BufferRecord{ id: buffer_id, version: version }
		i = store.buffers.len - 1
	}
	store.buffers[i].has_data = true
	queried := if filtered { missing.clone() } else { current_servers.clone() }
	owner := arc.new(FetchTicket{ id: store.next_fetch_id, buffer: buffer.clone(), servers: queried, filtered: filtered })
	store.next_fetch_id++
	store.buffers[i].data.update = owner.clone()
	return FetchTask{ ticket: owner }
}

pub fn (mut store Store) finish_fetch(ticket &FetchTicket, fetched ?[]ServerReply, failure ?string) !Maybe[[]TaggedAction] {
	i := store.index(ticket.buffer.get().id)
	if failure_message := failure {
		if i >= 0 {
			if running_id := store.buffers[i].data.pending_id() {
				if running_id == ticket.id { store.buffers[i].data.update = none }
			}
		}
		return error('code lens fetch failed: ${failure_message}')
	}
	if i < 0 { return Maybe[[]TaggedAction]{} }
	store.buffers[i].has_data = true
	running_id := store.buffers[i].data.pending_id() or { return Maybe[[]TaggedAction]{ value: flatten_cache(&store.buffers[i].data.lens) } }
	if running_id != ticket.id {
		return Maybe[[]TaggedAction]{ value: flatten_cache(&store.buffers[i].data.lens) }
	}
	store.buffers[i].data.update = none
	if replies := fetched {
		mut tagged := []ServerCache{}
		for reply in replies {
			mut actions := []TaggedAction{}
			for action in reply.actions {
				id := store.buffers[i].data.next_id
				store.buffers[i].data.next_id++
				actions << TaggedAction{ id: id, action: action.clone() }
			}
			tagged << ServerCache{ server_id: reply.server_id, actions: actions }
		}
		version := ticket.buffer.get().version.clone()
		if store.buffers[i].version.equals(&version) {
			for incoming in tagged {
				store.buffers[i].data.lens = store.buffers[i].data.lens.filter(it.server_id != incoming.server_id)
				store.buffers[i].data.lens << incoming.clone()
			}
			for server in ticket.servers {
				if server !in store.buffers[i].data.fetched_servers {
					store.buffers[i].data.fetched_servers << server
				}
			}
		} else if !store.buffers[i].version.changed_since(&version) {
			store.buffers[i].version = version
			store.buffers[i].data.lens = tagged
			store.buffers[i].data.fetched_servers = ticket.servers.clone()
		}
	}
	return Maybe[[]TaggedAction]{ value: flatten_cache(&store.buffers[i].data.lens) }
}

pub interface Host {
mut:
	language_servers(buffer_id u64) []u64
	upstream() bool
	capable(buffer_id u64, server_id u64, resolve bool) bool
	server_exists(server_id u64) bool
	timeout_ms() u64
	delay(milliseconds int)
	fetch_local(buffer &Buffer, servers &[]u64, filtered bool) ![]ServerReply
	fetch_remote(buffer &Buffer, servers &[]u64, filtered bool, timeout_ms u64) !Maybe[[]ServerReply]
	resolve_local(server_id u64, action &CodeAction, timeout_ms u64) !CodeAction
	resolve_remote(buffer_id u64, action &CodeAction) !CodeAction
	emit_refresh(server_id ?u64)
	send_refresh(server_id ?u64) !
}

pub fn fetch_code_lens_for_buffer(ticket &FetchTicket, mut host Host) !Maybe[[]ServerReply] {
	if !host.upstream() {
		return Maybe[[]ServerReply]{ value: host.fetch_local(ticket.buffer.get(), &ticket.servers, ticket.filtered)! }
	}
	if !host.capable(ticket.buffer.get().id, 0, false) { return Maybe[[]ServerReply]{} }
	timeout := host.timeout_ms()
	remote_result := host.fetch_remote(ticket.buffer.get(), &ticket.servers, ticket.filtered, timeout)!
	response := remote_result.value or { return Maybe[[]ServerReply]{} }
	mut output := []ServerReply{}
	mut has_errors := false
	for reply in response {
		if message := reply.error_message {
			has_errors = true
			log.error(message.clone())
		} else {
			output << reply.clone()
		}
	}
	if has_errors && output.len == 0 { return error('Failed to fetch code lens') }
	return Maybe[[]ServerReply]{ value: output }
}

pub fn (mut store Store) code_lens_actions(buffer &arc.Arc[Buffer], mut host Host) !Maybe[[]TaggedAction] {
	servers := host.language_servers(buffer.get().id)
	request := store.fetch_code_lenses(buffer, &servers)
	if cached := request.cached { return Maybe[[]TaggedAction]{ value: cached.clone() } }
	owner := request.shared_ticket() or { return Maybe[[]TaggedAction]{} }
	ticket := owner.get()
	host.delay(ticket.delay_ms)
	fetched := fetch_code_lens_for_buffer(ticket, mut host) or { return store.finish_fetch(ticket, none, err.msg()) }
	return store.finish_fetch(ticket, fetched.value, none)
}

pub fn (mut store Store) resolve_code_lens(buffer_id u64, server_id u64, lens_id u64, mut host Host) ResolveTask {
	i := store.index(buffer_id)
	if i < 0 { return ResolveTask{} }
	for slot_index in 0 .. store.buffers[i].data.resolving.len {
		slot := &store.buffers[i].data.resolving[slot_index]
		if slot.server_id == server_id && slot.lens_id == lens_id {
			return ResolveTask{ ticket: slot.ticket.clone() }
		}
	}
	for server_index in 0 .. store.buffers[i].data.lens.len {
		server := &store.buffers[i].data.lens[server_index]
		if server.server_id != server_id { continue }
		for action_index in 0 .. server.actions.len {
			cached := &server.actions[action_index]
			if cached.id != lens_id { continue }
			if cached.action.resolved {
				return ResolveTask{ ready: Resolved{ id: lens_id, action: cached.action.clone() } }
			}
			if !cached.action.is_code_lens || !host.capable(buffer_id, server_id, true) {
				return ResolveTask{}
			}
			remote := host.upstream()
			if !remote && !host.server_exists(server_id) { return ResolveTask{} }
			owner := arc.new(ResolveTicket{ buffer_id: buffer_id, server_id: server_id, lens_id: lens_id, action: cached.action.clone(), remote: remote })
			store.buffers[i].data.resolving << ResolveSlot{ server_id: server_id, lens_id: lens_id, ticket: owner.clone() }
			return ResolveTask{ ticket: owner }
		}
	}
	return ResolveTask{}
}

pub fn (mut store Store) complete_resolve(ticket &ResolveTicket, resolved ?CodeAction) ?Resolved {
	i := store.index(ticket.buffer_id)
	if i < 0 { return none }
	// Remote errors return before the upstream closure removes its shared failed task.
	if ticket.remote && resolved == none { return none }
	store.buffers[i].data.resolving = store.buffers[i].data.resolving.filter(!(it.server_id == ticket.server_id && it.lens_id == ticket.lens_id))
	if resolved != none {
		for s in 0 .. store.buffers[i].data.lens.len {
			if store.buffers[i].data.lens[s].server_id != ticket.server_id { continue }
			for a in 0 .. store.buffers[i].data.lens[s].actions.len {
				cached := store.buffers[i].data.lens[s].actions[a].clone()
				if cached.id != ticket.lens_id { continue }
				updated := CodeAction{ server_id: cached.action.server_id, range: cached.action.range, resolved: true, is_code_lens: resolved.is_code_lens, title: resolved.title.clone(), data: resolved.data.clone(), lsp_action: LspActionPayload{ json: resolved.lsp_action.json.clone() } }
				store.buffers[i].data.lens[s].actions[a] = TaggedAction{ id: ticket.lens_id, action: updated.clone() }
				return Resolved{ id: ticket.lens_id, action: updated }
			}
		}
	}
	return none
}

pub fn (mut store Store) project_code_lens_actions(buffer &arc.Arc[Buffer], range Range, mut host Host) !Maybe[[]CodeAction] {
	all_result := store.code_lens_actions(buffer, mut host)!
	all := all_result.value or { return Maybe[[]CodeAction]{} }
	mut tagged := all.filter(range.start >= it.action.range.start && range.end <= it.action.range.end)
	for i in 0 .. tagged.len {
		if tagged[i].action.resolved { continue }
		task := store.resolve_code_lens(buffer.get().id, tagged[i].action.server_id, tagged[i].id, mut host)
		if ready := task.ready {
			tagged[i] = TaggedAction{ id: ready.id, action: ready.action.clone() }
			continue
		}
		owner := task.shared_ticket() or { continue }
		ticket := owner.get()
		mut response := ?CodeAction(none)
		if ticket.remote {
			if value := host.resolve_remote(ticket.buffer_id, &ticket.action) {
				response = value
			} else {
				log.error(err.msg())
			}
		} else {
			timeout := host.timeout_ms()
			if value := host.resolve_local(ticket.server_id, &ticket.action, timeout) {
				response = value
			} else {
				log.warn('Failed to resolve code lens: ${err.msg()}')
			}
		}
		if resolved := store.complete_resolve(ticket, response) {
			tagged[i] = TaggedAction{ id: resolved.id, action: resolved.action.clone() }
		}
	}
	// Sort by id to recover server-emit order at the menu boundary.
	tagged.sort(a.id < b.id)
	mut output := []CodeAction{}
	for entry in tagged { output << entry.action.clone() }
	return Maybe[[]CodeAction]{ value: output }
}

fn (data &CodeLensData) pending_id() ?u64 {
	if data.update != none { return data.update.get().id }
	return none
}

fn (data &CodeLensData) is_querying(server_id u64) bool {
	if data.update != none { return server_id in data.update.get().servers }
	return false
}

fn (data &CodeLensData) matching_pending(version &Version, filtered bool, missing &[]u64) ?arc.Arc[FetchTicket] {
	if data.update != none {
		if !version.changed_since(&data.update.get().buffer.get().version) && (!filtered || subset(missing, &data.update.get().servers)) {
			return data.update.clone()
		}
	}
	return none
}

pub fn (task &ResolveTask) shared_ticket() ?arc.Arc[ResolveTicket] {
	if task.ticket != none { return task.ticket.clone() }
	return none
}

pub fn (current &Version) equals(previous &Version) bool {
	return !current.changed_since(previous) && !previous.changed_since(current)
}

pub fn (task &FetchTask) shared_ticket() ?arc.Arc[FetchTicket] {
	if task.ticket != none { return task.ticket.clone() }
	return none
}
