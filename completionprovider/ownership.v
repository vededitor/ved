// SPDX-License-Identifier: GPL-3.0-or-later
module completionprovider

import sync.arc

pub fn new_host(id u64, api NativeApi) Host {
	$if !ownership ? {
		$compile_error('completionprovider requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ id: id, api: api }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

pub fn (host &Host) strong_count() u64 { return host.core.strong_count() }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut core HostCore) drop() { core.api.release(core.id) }

// Adopt one native owner. Copies share a real Arc allocation; the final owner
// invokes release_handle exactly once. WeakHandle does not retain the object.
pub fn adopt(host Host, kind HandleKind, id u64) Handle {
	return Handle{ core: arc.new(HandleCore{ host: host, kind: kind, id: id }) }
}

pub fn (value &Handle) clone() Handle { return Handle{ core: value.core.clone() } }

pub fn (value &Handle) id() u64 { return value.core.get().id }

pub fn (value &Handle) kind() HandleKind { return value.core.get().kind }

pub fn (value &Handle) strong_count() u64 { return value.core.strong_count() }

pub fn adopt_generation(host Host, kind HandleKind, identity NativeIdentity) Handle {
	return Handle{ core: arc.new(HandleCore{ host: host, kind: kind, id: identity.id, generation: identity.generation }) }
}

pub fn (value &Handle) downgrade() WeakHandle {
	c := value.core.get()
	h := c.host.core.get()
	token := h.api.downgrade_handle(h.id, c.kind, NativeIdentity{ id: c.id, generation: c.generation })
	return WeakHandle{ core: arc.new(WeakCore{ host: c.host.clone(), kind: c.kind, token: token }) }
}

pub fn same_handle(a &Handle, b &Handle) bool {
	ca := a.core.get()
	cb := b.core.get()
	return arc.ptr_eq(&ca.host.core, &cb.host.core) && ca.kind == cb.kind && ca.id == cb.id && ca.generation == cb.generation
}

@[markused]
pub fn (mut value Handle) drop() { value.core.drop() }

@[markused]
fn (mut core HandleCore) drop() {
	api := core.host.core.get()
	if core.id != 0 { api.api.release_handle(api.id, core.kind, core.id, core.generation) }
	core.host.drop()
}

pub fn (value &WeakHandle) clone() WeakHandle { return WeakHandle{ core: value.core.clone() } }

pub fn (value &WeakHandle) upgrade() ?Handle {
	if value.core.strong_count() == 0 { return none }
	c := value.core.get()
	h := c.host.core.get()
	if c.token == 0 { return none }
	identity := h.api.upgrade_handle(h.id, c.kind, c.token) or { return none }
	return adopt_generation(c.host.clone(), c.kind, identity)
}

@[markused]
pub fn (mut value WeakHandle) drop() { value.core.drop() }

pub fn new_delegate(id u64, api DelegateApi) Delegate {
	return Delegate{ core: arc.new(DelegateCore{ id: id, api: api }) }
}

pub fn (value &Delegate) clone() Delegate { return Delegate{ core: value.core.clone() } }

pub fn (value &Delegate) strong_count() u64 { return value.core.strong_count() }

@[markused]
pub fn (mut value Delegate) drop() { value.core.drop() }

@[markused]
fn (mut core DelegateCore) drop() { core.api.release(core.id) }

pub fn (value &Delegate) supported_modes() []PromptContextType {
	c := value.core.get()
	return c.api.supported_modes(c.id)
}

pub fn (value &Delegate) supports_context(mode PromptContextType) bool {
	return mode in value.supported_modes()
}

pub fn (value &Delegate) supports_images() bool {
	c := value.core.get()
	return c.api.supports_images(c.id)
}

pub fn (value &Delegate) available_commands() []AvailableCommand {
	c := value.core.get()
	return c.api.available_commands(c.id)
}

pub fn (value &Delegate) available_skills() []AvailableSkill {
	c := value.core.get()
	return c.api.available_skills(c.id)
}

pub fn (value &Delegate) available_local_commands() []PromptLocalCommand {
	c := value.core.get()
	return c.api.available_local_commands(c.id)
}

pub fn (value &Delegate) run_local_command(command PromptLocalCommand) {
	c := value.core.get()
	c.api.run_local_command(c.id, command)
}

pub fn (value &Delegate) confirm_command() {
	c := value.core.get()
	c.api.confirm_command(c.id)
}

// Notify before capturing candidates. Lazy work becomes visible next invocation.
// BEGIN completion_provider adapted L471
// Called once each time the user opens slash-command autocomplete
// END completion_provider adapted
// BEGIN completion_provider adapted L472
// in the editor this delegate serves. Implementations may use it
// END completion_provider adapted
// BEGIN completion_provider adapted L473
// to lazily kick off work that produces commands (for example,
// END completion_provider adapted
// BEGIN completion_provider adapted L474
// scanning the global skills directory). The default is a no-op.
// END completion_provider adapted
pub fn (value &Delegate) slash_autocomplete_invoked() {
	c := value.core.get()
	c.api.slash_autocomplete_invoked(c.id)
}

fn new_native_task(host Host, kind TaskKind, id u64) NativeTask {
	return NativeTask{ host: host, kind: kind, id: id }
}

@[markused]
pub fn (mut task NativeTask) drop() {
	if task.id != 0 {
		c := task.host.core.get()
		c.api.release_task(c.id, task.kind, task.id, !task.finished)
		task.id = 0
	}
	task.host.drop()
}

pub fn new_provider(host Host, source Delegate, editor WeakHandle, mention_set Handle, workspace WeakHandle) PromptCompletionProvider {
	return PromptCompletionProvider{ host: host, source: source, editor: editor, mention_set: mention_set, workspace: workspace }
}

pub fn (value &PromptCompletionProvider) retained() PromptCompletionProvider {
	return new_provider(value.host.clone(), value.source.clone(), value.editor.clone(), value.mention_set.clone(), value.workspace.clone())
}

pub fn (value &Confirm) clone() Confirm { return Confirm{ core: value.core.clone() } }

@[markused]
pub fn (mut value Confirm) drop() { value.core.drop() }

fn new_confirm(value Confirmation) Confirm { return Confirm{ core: arc.new(value) } }

@[markused]
fn (mut core WeakCore) drop() {
	c := core.host.core.get()
	if core.token != 0 { c.api.release_weak(c.id, core.kind, core.token) }
	core.host.drop()
}
