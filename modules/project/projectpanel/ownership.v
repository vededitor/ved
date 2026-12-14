// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

import sync
import sync.arc

// The adapter IDs name native resources. The Arc, not an ID count in the
// context, owns their lifetime. The mailbox is shared ownership as well: a
// destructor never retains a borrowed PanelContext or a pointer into it.
pub struct PanelLifetime implements Drop {
	id        u64
	mailbox   arc.Arc[CleanupMailbox]
	state     arc.Arc[PanelResources]
	lifecycle fn (effect NativeEffect) = ignore_lifecycle
}

// Keep collection storage in an ordinarily-owned aggregate so V recursively
// destroys its fields after the resource destructor finishes native teardown.
struct PanelResources {
mut:
	mutex               ResourceMutex
	resources           []u64
	subscriptions       []u64
	operation_resources map[u64][]u64
	requests            map[u64][]u64
	menu_resources      map[u64][]u64
}

struct ResourceMutex implements Drop {
mut:
	inner sync.Mutex
}

@[markused]
fn (mut mutex ResourceMutex) drop() {
	mutex.inner.destroy()
}

struct PanelCleanup {
	id            u64
	resources     []u64
	subscriptions []u64
}

struct CleanupMailbox {
mut:
	mutex  ResourceMutex
	panels []PanelCleanup
}

@[markused]
fn (mut lifetime PanelLifetime) drop() {
	{
		state := lifetime.state.get()
		mut resources := state.resources.clone()
		mut subscriptions := state.subscriptions.clone()
		for _, ids in state.operation_resources { resources << ids }
		for subscription, ids in state.menu_resources {
			subscriptions << subscription
			resources << ids
		}
		// Native teardown runs synchronously even when the context and mailbox
		// also leave scope. The hook never borrows PanelContext.
		for id, ids in state.requests {
			lifetime.lifecycle(NativeEffect{ kind: .cancel_request, id: id })
			for held in ids { lifetime.lifecycle(NativeEffect{ kind: .release, id: held }) }
		}
		for subscription in subscriptions {
			lifetime.lifecycle(NativeEffect{ kind: .unsubscribe, id: subscription })
		}
		for id in resources { lifetime.lifecycle(NativeEffect{ kind: .release, id: id }) }
		// Interior mutation is limited to a synchronized mailbox. No reference
		// obtained from Arc.get() escapes the critical section.
		mut mailbox := unsafe { lifetime.mailbox.get() }
		mailbox.mutex.inner.lock()
		mailbox.panels << PanelCleanup{
			id:            lifetime.id
			resources:     resources
			subscriptions: subscriptions
		}
		mailbox.mutex.inner.unlock()
	}
	// Custom Drop replaces recursive field cleanup. These two owned Arc fields
	// release the collection storage through ordinary recursive destruction.
	lifetime.state.drop()
	lifetime.mailbox.drop()
}

// A callback captures a real Weak owner. Reusing the same integer ID cannot
// make an old callback target a new panel allocation.
pub struct WeakPanel implements Owned, IClone {
	id       u64
	lifetime ?arc.Weak[PanelLifetime]
}

// The pinned compiler omits cleanup for some helper-returned optional Arc
// temporaries. Explicitly scope every successful upgrade with defer/drop.
// Arc.drop() is idempotent if the compiler also schedules automatic cleanup.
pub fn (weak &WeakPanel) is_alive() bool {
	if mut owner := weak.upgrade() {
		defer { owner.drop() }
		return owner.get().id == weak.id
	}
	return false
}

fn (weak &WeakPanel) matches(panel &ProjectPanel) bool {
	mut owner := weak.upgrade() or { return false }
	defer { owner.drop() }
	mut current := panel.keep_alive() or { return false }
	defer { current.drop() }
	return weak.id == panel.id && arc.ptr_eq(&owner, &current)
}

fn (weak &WeakPanel) upgrade() ?arc.Arc[PanelLifetime] {
	if lifetime := weak.lifetime { return lifetime.upgrade() }
	return none
}

fn (panel &ProjectPanel) keep_alive() ?arc.Arc[PanelLifetime] {
	if lifetime := panel.weak_lifetime { return lifetime.upgrade() }
	return none
}

pub fn (panel &ProjectPanel) downgrade() WeakPanel {
	if lifetime := panel.weak_lifetime {
		return WeakPanel{ id: panel.id, lifetime: lifetime.clone() }
	}
	return WeakPanel{}
}

// Rust's &State is a borrowed V view. Call state_snapshot() when independent
// storage is needed instead of extending this borrow across a panel mutation.
pub fn (panel &'a ProjectPanel) read_state['a]() &'a State {
	return &panel.state
}

fn (mut cx PanelContext) ownership_mailbox() arc.Arc[CleanupMailbox] {
	if mailbox := cx.cleanup_owner() { return mailbox }
	mailbox := arc.new(CleanupMailbox{})
	{
		mut value := unsafe { mailbox.get() }
		value.mutex.inner.init()
	}
	cx.cleanup_mailbox = mailbox.clone()
	return mailbox
}

fn (mut panel ProjectPanel) own_native_resources(mut cx PanelContext) {
	resources := [panel.id, panel.project, panel.fs, panel.focus_handle, panel.filename_editor,
		panel.scroll_handle.id, panel.undo_manager]
	for id in resources { cx.retain(id) }
	state := arc.new(PanelResources{
		resources:     resources
		subscriptions: panel.subscriptions.clone()
	})
	{
		mut value := unsafe { state.get() }
		value.mutex.inner.init()
	}
	owner := arc.new(PanelLifetime{
		id:        panel.id
		mailbox:   cx.ownership_mailbox()
		state:     state
		lifecycle: cx.host.lifecycle
	})
	panel.weak_lifetime = owner.downgrade()
	panel.lifetime = owner
	cx.panel_lifetimes[panel.id] = panel.downgrade()
}

fn (panel &ProjectPanel) retain_operation(id u64, ids []u64, mut cx PanelContext) {
	mut owner := panel.keep_alive() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.operation_resources[id] = ids.clone()
	lifetime.mutex.inner.unlock()
	for held in ids { cx.retain(held) }
}

fn (panel &ProjectPanel) forget_operation(id u64) {
	mut owner := panel.keep_alive() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.operation_resources.delete(id)
	lifetime.mutex.inner.unlock()
}

fn (panel &ProjectPanel) retain_menu(menu &DeployedContextMenu) {
	mut owner := panel.keep_alive() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.menu_resources[menu.subscription] = [menu.menu, menu.focus_handle]
	lifetime.mutex.inner.unlock()
}

fn (panel &ProjectPanel) forget_menu(subscription u64) {
	mut owner := panel.keep_alive() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.menu_resources.delete(subscription)
	lifetime.mutex.inner.unlock()
}

// Run automatically at native request/reply and effect-drain boundaries.
// Destructors already delivered native lifecycle effects synchronously. Only
// the foreground pump updates the context registry and its audit effect queue.
pub fn (mut cx PanelContext) collect_cleanup() {
	if mut owner := cx.cleanup_owner() {
		defer { owner.drop() }
		mut mailbox := unsafe { owner.get() }
		mailbox.mutex.inner.lock()
		panels := mailbox.panels.clone()
		mailbox.panels.clear()
		mailbox.mutex.inner.unlock()
		for panel in panels {
			cx.cleanup_delivered = true
			for id in cx.live_requests.keys() {
				request := cx.live_request(id) or { continue }
				if request.panel_id == panel.id { cx.cancel_request(id) }
			}
			for subscription in panel.subscriptions {
				cx.emit(NativeEffect{ kind: .unsubscribe, id: subscription })
			}
			for id in panel.resources { cx.release_id(id) }
			cx.panel_lifetimes.delete(panel.id)
			cx.cleanup_delivered = false
		}
	}
}

pub fn (mut cx PanelContext) drain_effects() []NativeEffect {
	cx.collect_cleanup()
	effects := cx.effects.clone()
	cx.effects.clear()
	return effects
}

// Arc<[SelectedEntry]> in the source shares one immutable selection capture
// among all rows. Only the drag result needs an independent owned array.
pub struct SharedSelections implements Owned, IClone {
	values ?arc.Arc[[]SelectedEntry]
}

pub fn shared_selections(values []SelectedEntry) SharedSelections {
	return SharedSelections{ values: arc.new(values) }
}

pub fn (selection &SharedSelections) snapshot() []SelectedEntry {
	if values := selection.values { return values.get().clone() }
	return []SelectedEntry{}
}

pub fn (selection &SharedSelections) shares_storage(other &SharedSelections) bool {
	if left := selection.values {
		if right := other.values { return arc.ptr_eq(&left, &right) }
	}
	return false
}

fn (mut cx PanelContext) track_request(request &NativeRequest) {
	weak := cx.panel_weak(request.panel_id) or { return }
	mut owner := weak.upgrade() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.requests[request.id] = request.retained_ids.clone()
	lifetime.mutex.inner.unlock()
}

fn (mut cx PanelContext) untrack_request(request &NativeRequest) {
	weak := cx.panel_weak(request.panel_id) or { return }
	mut owner := weak.upgrade() or { return }
	defer { owner.drop() }
	mut lifetime := unsafe { owner.get().state.get() }
	lifetime.mutex.inner.lock()
	lifetime.requests.delete(request.id)
	lifetime.mutex.inner.unlock()
}

fn (cx &PanelContext) cleanup_owner() ?arc.Arc[CleanupMailbox] {
	if owner := cx.cleanup_mailbox { return owner.clone() }
	return none
}

fn (cx &PanelContext) panel_weak(id u64) ?WeakPanel {
	if weak := cx.panel_lifetimes[id] { return weak.clone() }
	return none
}
