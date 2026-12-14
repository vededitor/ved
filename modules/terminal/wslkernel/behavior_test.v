// vtest vflags: -ownership
module wslkernel

import json2
import modules.terminal.nativekernel as native
import sync.arc

struct Trace implements Owned {
mut:
	files map[string]string
	created []string
	removed []string
	errors []string
	notifications int
}
struct TestFs implements Owned { trace arc.Arc[Trace] fail_create bool fail_write bool }
fn (fs &TestFs) is_dir(_path &string) bool { return false }
fn (fs &TestFs) load(_path &string) !string { return error('not used') }
fn (fs &TestFs) read_dir(_path &string) ![]native.DirectoryEntry { return error('not used') }
fn (fs &TestFs) create_dir(path &string) ! {
	if fs.fail_create { return error('create denied') }
	mut trace:=unsafe { fs.trace.get() };trace.created<<path.clone()
}
fn (fs &TestFs) atomic_write(path string,content string) ! {
	if fs.fail_write { return error('write denied') }
	mut trace:=unsafe { fs.trace.get() };trace.files[path]=content
}
fn (fs &TestFs) remove_file(_path &string) ! { return error('Drop must use native file cleanup') }
struct SessionMock implements Owned { trace arc.Arc[Trace] }
fn (session &SessionMock) kernel_errored(message &string) { mut trace:=unsafe { session.trace.get() };trace.errors<<message.clone() }
fn (session &SessionMock) notify() { mut trace:=unsafe { session.trace.get() };trace.notifications++ }
struct SinkMock implements Owned { closed arc.Atomic[int] }
fn (sink &SinkMock) send(_message string) ! { if sink.closed.load()>0 { return error('closed') } }
fn (sink &SinkMock) close_channel() { sink.closed.add(1) }
struct SocketMock implements Owned { closed arc.Atomic[int] }
fn (socket &SocketMock) close() { socket.closed.add(1) }
struct StreamMock implements Owned {
	content []u8
	position arc.Atomic[int]
	closed arc.Atomic[int]
	read_failure bool
}
fn (stream &StreamMock) next_line() StreamLine {
	if stream.read_failure { return StreamLine{failure:'stream failed'} }
	lines:=utf8_lossy(&stream.content).split_into_lines()
	index:=stream.position.add(1)
	if index>=lines.len { return StreamLine{done:true} }
	return StreamLine{text:lines[index].clone()}
}
fn (stream &StreamMock) read_all() ![]u8 { if stream.read_failure { return error('read failed') };return stream.content.clone() }
fn (stream &StreamMock) close() { stream.closed.add(1) }
struct ProcessMock implements Owned {
	killed arc.Atomic[int]
	released arc.Atomic[int]
	streams_closed arc.Atomic[int]
	stderr_taken arc.Atomic[bool]
	stdout_taken arc.Atomic[bool]
	early bool
	poll_error bool
	wait_success bool = true
	wait_failure bool
	read_failure bool
}
fn (process &ProcessMock) id() int { return 43 }
fn (process &ProcessMock) try_status() !StatusPoll {
	if process.poll_error { return error('poll failed') }
	if process.early { return StatusPoll{status:native.ExitStatus{success:false,debug:'exit status: 9'}} }
	return StatusPoll{}
}
fn (process &ProcessMock) take_stream(kind StreamKind) ?Stream {
	if kind==.stderr {
		if process.stderr_taken.load() { return none }
		process.stderr_taken.store(true)
		return own_stream(StreamMock{content:'diagnostic one\ndiagnostic two\n'.bytes(),position:arc.new_atomic(0),closed:process.streams_closed.clone(),read_failure:process.read_failure})
	}
	if process.stdout_taken.load() { return none }
	process.stdout_taken.store(true)
	return own_stream(StreamMock{content:'ignored stdout\n'.bytes(),position:arc.new_atomic(0),closed:process.streams_closed.clone(),read_failure:process.read_failure})
}
fn (process &ProcessMock) wait_status(_cancelled &arc.Atomic[bool]) !native.ExitStatus {
	if process.wait_failure { return error('wait failed') }
	return native.ExitStatus{success:process.wait_success,debug:'exit status: 1'}
}
fn (process &ProcessMock) kill() ! { process.killed.add(1) }
fn (process &ProcessMock) close() { process.released.add(1) }
struct TestHost {
mut:
	trace arc.Arc[Trace] = arc.new(Trace{})
	port int = 9000
	uuid_counter int
	commands []native.Command
	spawned []native.Command
	steps []string
	logs []string
	stream_tasks []StreamTask
	status_tasks []StatusTask
	killed arc.Atomic[int] = arc.new_atomic(0)
	released arc.Atomic[int] = arc.new_atomic(0)
	sockets_closed arc.Atomic[int] = arc.new_atomic(0)
	request_closed arc.Atomic[int] = arc.new_atomic(0)
	stdin_closed arc.Atomic[int] = arc.new_atomic(0)
	streams_closed arc.Atomic[int] = arc.new_atomic(0)
	distro_bytes []u8
	distro_failure bool
	distro_error bool
	kernels map[string]string
	command_failures []string
	command_errors []string
	connection_failure bool
	working_failure bool
	working_error bool
	port_failure bool
	failed_stage string
	iopub_failure bool
	spawn_failure bool
	early bool
	poll_error bool
	wait_success bool = true
	wait_failure bool
	read_failure bool
}
fn (mut host TestHost) reserve_ephemeral_port(ip &string) !u16 { assert *ip=='127.0.0.1';if host.port_failure { return error('bind failed') };host.port++;return u16(host.port) }
fn (mut host TestHost) runtime_dir() string { return '/run/jupyter' }
fn (mut host TestHost) temporary_dir() string { return 'C:/Windows/Temp' }
fn (mut host TestHost) connection_file_cleanup() FileCleanup {
	trace:=host.trace.clone()
	return FileCleanup{remove_file:fn [trace] (path &string) ! { mut events:=unsafe { trace.get() };events.files.delete(*path);events.removed<<path.clone() }}
}
fn (mut host TestHost) uuid() string { host.uuid_counter++;return 'uuid-${host.uuid_counter}' }
fn (mut host TestHost) run_command(command &native.Command) !CommandOutput {
	host.commands<<command.clone()
	if command.args==['-l','-q'] {
		if host.distro_error { return error('wsl unavailable') }
		return CommandOutput{success:!host.distro_failure,stdout:host.distro_bytes.clone()}
	}
	if command.args[2]=='wslpath' {
		if command.args[4].contains('kernel-zed-wsl-') {
			return CommandOutput{success:!host.connection_failure,status_debug:'exit code: 1',stdout:'/mnt/c/runtime/connection.json\n'.bytes(),stderr:'conversion diagnostic'.bytes()}
		}
		if host.working_error { return error('invalid working directory') }
		return CommandOutput{success:!host.working_failure,stdout:' /mnt/c/project dir \n'.bytes()}
	}
	assert command.args[2..]==['bash','-l','-c','jupyter kernelspec list --json']
	distro:=command.args[1]
	if distro in host.command_errors { return error('exec failed') }
	if distro in host.command_failures { return CommandOutput{success:false} }
	return CommandOutput{success:true,stdout:(host.kernels[distro] or { 'invalid' }).bytes()}
}
fn (mut host TestHost) spawn_process(command native.Command,piped_stdin bool,piped_stdout bool,piped_stderr bool,kill_on_drop bool) !ProcessApi {
	assert piped_stdin && piped_stdout && piped_stderr && kill_on_drop
	host.spawned<<command
	if host.spawn_failure { return error('spawn denied') }
	return ProcessMock{killed:host.killed.clone(),released:host.released.clone(),streams_closed:host.streams_closed.clone(),stderr_taken:arc.new_atomic(false),stdout_taken:arc.new_atomic(false),early:host.early,poll_error:host.poll_error,wait_success:host.wait_success,wait_failure:host.wait_failure,read_failure:host.read_failure}
}
fn (mut host TestHost) timer(milliseconds u64) { assert milliseconds==2000;host.steps<<'timer' }
fn (mut host TestHost) connect_iopub(info &native.ConnectionInfo,topic &string,session_id &string) !native.Socket {
	assert *topic=='' && info.ip=='127.0.0.1' && info.stdin_port==9001 && info.iopub_port==9005
	assert *session_id=='uuid-2';host.steps<<'iopub'
	if host.iopub_failure { return error('connect refused') }
	return native.own_socket(SocketMock{closed:host.sockets_closed.clone()})
}
fn (mut host TestHost) peer_identity(session_id &string) !string { host.steps<<'identity';if host.failed_stage=='identity' { return error('identity failed') };return 'peer-${*session_id}' }
fn (mut host TestHost) connect_shell(_info &native.ConnectionInfo,_session_id &string,identity string) !native.Socket { assert identity=='peer-uuid-2';host.steps<<'shell';if host.failed_stage=='shell' { return error('shell failed') };return native.own_socket(SocketMock{closed:host.sockets_closed.clone()}) }
fn (mut host TestHost) connect_control(_info &native.ConnectionInfo,_session_id &string) !native.Socket { host.steps<<'control';if host.failed_stage=='control' { return error('control failed') };return native.own_socket(SocketMock{closed:host.sockets_closed.clone()}) }
fn (mut host TestHost) connect_stdin(_info &native.ConnectionInfo,_session_id &string,identity string) !native.Socket { assert identity=='peer-uuid-2';host.steps<<'stdin';if host.failed_stage=='stdin' { return error('stdin failed') };return native.own_socket(SocketMock{closed:host.sockets_closed.clone()}) }
fn (mut host TestHost) start_kernel_tasks(session arc.Arc[native.Session],iopub native.Socket,shell native.Socket,control native.Socket,stdin_socket native.Socket) !(native.Sender,native.Sender) {
	host.steps<<'start';drop_owned(session);drop_owned(iopub);drop_owned(shell);drop_owned(control);drop_owned(stdin_socket)
	if host.failed_stage=='start' { return error('start failed') }
	return native.Sender{channel:arc.new(native.Channel{api:SinkMock{closed:host.request_closed.clone()}})},native.Sender{channel:arc.new(native.Channel{api:SinkMock{closed:host.stdin_closed.clone()}})}
}
fn (mut host TestHost) spawn_stream(task StreamTask) { host.stream_tasks<<task }
fn (mut host TestHost) spawn_status(task StatusTask) { host.status_tasks<<task }
fn (mut host TestHost) join_discovery(tasks []DiscoveryTask) []WslKernelSpecification {
	mut all:=[]WslKernelSpecification{}
	for task in tasks { owned_task:=DiscoveryTask{distro:task.distro.clone()};all<<owned_task.run(mut host) }
	return all
}
fn (mut host TestHost) build_python_exec_shell_script(arguments &string,cd_command &string,set_env_command &string) string { return '${*cd_command}${*set_env_command}PYTHON_RESOLVER ${*arguments}' }
fn (mut host TestHost) log(level native.LogLevel,message &string) { host.logs<<'${level}: ${*message}' }
fn (mut host TestHost) drain() {
	for host.stream_tasks.len>0 { task:=host.stream_tasks.pop();task.run(mut host) }
	for host.status_tasks.len>0 { task:=host.status_tasks.pop();task.run(mut host) }
}
fn specification() WslKernelSpecification { return WslKernelSpecification{name:'python',distro:'Ubuntu',kernelspec:JupyterKernelspec{argv:['python3','-f','{connection_file}'],display_name:'Python',language:'python'}} }
fn start(working_directory string,mut host TestHost) !WslRunningKernel {
	fs:=arc.new(native.SharedFilesystem{api:TestFs{trace:host.trace.clone()}})
	session:=arc.new(native.Session{api:SessionMock{trace:host.trace.clone()}})
	task:=new_kernel(specification(),8,working_directory,fs,session)
	return task.run(mut host)
}
fn kernel_json() string { return '{"kernelspecs":{"python3":{"resource_dir":"ignored","spec":{"argv":["python","-f","{connection_file}"],"display_name":"Python 3","language":"python","interrupt_mode":null,"env":{"A":"one"},"metadata":{"nested":{"enabled":true}},"unknown":123}}},"extra":false}' }

fn test_shell_quoting_and_kernel_command_paths() {
	arguments:=['abc','with space',"a'b",'',r'$HOME']
	assert quote_posix_shell_arguments(&arguments) or {panic(err)}=="abc 'with space' 'a'\"'\"'b' '' '\$HOME'"
	nul:=[u8(97),0,98].bytestr()
	if _ := quote_posix(&nul) { assert false } else { assert err.msg().contains('NUL') }
	mut host:=TestHost{}
	path:='/runtime/connect file.json'
	absolute:=WslKernelSpecification{name:'absolute',distro:'D',kernelspec:JupyterKernelspec{argv:['/usr/bin/python','-f','{connection_file}','--file={connection_file}'],env:{'NAME':'a b'}}}
	cmd:=kernel_command(&absolute,&path,'/work dir','/tmp',mut host) or { panic(err) }
	assert cmd.args[..4]==['-d','D','--cd','/work dir'] && cmd.cwd=='/tmp'
	assert cmd.args[7]=="cd '/work dir' && exec env 'NAME=a b' /usr/bin/python -f '/runtime/connect file.json' '--file={connection_file}'"
	for executable in ['python','python3','.venv/bin/python','julia'] {
		relative:=WslKernelSpecification{name:'relative',distro:'D',kernelspec:JupyterKernelspec{argv:[executable.clone(),'{connection_file}'],env:{'KEY':'value'}}}
		command:=kernel_command(&relative,&path,none,'/tmp',mut host) or {panic(err)}
		assert command.args==['-d','D','bash','-l','-c',"export KEY=value; PYTHON_RESOLVER '/runtime/connect file.json'"]
	}
	bad:=WslKernelSpecification{name:'empty'}
	if _ := kernel_command(&bad,&path,none,'/tmp',mut host) { assert false } else { assert err.msg()=='Empty argv in kernelspec empty' }
}

fn test_lossy_unicode_detection_and_permissive_specs() {
	utf16:=[u8(65),0,0x3d,0xd8,0x00,0xde,0x00,0xd8,0x42,0,0xff]
	assert distro_output(&utf16)=='A😀�B'
	utf8:=[u8(0x61),0xe2,0x82,0x62,0xff,0xf0,0x9f]
	assert utf8_lossy(&utf8)=='a�b��'
	bom:=[u8(0xff),0xfe,65,0]
	assert distro_output(&bom)==utf8_lossy(&bom)
	padded:='\u0085\u2003 Ubuntu \u3000'
	assert rust_trim(&padded)=='Ubuntu'
	text:=kernel_json();distro:='Ubuntu'
	parsed:=parse_kernel_specs(&text,&distro) or {panic(err)}
	assert parsed.len==1 && parsed[0].name=='python3' && parsed[0].distro==distro
	assert parsed[0].kernelspec.interrupt_mode==none
	assert (parsed[0].kernelspec.env or {panic('env')})['A']=='one'
	metadata:=(parsed[0].kernelspec.metadata or {panic('metadata')}).clone()
	nested:=metadata['nested'] or {panic('nested')}
	assert nested.encoded=='{"enabled":true}'
	for bad in ['{}','{"kernelspecs":[]}',text.replace('"language":"python"','"language":1'),text.replace('"A":"one"','"A":1'),text.replace('"argv":["python","-f","{connection_file}"]','"argv":[1]')] {
		parse_kernel_specs(&bad,&distro) or { continue }
		assert false
	}
}

fn test_discovery_keeps_successful_distros_and_logs_independent_failures() {
	mut host:=TestHost{distro_bytes:' Ubuntu \r\n\nBadJson\nBadExit\nBadExec\nDebian\n'.bytes(),kernels:{'Ubuntu':kernel_json(),'Debian':kernel_json()},command_failures:['BadExit'],command_errors:['BadExec']}
	found:=wsl_kernel_specifications(mut host) or {panic(err)}
	assert found.len==2 && found[0].distro=='Ubuntu' && found[1].distro=='Debian'
	assert host.commands.len==6 && host.logs.len==3
	assert host.logs[0].contains('parse error') && host.logs[0].contains('JSON: invalid')
	assert host.logs[1].contains('command failed') && host.logs[2].contains('exec failed')
	for error_case in [false,true] {
		mut missing:=TestHost{distro_error:error_case,distro_failure:!error_case}
		assert (wsl_kernel_specifications(mut missing) or {panic(err)}).len==0
		assert missing.commands.len==1
	}
	mut utf16:=TestHost{distro_bytes:[u8(68),0,0x0d,0,0x0a,0],kernels:{'D':kernel_json()}}
	assert (wsl_kernel_specifications(mut utf16) or {panic(err)})[0].distro=='D'
}

fn test_startup_handshake_state_channel_ownership_and_drop() {
	mut host:=TestHost{}
	{
		mut kernel:=start('/home/me',mut host) or {panic(err)}
		assert host.steps==['timer','iopub','identity','shell','control','stdin','start']
		assert host.commands.len==1 && host.spawned.len==1
		assert host.commands[0].args==['-d','Ubuntu','wslpath','-u','/run/jupyter/kernel-zed-wsl-8.json']
		assert host.spawned[0].cwd=='C:/Windows/Temp'
		assert host.spawned[0].args==['-d','Ubuntu','--cd','/home/me','bash','-l','-c','cd /home/me && PYTHON_RESOLVER -f /mnt/c/runtime/connection.json']
		content:=host.trace.get().files['/run/jupyter/kernel-zed-wsl-8.json'] or {panic('connection file')}
		info:=json2.decode[native.ConnectionInfo](content) or {panic(err)}
		assert info.key=='uuid-1' && info.transport=='tcp' && info.signature_scheme=='hmac-sha256'
		assert info.shell_port==9004 && (info.kernel_name or {''})=='zed-wsl-python'
		assert *kernel.working_directory()=='/home/me' && *kernel.execution_state()==.idle && kernel.kernel_info()==none
		kernel.set_execution_state(.busy)
		kernel.set_kernel_info(native.KernelInfoReply{implementation:'python'})
		assert *kernel.execution_state()==.busy && (kernel.kernel_info() or {panic('info')}).implementation=='python'
		assert kernel.str()=='WslRunningKernel { process: 43 }'
		request:=kernel.request_tx();stdin_sender:=kernel.stdin_tx()
		request.send('request') or {panic(err)}
		kernel.force_shutdown() or {panic(err)}
		assert host.request_closed.load()==1 && host.stdin_closed.load()==0
		stdin_sender.send('stdin remains open') or {panic(err)}
		request.send('closed') or {assert err.msg()=='closed'}
	}
	host.drain()
	assert host.trace.get().removed==['/run/jupyter/kernel-zed-wsl-8.json']
	assert host.trace.get().notifications==0 && host.killed.load()==2
	assert host.released.load()==1 && host.sockets_closed.load()==4 && host.streams_closed.load()==2
	assert host.logs.len==2 && host.logs[0].contains('diagnostic one') && host.logs[1].contains('diagnostic two')
}

fn test_working_directory_conversion_fallback_and_ignored_try_status_errors() {
	mut converted:=TestHost{poll_error:true}
	{
		kernel:=start('C:\\project dir',mut converted) or {panic(err)}
		assert converted.commands[1].args[4]=='C:/project dir'
		assert converted.spawned[0].args[2..4]==['--cd','/mnt/c/project dir']
		assert converted.spawned[0].args[7].starts_with("cd '/mnt/c/project dir' && ")
		assert *kernel.working_directory()=='C:\\project dir'
	}
	converted.drain()
	for error_case in [false,true] {
		mut fallback:=TestHost{working_failure:!error_case,working_error:error_case}
		{
			kernel:=start('X:\\unavailable',mut fallback) or {panic(err)}
			assert fallback.spawned[0].args[2..5]==['bash','-l','-c']
			assert fallback.spawned[0].args[5].starts_with('PYTHON_RESOLVER')
		}
		fallback.drain()
	}
}

fn test_startup_errors_preserve_context_and_early_process_output() {
	mut early:=TestHost{early:true}
	if _ := start('/work',mut early) { assert false } else {
		assert err.msg().contains('prematurely with status: exit status: 9')
		assert err.msg().contains('stderr: diagnostic one\ndiagnostic two') && err.msg().contains('stdout: ignored stdout')
	}
	assert early.steps==['timer']
	assert early.released.load()==1
	assert early.streams_closed.load()==2
	mut read_failure:=TestHost{early:true,read_failure:true}
	if _ := start('/work',mut read_failure) { assert false } else {assert err.msg().ends_with('stderr: \nstdout: ')}
	mut conversion:=TestHost{connection_failure:true}
	if _ := start('/work',mut conversion) { assert false } else {assert err.msg().contains('Failed to convert path to WSL path')}
	assert conversion.spawned.len==0
	mut iopub:=TestHost{iopub_failure:true}
	if _ := start('/work',mut iopub) { assert false } else {assert err.msg().contains('pip install ipykernel') && err.msg().contains('connect refused')}
	assert iopub.released.load()==1
	mut spawn_failure:=TestHost{spawn_failure:true}
	if _ := start('/work',mut spawn_failure) { assert false } else {assert err.msg().contains('failed to start the kernel process: spawn denied')}
	mut ports:=TestHost{port_failure:true}
	if _ := start('/work',mut ports) { assert false } else {assert err.msg()=='bind failed'}
	assert ports.commands.len==0
	for index,stage in ['identity','shell','control','stdin','start'] {
		mut failing:=TestHost{failed_stage:stage.clone()}
		if _ := start('/work',mut failing) { assert false } else { assert err.msg()=='${stage} failed' }
		assert failing.released.load()==1
		assert failing.sockets_closed.load()==if index==0 {1} else {index}
		assert failing.trace.get().removed.len==0
	}
}

fn test_process_exit_notifications_success_cancellation_and_stream_errors() {
	for kind in 0..4 {
		mut host:=TestHost{wait_success:kind==0,wait_failure:kind==2,read_failure:true}
		{
			mut kernel:=start('/home',mut host) or {panic(err)}
			if kind==3 {kernel.kill()}
			host.drain()
			assert host.logs.len==0
			if kind==1 { assert host.trace.get().errors==['WSL kernel: kernel process exited with status: exit status: 1'] }
			else if kind==2 { assert host.trace.get().errors==['WSL kernel: kernel process exited with error: wait failed'] }
			else { assert host.trace.get().errors.len==0 }
			assert host.trace.get().notifications==if kind in [1,2] {1} else {0}
		}
		assert host.released.load()==1 && host.streams_closed.load()==2
	}
}
