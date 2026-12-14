// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub struct InitializeAction implements Owned, Drop {
	host Host
mut:
	released bool
}

pub struct WorkspaceAction implements Owned, Drop {
	host Host
mut:
	released bool
}

pub struct ModalFactory implements Owned, Drop {
	host      Host
	workspace WeakObject
mut:
	released bool
}

pub fn (action &InitializeAction) action_name() string { return 'projects::InitializeDevContainer' }

pub fn (action &InitializeAction) denies_unknown_fields() bool { return true }

pub fn init(host &Host) ! {
	host.backend().install(&host.backend().resource, InitializeAction{ host: host.clone() })!
}

pub fn run_initialize_action(action &InitializeAction) ! {
	action.host.backend().active_workspace(&action.host.backend().resource, WorkspaceAction{ host: action.host.clone() })!
}

pub fn run_workspace_action(action WorkspaceAction, workspace Object) ! {
	defer { drop_owned(action) }
	factory := ModalFactory{ host: action.host.clone(), workspace: workspace.downgrade() }
	action.host.backend().toggle_modal(&action.host.backend().resource, workspace, factory)!
}

pub fn create_modal(factory ModalFactory) !Modal {
	defer { drop_owned(factory) }
	return new_modal(factory.workspace.clone(), factory.host.clone())!
}

@[markused]
pub fn (mut action InitializeAction) drop() {
	if action.released { return }
	action.released = true
	action.host.drop()
}

@[markused]
pub fn (mut action WorkspaceAction) drop() {
	if action.released { return }
	action.released = true
	action.host.drop()
}

@[markused]
pub fn (mut factory ModalFactory) drop() {
	if factory.released { return }
	factory.released = true
	factory.workspace.drop()
	factory.host.drop()
}
