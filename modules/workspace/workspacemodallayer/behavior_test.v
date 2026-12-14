// vtest vflags: -ownership
module workspacemodallayer

import sync.arc
import modules.gpui.gpuicolor

fn release_focus(_ u64) {}
fn cancel_registration(id u64) { assert id > 0 }
struct TestHost {
mut:
	current []FocusHandle
	tasks []FocusTask
	callbacks []LayerCallback
	next_focus u64 = 100
	next_subscription u64 = 1
	inside bool = true
	notifications int
	opened int
	stopped int
	focus_log []u64
}
fn (mut host TestHost) focused() ![]FocusHandle { return copy_focus(&host.current) }
fn (mut host TestHost) new_focus_handle() !FocusHandle {
	id := host.next_focus
	host.next_focus++
	return new_focus_handle(id, release_focus)
}
fn (mut host TestHost) contains_focused(_ &FocusHandle) bool { return host.inside }
fn (mut host TestHost) focus(handle &FocusHandle) ! {
	host.current = [handle.clone()]
	host.focus_log << handle.id()
}
fn (mut host TestHost) defer_focus(task FocusTask) ! { host.tasks << task }
fn (mut host TestHost) subscribe_dismiss(_ &ModalEntity, target arc.Weak[LayerCore]) !Subscription {
	token := subscription(host.next_subscription, cancel_registration)
	host.next_subscription++
	host.callbacks << LayerCallback{kind: .dismiss, target: target, active: token.active.clone()}
	return token
}
fn (mut host TestHost) on_focus_out(_ &FocusHandle, target arc.Weak[LayerCore]) !Subscription {
	token := subscription(host.next_subscription, cancel_registration)
	host.next_subscription++
	host.callbacks << LayerCallback{kind: .focus_out, target: target, active: token.active.clone()}
	return token
}
fn (mut host TestHost) notify() { host.notifications++ }
fn (mut host TestHost) emit_modal_opened() { host.opened++ }
fn (mut host TestHost) stop_propagation() { host.stopped++ }
fn run_deferred(mut host TestHost) {
	for host.tasks.len > 0 {
		task := host.tasks.pop_left()
		task.run(mut host) or { panic(err) }
	}
}
struct TestModal implements Owned, Drop {
	focus FocusHandle
	decision arc.Atomic[int]
	dropped arc.Atomic[int]
	fades bool
}
fn (mut modal TestModal) drop() {
	modal.dropped.add(1)
	modal.focus.drop()
	modal.decision.drop()
	modal.dropped.drop()
}
fn (modal &TestModal) focus_handle() FocusHandle { return modal.focus.clone() }
fn (modal &TestModal) fade_out_background() bool { return modal.fades }
fn (mut modal TestModal) on_before_dismiss(mut _ App, mut _ Host) DismissDecision {
	return match modal.decision.load() {
		0 { DismissDecision{should_dismiss: false} }
		2 { DismissDecision{kind: .pending} }
		else { default_on_before_dismiss() }
	}
}
struct TestFactory implements Owned {
	name string
	focus FocusHandle
	decision arc.Atomic[int]
	builds arc.Atomic[int]
	drops arc.Atomic[int]
	fades bool
}
fn (factory &TestFactory) modal_type_name() string { return factory.name.clone() }
fn (mut factory TestFactory) build(mut _ App, mut _ Host) !ModalEntity {
	factory.builds.add(1)
	return new_modal(factory.name.clone(), TestModal{focus: factory.focus.clone(), decision: factory.decision.clone(), dropped: factory.drops.clone(), fades: factory.fades})
}
fn factory(name string, focus &FocusHandle, decision &arc.Atomic[int], builds &arc.Atomic[int], drops &arc.Atomic[int], fades bool) TestFactory {
	return TestFactory{name: name, focus: focus.clone(), decision: decision.clone(), builds: builds.clone(), drops: drops.clone(), fades: fades}
}
fn test_registry_deduplicates_prunes_and_uses_weak_focus_identity() {
	mut app := App{}
	mut first := new_focus_handle(1, release_focus)
	register_reopenable_picker(&first, mut app)
	register_reopenable_picker(&first, mut app)
	assert app.registered_count() == 1 && focus_handle_is_reopenable(&first, &app)
	assert first.strong_count() == 1
	weak := first.downgrade()
	first.drop()
	assert weak.upgrade() == none
	second := new_focus_handle(2, release_focus)
	register_reopenable_picker(&second, mut app)
	assert app.registered_count() == 1
	deregister_reopenable_picker(&second, mut app)
	assert app.registered_count() == 0 && !focus_handle_is_reopenable(&second, &app)
}
fn test_toggle_block_pending_and_same_type_never_builds_replacement() {
	mut app := App{}
	original := new_focus_handle(10, release_focus)
	focus := new_focus_handle(20, release_focus)
	decision := arc.new_atomic(1)
	builds := arc.new_atomic(0)
	drops := arc.new_atomic(0)
	mut host := TestHost{current: [original.clone()]}
	layer := default_layer()
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert builds.load() == 1 && host.opened == 1 && host.notifications == 1
	assert host.current[0].id() == 10 && host.tasks.len == 1
	run_deferred(mut host)
	assert host.current[0].id() == 20 && layer.strong_count() == 1
	decision.store(0)
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert layer.has_active_modal() && layer.dismisses_on_focus_lost() && builds.load() == 1
	decision.store(2)
	assert !(layer.hide_modal(mut app, mut host) or { panic(err) })
	assert !layer.dismisses_on_focus_lost()
	decision.store(1)
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert !layer.has_active_modal() && builds.load() == 1 && drops.load() == 1
	assert host.current[0].id() == 10 && !layer.dismisses_on_focus_lost()
	assert !host.callbacks[0].active.load() && !host.callbacks[1].active.load()
	assert !(layer.hide_modal(mut app, mut host) or { panic(err) })
	assert focus.strong_count() == 1
}
fn test_replacement_preserves_original_focus_and_downcast_owners() {
	mut app := App{}
	original := new_focus_handle(10, release_focus)
	first_focus := new_focus_handle(20, release_focus)
	second_focus := new_focus_handle(30, release_focus)
	decision := arc.new_atomic(1)
	builds := arc.new_atomic(0)
	drops := arc.new_atomic(0)
	mut host := TestHost{current: [original.clone()]}
	layer := new()
	layer.toggle_modal(factory('First'.to_owned(), &first_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	run_deferred(mut host)
	layer.toggle_modal(factory('Second'.to_owned(), &second_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	run_deferred(mut host)
	assert builds.load() == 2 && drops.load() == 1 && host.opened == 2
	first := 'First'
	second := 'Second'
	missing_first := if view := layer.active_modal(&first) {
		drop_owned(view)
		false
	} else { true }
	assert missing_first
	mut held := layer.active_modal(&second) or { panic('downcast missing') }
	assert held.strong_count() == 2
	assert layer.hide_modal(mut app, mut host) or { panic(err) }
	assert host.current[0].id() == 10 && drops.load() == 1
	held.drop()
	assert drops.load() == 2
}
fn test_stashed_state_survives_command_modal_and_queued_reveal() {
	mut app := App{}
	original := new_focus_handle(10, release_focus)
	picker_focus := new_focus_handle(20, release_focus)
	command_focus := new_focus_handle(30, release_focus)
	register_reopenable_picker(&picker_focus, mut app)
	decision := arc.new_atomic(1)
	builds := arc.new_atomic(0)
	drops := arc.new_atomic(0)
	mut host := TestHost{current: [original.clone()]}
	layer := new()
	layer.toggle_modal(factory('Picker'.to_owned(), &picker_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	run_deferred(mut host)
	assert layer.hide_modal(mut app, mut host) or { panic(err) }
	assert layer.has_stashed_modal() && !layer.has_active_modal() && drops.load() == 0
	assert layer.reveal_stashed_modal(mut host) or { panic(err) }
	run_deferred(mut host)
	assert builds.load() == 1 && !layer.has_stashed_modal()
	decision.store(0)
	assert !(layer.hide_modal(mut app, mut host) or { panic(err) })
	decision.store(1)
	assert layer.hide_modal(mut app, mut host) or { panic(err) }
	layer.toggle_modal(factory('Command'.to_owned(), &command_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	run_deferred(mut host)
	assert !(layer.reveal_stashed_modal(mut host) or { panic(err) })
	assert layer.hide_modal(mut app, mut host) or { panic(err) }
	assert layer.has_active_modal() && !layer.has_stashed_modal()
	assert builds.load() == 2 && drops.load() == 1
	run_deferred(mut host)
	assert layer.hide_modal(mut app, mut host) or { panic(err) }
	layer.toggle_modal(factory('Command'.to_owned(), &command_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert !(layer.reveal_stashed_modal(mut host) or { panic(err) })
	layer.toggle_modal(factory('Command'.to_owned(), &command_focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert !layer.has_active_modal() && layer.has_stashed_modal()
}
fn test_focus_loss_retries_blocked_but_not_pending_and_dismiss_always_retries() {
	mut app := App{}
	focus := new_focus_handle(20, release_focus)
	decision := arc.new_atomic(0)
	builds := arc.new_atomic(0)
	drops := arc.new_atomic(0)
	mut host := TestHost{}
	layer := new()
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert !(layer.hide_modal(mut app, mut host) or { panic(err) })
	decision.store(1)
	focus_out := host.callbacks.pop()
	focus_out.invoke(mut app, mut host) or { panic(err) }
	assert !layer.has_active_modal() && !focus_out.active.load()
	decision.store(2)
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, false), mut app, mut host) or { panic(err) }
	assert !(layer.hide_modal(mut app, mut host) or { panic(err) })
	decision.store(1)
	second_focus_out := host.callbacks.pop()
	second_focus_out.invoke(mut app, mut host) or { panic(err) }
	assert layer.has_active_modal()
	dismiss := host.callbacks.pop()
	dismiss.invoke(mut app, mut host) or { panic(err) }
	assert !layer.has_active_modal() && layer.strong_count() == 1
}
fn consume_overlay(overlay Overlay) { drop_owned(overlay) }
fn test_overlay_and_shared_layer_retain_actual_view_and_cancel_subscriptions() {
	mut app := App{}
	focus := new_focus_handle(20, release_focus)
	decision := arc.new_atomic(1)
	builds := arc.new_atomic(0)
	drops := arc.new_atomic(0)
	mut host := TestHost{inside: false}
	mut layer := new()
	assert !layer.render(gpuicolor.black()).visible
	layer.toggle_modal(factory('Picker'.to_owned(), &focus, &decision, &builds, &drops, true), mut app, mut host) or { panic(err) }
	mut retained := layer.clone()
	layer.drop()
	assert retained.has_active_modal() && retained.strong_count() == 1
	overlay := retained.render(gpuicolor.hsla(0.2, 0.3, 0.4, 0.5))
	assert overlay.visible && overlay.absolute && overlay.size_full && overlay.inset_zero && overlay.occlude
	assert (overlay.background or { panic('missing fade') }).a == f32(0.4)
	assert overlay.content_top_rems == 5 && overlay.content_height_pixels == 0 && overlay.inner_occlude
	overlay.mouse_down(true, true, mut app, mut host) or { panic(err) }
	assert host.stopped == 1 && retained.has_active_modal()
	overlay.mouse_down(false, false, mut app, mut host) or { panic(err) }
	assert retained.has_active_modal()
	retained.drop()
	assert !host.callbacks[0].active.load() && !host.callbacks[1].active.load()
	assert drops.load() == 0
	overlay.mouse_down(false, true, mut app, mut host) or { panic(err) }
	consume_overlay(overlay)
	assert drops.load() == 1
	assert default_on_before_dismiss().should_dismiss && !default_fade_out_background()
}
