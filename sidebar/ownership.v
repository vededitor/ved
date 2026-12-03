// SPDX-License-Identifier: GPL-3.0-or-later
module sidebar

import sync.arc

// IDs route native calls; this value owns the corresponding native registration.
// Its destructor runs when a registry removes it or its final Arc owner drops.
struct NativeLease implements Owned, Drop {
	callback fn (Effect) = ignore_lifecycle
	kind     EffectKind
	id       u64
mut:
	active bool = true
}

@[markused]
fn (mut lease NativeLease) drop() {
	if !lease.active { return }
	lease.active = false
	lease.callback(Effect{ kind: lease.kind, id: lease.id })
}

// The strong token belongs to the Sidebar view. Subscriptions and callbacks
// hold Weak tokens, so capturing a callback cannot extend the view's lifetime.
pub struct SidebarLifetime {
	identity u64
}

pub fn (s &Sidebar) downgrade() arc.Weak[SidebarLifetime] {
	if !s.alive {
		// A real expired Weak, with no fabricated native pointer.
		temporary := arc.new(SidebarLifetime{})
		return temporary.downgrade()
	}
	return s.lifetime.downgrade()
}

// This is a borrow of the shared Rust Arc<ThreadEntry> translation. To retain
// a row independently, clone entry.thread_row; to edit it, clone the payload.
pub fn (entry &'a ListEntry) thread['a]() &'a ThreadEntry {
	assert entry.kind == .thread_row
	return entry.thread_row.get()
}

fn ignore_lifecycle(_ Effect) {}

fn (mut s Sidebar) lifecycle(effect Effect) {
	s.adapters.lifecycle(effect.clone())
	// Lifecycle effects are an audit; the synchronous adapter already ran.
	s.effects << effect
}

fn (binding &ActionBinding) view_is_alive() bool {
	if view := binding.view {
		if mut owner := view.upgrade() {
			owner.drop()
			return true
		}
	}
	return false
}

fn (binding &Subscription) view_is_alive() bool {
	if view := binding.view {
		if mut owner := view.upgrade() {
			owner.drop()
			return true
		}
	}
	return false
}

// Bind an input workspace descriptor to real shared ownership before publishing
// a row. An existing retained workspace is moved unchanged, never reacquired.
pub fn (mut s Sidebar) own_workspace(workspace ThreadEntryWorkspace) ThreadEntryWorkspace {
	if workspace.native_lease != none { return workspace }
	id := workspace.open_id() or { return workspace }
	s.lifecycle(Effect{ kind: .retain_entity, id: id })
	return ThreadEntryWorkspace{
		...workspace
		native_lease: arc.new(NativeLease{
			callback: s.adapters.lifecycle
			kind:     .release_entity
			id:       id
		})
	}
}

// Keep optional archive captures visibly owning to the pinned compiler. The
// non-generic wrapper's Drop also covers optional-result extraction locals.
pub struct SharedThreadEntry implements Owned, IClone, Drop {
pub:
	value arc.Arc[ThreadEntry]
}

pub fn (entry &'a SharedThreadEntry) get['a]() &'a ThreadEntry {
	return entry.value.get()
}

@[markused]
fn (mut entry SharedThreadEntry) drop() {
	entry.value.drop()
}
