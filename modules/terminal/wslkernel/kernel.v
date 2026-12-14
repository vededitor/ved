module wslkernel

import modules.terminal.nativekernel as native
import json2
import os
import sync.arc

pub fn peek_ports(ip &string,mut host Host) ![5]u16 {
	mut ports:=[5]u16{}
	for index in 0..5 { ports[index]=host.reserve_ephemeral_port(ip)! }
	return ports
}

pub fn (kernel &WslRunningKernel) str() string { return 'WslRunningKernel { process: ${kernel.process.get().api().id()} }' }

pub fn new_kernel(specification WslKernelSpecification,entity_id u64,working_directory string,fs arc.Arc[native.SharedFilesystem],session arc.Arc[native.Session]) StartTask {
	return StartTask{specification:specification,entity_id:entity_id,working_directory:working_directory,fs:fs,session:session}
}

pub fn (task StartTask) run(mut host Host) !WslRunningKernel {
	defer { drop_owned(task) }
	bind_ip:='127.0.0.1'
	connect_ip:='127.0.0.1'
	ports:=peek_ports(&bind_ip,mut host)!
	info:=native.ConnectionInfo{ip:bind_ip,stdin_port:ports[0],control_port:ports[1],hb_port:ports[2],shell_port:ports[3],iopub_port:ports[4],key:host.uuid(),kernel_name:'zed-wsl-${task.specification.name}'}
	runtime_dir:=host.runtime_dir()
	task.fs.get().api.create_dir(&runtime_dir) or { return error('Failed to create jupyter runtime dir "${runtime_dir}": ${err}') }
	connection_path:=os.join_path(runtime_dir,'kernel-zed-wsl-${task.entity_id}.json')
	task.fs.get().api.atomic_write(connection_path.clone(),json2.encode(&info))!
	connection_path_string:=connection_path.replace('\\','/')
	conversion:=native.Command{program:'wsl',args:['-d',task.specification.distro.clone(),'wslpath','-u',connection_path_string]}
	converted:=host.run_command(&conversion)!
	if !converted.success { return error('Failed to convert path to WSL path: ${converted.status_debug}; stdout: ${utf8_lossy(&converted.stdout)}; stderr: ${utf8_lossy(&converted.stderr)}') }
	converted_text:=utf8_lossy(&converted.stdout)
	wsl_connection_path:=rust_trim(&converted_text)
	if task.specification.kernelspec.argv.len==0 { return error('Empty argv in kernelspec ${task.specification.name}') }
	working_string:=task.working_directory.replace('\\','/')
	mut wsl_working_directory:=?string(none)
	if working_string.starts_with('/') {
		wsl_working_directory=working_string.clone()
	} else {
		working_conversion:=native.Command{program:'wsl',args:['-d',task.specification.distro.clone(),'wslpath','-u',working_string.clone()]}
		if output:=host.run_command(&working_conversion) {
			if output.success { text:=utf8_lossy(&output.stdout);wsl_working_directory=rust_trim(&text) }
		}
	}
	command:=kernel_command(&task.specification,&wsl_connection_path,wsl_working_directory,host.temporary_dir(),mut host)!
	process:=arc.new(own_process(host.spawn_process(command,true,true,true,true) or { return error('failed to start the kernel process: ${err}') }))
	defer { drop_owned(process) }
	session_id:=host.uuid()
	client_info:=native.ConnectionInfo{transport:info.transport.clone(),ip:connect_ip,stdin_port:info.stdin_port,control_port:info.control_port,hb_port:info.hb_port,shell_port:info.shell_port,iopub_port:info.iopub_port,signature_scheme:info.signature_scheme.clone(),key:info.key.clone(),kernel_name:info.kernel_name}
	host.timer(2000)
	if polled:=process.get().api().try_status() {
		if status:=polled.status {
			stderr:=read_early_stream(&process,.stderr)
			stdout:=read_early_stream(&process,.stdout)
			return error('WSL kernel process exited prematurely with status: ${status.debug}\nstderr: ${stderr}\nstdout: ${stdout}')
		}
	}
	topic:=''
	mut sockets:=StartupSockets{}
	defer { drop_owned(sockets) }
	sockets.values<<host.connect_iopub(&client_info,&topic,&session_id) or { return error('Failed to create iopub connection. Is `ipykernel` installed in the WSL environment? Try running `pip install ipykernel` inside your WSL distribution.: ${err}') }
	identity:=host.peer_identity(&session_id)!
	sockets.values<<host.connect_shell(&client_info,&session_id,identity.clone())!
	sockets.values<<host.connect_control(&client_info,&session_id)!
	sockets.values<<host.connect_stdin(&client_info,&session_id,identity)!
	stdin_socket:=sockets.values.pop()
	control:=sockets.values.pop()
	shell:=sockets.values.pop()
	iopub:=sockets.values.pop()
	request_tx,stdin_tx:=host.start_kernel_tasks(task.session.clone(),iopub,shell,control,stdin_socket)!
	if stderr:=process.get().api().take_stream(.stderr) { host.spawn_stream(StreamTask{stream:stderr,warn:true}) }
	if stdout:=process.get().api().take_stream(.stdout) { host.spawn_stream(StreamTask{stream:stdout,warn:false}) }
	cancelled:=arc.new_atomic(false)
	host.spawn_status(StatusTask{process:process.clone(),session:task.session.clone(),cancelled:cancelled.clone()})
	return WslRunningKernel{process:process.clone(),connection_path:connection_path,process_status_task:[StatusTaskGuard{cancelled:cancelled}],working_directory:task.working_directory.clone(),request_sender:request_tx,stdin_sender:stdin_tx,execution_state:.idle,cleanup:host.connection_file_cleanup()}
}

fn read_early_stream(process &arc.Arc[ProcessResource],kind StreamKind) string {
	if stream:=process.get().api().take_stream(kind) {
		if bytes:=stream.api().read_all() { return utf8_lossy(&bytes) }
	}
	return ''
}

pub fn (task StreamTask) run(mut host Host) {
	defer { drop_owned(task) }
	for {
		line:=task.stream.api().next_line()
		if line.done || line.failure!=none { break }
		if task.warn { message:='wsl kernel stderr: ${line.text}';host.log(.warning,&message) }
	}
}

pub fn (task StatusTask) run(mut host Host) {
	defer { drop_owned(task) }
	if task.cancelled.load() { return }
	mut message:=''
	if status:=task.process.get().api().wait_status(&task.cancelled) {
		if task.cancelled.load() || status.success { return }
		message='WSL kernel: kernel process exited with status: ${status.debug}'
	} else {
		if task.cancelled.load() { return }
		message='WSL kernel: kernel process exited with error: ${err}'
	}
	task.session.get().api.kernel_errored(&message)
	task.session.get().api.notify()
}

pub fn (kernel &WslRunningKernel) request_tx() native.Sender { return kernel.request_sender.clone() }
pub fn (kernel &WslRunningKernel) stdin_tx() native.Sender { return kernel.stdin_sender.clone() }
pub fn (kernel &'a WslRunningKernel) working_directory['a]() &'a string { return &kernel.working_directory }
pub fn (kernel &'a WslRunningKernel) execution_state['a]() &'a native.ExecutionState { return &kernel.execution_state }
pub fn (mut kernel WslRunningKernel) set_execution_state(state native.ExecutionState) { kernel.execution_state=state }
pub fn (kernel &'a WslRunningKernel) kernel_info['a]() ?&'a native.KernelInfoReply { if kernel.kernel_info.len>0 { return &kernel.kernel_info[0] };return none }
pub fn (mut kernel WslRunningKernel) set_kernel_info(info native.KernelInfoReply) { kernel.kernel_info.clear();kernel.kernel_info<<info }
pub fn (mut kernel WslRunningKernel) force_shutdown() ! { kernel.kill() }
pub fn (mut kernel WslRunningKernel) kill() {
	kernel.process_status_task.clear()
	kernel.request_sender.close_channel()
	kernel.process.get().api().kill() or {}
}
pub fn (mut kernel WslRunningKernel) drop() {
	if kernel.dropped { return };kernel.dropped=true
	kernel.cleanup.remove_file(&kernel.connection_path) or {}
	kernel.request_sender.close_channel()
	kernel.process.get().api().kill() or {}
	kernel.process_status_task.clear()
	kernel.process.drop()
	unsafe { kernel.connection_path.free() }
	unsafe { kernel.working_directory.free() }
	unsafe { kernel.process_status_task.free() }
	kernel.request_sender.channel.drop()
	kernel.stdin_sender.channel.drop()
	for kernel.kernel_info.len>0 { drop_owned(kernel.kernel_info.pop()) }
	unsafe { kernel.kernel_info.free() }
	drop_owned(kernel.cleanup)
}
