// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/repl/src/kernels/ssh_kernel.rs.
module replsshkernel

import sync.arc

pub const remote_server_project_id = u64(0)

pub struct NativeLease implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub fn handle(id u64, release fn (u64)) arc.Arc[NativeLease] {
	return arc.new(NativeLease{id, release})
}

// Typed fields read from the sibling remote kernelspec model.
pub struct SshRemoteKernelSpecification implements IClone {
pub:
	name string
	argv []string
}

pub struct SpawnKernelRequest implements IClone {
pub:
	kernel_name string
	working_directory string
	project_id u64
	command string
	args []string
}

pub struct SpawnKernelResponse implements IClone {
pub:
	kernel_id string
	connection_file string
}

pub struct KillKernelRequest implements IClone {
pub:
	kernel_id string
	project_id u64
}

pub struct PortForward implements IClone {
pub:
	local_port u16
	host string
	remote_port u16
}

pub struct CommandTemplate implements IClone {
pub:
	program string
	args []string
	env map[string]string
}

pub struct TunnelProcess implements Owned {
pub:
	process NativeLease
pub mut:
	stdout []NativeLease
	stderr []NativeLease
}

pub enum StreamKind { stdout stderr }

pub struct StreamTask implements Owned {
pub:
	kind StreamKind
	stream []NativeLease
}

pub struct ReadLine {
pub:
	line ?string
}

pub struct ConnectionInfo {
pub:
	document ConnectionDocument
}

pub struct Senders {
pub:
	request arc.Arc[NativeLease]
	stdin arc.Arc[NativeLease]
}

// Opaque protocol payloads retain future/unknown variants and all reply fields.
// The SSH backend only stores/retrieves them; Jupyter parsing is a sibling API.
pub struct ExecutionState implements IClone {
pub:
	wire_name string
}

pub struct KernelInfoReply implements IClone {
pub:
	wire_json string
}

pub struct SshRunningKernel implements Owned {
	request_sender arc.Arc[NativeLease]
	stdin_sender arc.Arc[NativeLease]
	working_directory_value string
	ssh_tunnel_process TunnelProcess
	local_connection_file string
	kernel_id string
	project arc.Arc[NativeLease]
	project_id u64
mut:
	execution_state_value ExecutionState
	kernel_info_value []KernelInfoReply
}

// Owned captured values of the source's window.spawn future. The scheduler
// token's Drop cancels a task that is discarded before it is awaited.
pub struct KernelTask implements Owned {
	spec SshRemoteKernelSpecification
	working_directory string
	project arc.Arc[NativeLease]
	session arc.Arc[NativeLease]
	client arc.Arc[NativeLease]
	remote_client []arc.Arc[NativeLease]
	project_id u64
	task NativeLease
}

pub struct ShutdownTask implements Owned {
	client arc.Arc[NativeLease]
	request KillKernelRequest
	task NativeLease
}
