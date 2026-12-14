// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxpolicy

// Imported Rust closure/Responder/HandlerRegistry boundaries. Every native
// operation is required. Native handler callbacks must be thread-safe, matching
// Rust's Send + Sync contract, and must return promptly as in the source.
@[noinit]
pub struct NativeHandler implements Drop {
pub:
	id u64
	invoke fn (u64, AccessRequest, Responder) @[required]
	release fn (u64) @[required]
}
fn (mut handler NativeHandler) drop() { handler.release(handler.id) }

@[noinit]
pub struct Responder implements Drop {
pub:
	id u64
	send fn (u64, Decision) @[required]
	abandon fn (u64) @[required]
mut:
	responded bool
}
pub fn new_responder(id u64, send fn (u64, Decision), abandon fn (u64)) Responder {
	return Responder{id: id, send: send, abandon: abandon}
}
// The native send callback consumes its response token; dropping an unanswered
// token invokes the native deny/cleanup operation exactly once.
pub fn respond(responder Responder, decision Decision) {
	mut owned := responder
	owned.responded = true
	owned.send(owned.id, decision)
}
fn (mut responder Responder) drop() {
	if !responder.responded { responder.responded = true; responder.abandon(responder.id) }
}

pub interface HandlerRegistry {
mut:
	register(handler &Handler) u64
}
