// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1

pub struct ProjectCapture implements Owned {
pub:
	entity_id    u64
	native_lease u64
}

pub struct ProjectState implements IClone {
pub mut:
	entity_id      u64
	native_lease   u64
	strong_refs    int
	path_style     PathStyle
	configurations []acpv1.McpConfiguration
}

pub struct ElicitationLease implements Owned {
pub:
	entity_id    u64
	native_lease u64
}

pub fn (mut c AcpV2Connection) register_project_capture(capture ProjectCapture) ! {
	if capture.entity_id == 0 || capture.native_lease == 0 {
		return error('A project requires an actual native Entity lease')
	}
	if capture.entity_id in c.projects {
		return error('Project Entity lease is already registered')
	}
	c.projects[capture.entity_id] = ProjectState{ entity_id: capture.entity_id, native_lease: capture.native_lease, strong_refs: 1 }
}

fn (mut c AcpV2Connection) retain_project(project_id u64) bool {
	mut project := c.projects[project_id] or { return false }
	if project.native_lease == 0 || project.strong_refs <= 0 { return false }
	project.strong_refs++
	c.projects[project_id] = project
	return true
}

pub fn (mut c AcpV2Connection) release_project(project_id u64) {
	mut project := c.projects[project_id] or { return }
	if project.strong_refs <= 0 { return }
	project.strong_refs--
	c.projects[project_id] = project.clone()
	if project.strong_refs == 0 {
		c.queue_cleanup(NativeRequest{ kind: .release_entity_lease, project_id: project.entity_id, native_lease: project.native_lease })
	}
}

pub fn (mut c AcpV2Connection) release_elicitation_lease(lease ElicitationLease) {
	if lease.entity_id != c.elicitation_store_id || lease.native_lease != c.elicitation_native_lease || c.elicitation_strong_refs <= 0 {
		return
	}
	c.elicitation_strong_refs--
	if c.elicitation_strong_refs == 0 {
		c.queue_cleanup(NativeRequest{ kind: .release_entity_lease, native_lease: lease.native_lease })
	}
}

pub fn (mut c AcpV2Connection) acquire_thread_lease(thread_id u64) !ThreadLease {
	if !c.retain_thread(thread_id) { return error('Session has been released') }
	thread_state := c.threads[thread_id] or { return error('Session has been released') }
	return ThreadLease{ thread_id: thread_id, native_lease: thread_state.capture.native_lease }
}

pub struct ConnectionFacade implements IClone {
pub:
	agent_id              string
	sdk_connection_handle u64
}

pub fn (mut c AcpV2Connection) update_project_configuration(project_id u64, style PathStyle, configurations &[]acpv1.McpConfiguration) {
	mut project := c.projects[project_id] or { return }
	project.path_style = style
	project.configurations = configurations.clone()
	c.projects[project_id] = project
}
