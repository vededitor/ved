module lspdocumentlinks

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

pub struct DocumentLink implements IClone {
pub:
	server_id u64
	range     Range
	resolved  bool
	target    ?string
	tooltip   ?string
	data      ?string
}

pub struct TaggedLink implements IClone {
pub:
	id   u64
	link DocumentLink
}

pub struct ServerCache implements IClone {
pub:
	server_id u64
pub mut:
	links []TaggedLink
}

pub struct ServerReply implements IClone {
pub:
	server_id     u64
	links         []DocumentLink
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
	cached ?[]TaggedLink
}

pub struct ResolveTicket {
pub:
	buffer_id u64
	version   Version
	server_id u64
	link_id   u64
	link      DocumentLink
	remote    bool
}

pub struct Resolved implements IClone {
pub:
	id   u64
	link DocumentLink
}

pub struct ResolveTask {
pub:
	ticket ?arc.Arc[ResolveTicket]
	ready  ?Resolved
}

struct ResolveSlot {
	server_id u64
	link_id   u64
	ticket    arc.Arc[ResolveTicket]
}

pub struct DocumentLinksData {
pub mut:
	links           []ServerCache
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
	data     DocumentLinksData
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

pub fn (mut data DocumentLinksData) remove_server_data(server_id u64) {
	data.links = data.links.filter(it.server_id != server_id)
	data.fetched_servers = data.fetched_servers.filter(it != server_id)
	data.resolving = data.resolving.filter(it.server_id != server_id)
	if data.is_querying(server_id) { data.update = none }
}

pub fn (mut data DocumentLinksData) evict(for_server ?u64) {
	if server := for_server {
		data.remove_server_data(server)
	} else {
		data.links = []ServerCache{}
		data.fetched_servers = []u64{}
		data.resolving = []ResolveSlot{}
		data.update = none
	}
}

pub fn clone_cache(links &[]ServerCache) []TaggedLink {
	mut output := []TaggedLink{}
	for server_index in 0 .. links.len {
		for link_index in 0 .. (*links)[server_index].links.len {
			output << (*links)[server_index].links[link_index].clone()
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
			store.buffers[i].data = DocumentLinksData{}
			store.buffers[i].has_data = false
			store.buffers[i].version = version
		}
	} else {
		store.buffers << BufferRecord{ id: buffer_id, version: version }
	}
}

pub fn (store &Store) cached_links(buffer_id u64) ?[]TaggedLink {
	i := store.index(buffer_id)
	if i < 0 || !store.buffers[i].has_data { return none }
	return clone_cache(&store.buffers[i].data.links)
}

pub fn (mut store Store) refresh_document_links(for_server ?u64, mut host Host) {
	for i in 0 .. store.buffers.len { store.buffers[i].data.evict(for_server) }
	store.refresh_events << Refresh{ server_id: for_server }
	host.emit_refresh(for_server)
	host.send_refresh(for_server) or { log.error('sending refresh document links downstream: ${err.msg()}') }
}

pub fn (mut store Store) handle_refresh_document_links(for_server ?u64, mut host Host) {
	store.refresh_document_links(for_server, mut host)
}

pub fn (mut store Store) fetch_document_links(buffer &arc.Arc[Buffer], current_servers &[]u64) FetchTask {
	buffer_id := buffer.get().id
	version := buffer.get().version.clone()
	mut i := store.index(buffer_id)
	mut filtered := false
	mut missing := []u64{}
	if i >= 0 {
		if store.buffers[i].has_data && !version.changed_since(&store.buffers[i].version) {
			store.buffers[i].data.links = store.buffers[i].data.links.filter(it.server_id in current_servers)
			store.buffers[i].data.fetched_servers = store.buffers[i].data.fetched_servers.filter(it in current_servers)
			for server in current_servers {
				if server !in store.buffers[i].data.fetched_servers { missing << server }
			}
			if missing.len == 0 {
				return FetchTask{ cached: clone_cache(&store.buffers[i].data.links) }
			}
			filtered = true
		}
		if running := store.buffers[i].data.matching_pending(&version, filtered, &missing) {
			return FetchTask{ ticket: running }
		}
		// latest_lsp_data replaces all non-semantic-token caches on a buffer edit.
		if version.changed_since(&store.buffers[i].version) {
			store.buffers[i].data = DocumentLinksData{}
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

pub fn (mut store Store) finish_fetch(ticket &FetchTicket, fetched ?[]ServerReply, failure ?string) !Maybe[[]TaggedLink] {
	i := store.index(ticket.buffer.get().id)
	if failure_message := failure {
		if i >= 0 {
			if running_id := store.buffers[i].data.pending_id() {
				if running_id == ticket.id { store.buffers[i].data.update = none }
			}
		}
		return error('document links fetch failed: ${failure_message}')
	}
	if i < 0 { return Maybe[[]TaggedLink]{} }
	store.buffers[i].has_data = true
	running_id := store.buffers[i].data.pending_id() or { return Maybe[[]TaggedLink]{ value: clone_cache(&store.buffers[i].data.links) } }
	if running_id != ticket.id {
		return Maybe[[]TaggedLink]{ value: clone_cache(&store.buffers[i].data.links) }
	}
	store.buffers[i].data.update = none
	replies := fetched or { return Maybe[[]TaggedLink]{} }
	mut tagged := []ServerCache{}
	for reply in replies {
		mut links := []TaggedLink{}
		for link in reply.links {
			id := store.buffers[i].data.next_id
			store.buffers[i].data.next_id++
			links << TaggedLink{ id: id, link: link.clone() }
		}
		tagged << ServerCache{ server_id: reply.server_id, links: links }
	}
	version := ticket.buffer.get().version.clone()
	if store.buffers[i].version.equals(&version) {
		for incoming in tagged {
			store.buffers[i].data.links = store.buffers[i].data.links.filter(it.server_id != incoming.server_id)
			store.buffers[i].data.links << incoming.clone()
		}
		for server in ticket.servers {
			if server !in store.buffers[i].data.fetched_servers {
				store.buffers[i].data.fetched_servers << server
			}
		}
		// The newly inserted links are unresolved by definition; drop any
		// pending resolves that were keyed against the prior entries for
		// those servers so callers re-issue against the fresh ids.
		store.buffers[i].data.resolving = []ResolveSlot{}
	} else if !store.buffers[i].version.changed_since(&version) {
		store.buffers[i].version = version
		store.buffers[i].data.links = tagged
		store.buffers[i].data.fetched_servers = ticket.servers.clone()
		store.buffers[i].data.resolving = []ResolveSlot{}
	} else {
		return Maybe[[]TaggedLink]{}
	}
	return Maybe[[]TaggedLink]{ value: clone_cache(&store.buffers[i].data.links) }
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
	resolve_local(server_id u64, link &DocumentLink, timeout_ms u64) !DocumentLink
	resolve_remote(buffer_id u64, link &DocumentLink) !DocumentLink
	emit_refresh(server_id ?u64)
	send_refresh(server_id ?u64) !
	to_wire_link(buffer_id u64, link &DocumentLink) !DocumentLink
	decode_link(bytes &[]u8) !DocumentLink
	encode_link(link &DocumentLink) ![]u8
}

pub fn fetch_document_links_for_buffer(ticket &FetchTicket, mut host Host) !Maybe[[]ServerReply] {
	if !host.upstream() {
		return Maybe[[]ServerReply]{ value: host.fetch_local(ticket.buffer.get(), &ticket.servers, ticket.filtered)! }
	}
	if !host.capable(ticket.buffer.get().id, 0, false) { return Maybe[[]ServerReply]{} }
	timeout := host.timeout_ms()
	remote_result := host.fetch_remote(ticket.buffer.get(), &[]u64{}, false, timeout)!
	response := remote_result.value or { return Maybe[[]ServerReply]{} }
	mut output := []ServerReply{}
	mut has_errors := false
	for reply in response {
		if message := reply.error_message {
			has_errors = true
			log.error('Failed to fetch document links for server ${reply.server_id}: ${message}')
		} else {
			output << reply.clone()
		}
	}
	if has_errors && output.len == 0 { return error('Failed to fetch document links') }
	return Maybe[[]ServerReply]{ value: output }
}

pub fn (mut store Store) run_fetch(buffer &arc.Arc[Buffer], mut host Host) Maybe[[]TaggedLink] {
	servers := host.language_servers(buffer.get().id)
	request := store.fetch_document_links(buffer, &servers)
	if cached := request.cached { return Maybe[[]TaggedLink]{ value: cached.clone() } }
	owner := request.shared_ticket() or { return Maybe[[]TaggedLink]{} }
	ticket := owner.get()
	host.delay(ticket.delay_ms)
	fetched := fetch_document_links_for_buffer(ticket, mut host) or {
		store.finish_fetch(ticket, none, err.msg()) or { return Maybe[[]TaggedLink]{} }
		return Maybe[[]TaggedLink]{}
	}
	// The public Task maps the internal shared Result to Option with ok().flatten().
	return store.finish_fetch(ticket, fetched.value, none) or { Maybe[[]TaggedLink]{} }
}

pub fn (mut store Store) resolved_document_link(buffer_id u64, server_id u64, link_id u64, mut host Host) ?ResolveTask {
	i := store.index(buffer_id)
	if i < 0 { return none }
	for server_index in 0 .. store.buffers[i].data.links.len {
		server := &store.buffers[i].data.links[server_index]
		if server.server_id != server_id { continue }
		for link_index in 0 .. server.links.len {
			cached := &server.links[link_index]
			if cached.id != link_id { continue }
			if cached.link.resolved {
				return ResolveTask{ ready: Resolved{ id: link_id, link: cached.link.clone() } }
			}
			for slot_index in 0 .. store.buffers[i].data.resolving.len {
				slot := &store.buffers[i].data.resolving[slot_index]
				if slot.server_id == server_id && slot.link_id == link_id {
					return ResolveTask{ ticket: slot.ticket.clone() }
				}
			}
			owner := arc.new(ResolveTicket{ buffer_id: buffer_id, version: store.buffers[i].version.clone(), server_id: server_id, link_id: link_id, link: cached.link.clone(), remote: host.upstream() })
			store.buffers[i].data.resolving << ResolveSlot{ server_id: server_id, link_id: link_id, ticket: owner.clone() }
			return ResolveTask{ ticket: owner }
		}
	}
	return none
}

pub fn (mut store Store) complete_resolve(ticket &ResolveTicket, resolved ?DocumentLink) ?Resolved {
	i := store.index(ticket.buffer_id)
	if i < 0 || !store.buffers[i].version.equals(&ticket.version) { return none }
	store.buffers[i].data.resolving = store.buffers[i].data.resolving.filter(!(it.server_id == ticket.server_id && it.link_id == ticket.link_id))
	if value := resolved {
		result := store.cache_resolved_link(ticket.buffer_id, ticket.server_id, ticket.link_id, &value) or { return none }
		return Resolved{ id: ticket.link_id, link: result }
	}
	// No further resolution is possible (no capability,
	// missing server, or LSP error); mark as resolved so we
	// do not keep retrying on every hover, and yield the
	// entry as-is so awaiters can still surface it.
	for s in 0 .. store.buffers[i].data.links.len {
		if store.buffers[i].data.links[s].server_id != ticket.server_id { continue }
		for n in 0 .. store.buffers[i].data.links[s].links.len {
			cached := store.buffers[i].data.links[s].links[n].clone()
			if cached.id != ticket.link_id { continue }
			updated := DocumentLink{
				server_id: cached.link.server_id
				range:     cached.link.range
				resolved:  true
				target:    if option_text := cached.link.target {
					?string(option_text.clone())
				} else {
					none
				}
				tooltip:   if option_text := cached.link.tooltip {
					?string(option_text.clone())
				} else {
					none
				}
				data:      if option_text := cached.link.data {
					?string(option_text.clone())
				} else {
					none
				}
			}
			store.buffers[i].data.links[s].links[n] = TaggedLink{ id: ticket.link_id, link: updated.clone() }
			return Resolved{ id: ticket.link_id, link: updated }
		}
	}
	return none
}

pub fn (mut store Store) cache_resolved_link(buffer_id u64, server_id u64, link_id u64, resolved &DocumentLink) ?DocumentLink {
	i := store.index(buffer_id)
	if i < 0 { return none }
	for s in 0 .. store.buffers[i].data.links.len {
		if store.buffers[i].data.links[s].server_id != server_id { continue }
		for n in 0 .. store.buffers[i].data.links[s].links.len {
			cached := store.buffers[i].data.links[s].links[n].clone()
			if cached.id != link_id { continue }
			tooltip := if tip := resolved.tooltip {
				?string(tip.clone())
			} else {
				if option_text := cached.link.tooltip { ?string(option_text.clone()) } else { none }
			}
			updated := DocumentLink{
				server_id: cached.link.server_id
				range:     cached.link.range
				resolved:  true
				target:    if option_text := resolved.target {
					?string(option_text.clone())
				} else {
					none
				}
				tooltip:   tooltip
				data:      if option_text := resolved.data {
					?string(option_text.clone())
				} else {
					none
				}
			}
			store.buffers[i].data.links[s].links[n] = TaggedLink{ id: link_id, link: updated.clone() }
			return updated
		}
	}
	return none
}

pub fn resolve_document_link_request(ticket &ResolveTicket, mut host Host) ?DocumentLink {
	if !host.capable(ticket.buffer_id, ticket.server_id, true) { return none }
	wire_link := host.to_wire_link(ticket.buffer_id, &ticket.link) or { return none }
	if ticket.remote {
		return host.resolve_remote(ticket.buffer_id, &wire_link) or {
			log.error(err.msg())
			return none
		}
	}
	if !host.server_exists(ticket.server_id) { return none }
	timeout := host.timeout_ms()
	return host.resolve_local(ticket.server_id, &wire_link, timeout) or {
		log.error(err.msg())
		return none
	}
}

pub fn handle_resolve_document_link(server_id u64, bytes []u8, mut host Host) ![]u8 {
	link := host.decode_link(&bytes) or { return error('deserializing document link to resolve: ${err.msg()}') }
	if !host.server_exists(server_id) { return error('No language server ${server_id}') }
	timeout := host.timeout_ms()
	resolved := host.resolve_local(server_id, &link, timeout)!
	return host.encode_link(&resolved) or { return error('serializing resolved document link: ${err.msg()}') }
}

pub fn can_resolve_link(resolve_provider ?bool) bool { return resolve_provider or { false } }

fn (data &DocumentLinksData) pending_id() ?u64 {
	if data.update != none { return data.update.get().id }
	return none
}

fn (data &DocumentLinksData) is_querying(server_id u64) bool {
	if data.update != none { return server_id in data.update.get().servers }
	return false
}

fn (data &DocumentLinksData) matching_pending(version &Version, filtered bool, missing &[]u64) ?arc.Arc[FetchTicket] {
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

pub fn (task &FetchTask) shared_ticket() ?arc.Arc[FetchTicket] {
	if task.ticket != none { return task.ticket.clone() }
	return none
}

pub fn (current &Version) equals(previous &Version) bool {
	return !current.changed_since(previous) && !previous.changed_since(current)
}
