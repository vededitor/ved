// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxendtoend

// Ordinary fixture and network scenarios. Excluded operational isolation
// probes remain recorded in the incomplete source map, without payloads.
pub fn table(root string, world &World) !Table {
	mut t := new_table(root)
	// Source scenario at line 713.
	t.push('read an allowed file', [file('proj/app.txt', 'app')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .read , path: relative_path('proj/app.txt')! }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 723.
	t.push('read a file no rule allows', [file('proj/app.txt', 'app')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .read , path: relative_path('proj/app.txt')! }, Expected{ kind: .denied }, .loader_only, world)
	// Source scenario at line 733.
	t.push('write into a writable grant', [directory('proj')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .write , path: relative_path('proj/new.txt')! }, Expected{ kind: .allowed }, .writable, world)
	t.after([contents('proj/new.txt', 'content\n')!])
	// Source scenario at line 747.
	t.push('a write-only policy still denies reads', [file('proj/app.txt', 'app')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .read , path: relative_path('proj/app.txt')! }, Expected{ kind: .denied }, .loader_only, world)
	// Source scenario at line 757.
	t.push('create directories, rename, link, delete inside a grant', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .ordinary_file_sequence }, Expected{ kind: .allowed }, .writable, world)
	// Source scenario at line 770.
	t.push('TMPDIR is writable', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .write_temp , path: relative_path('f.txt')! }, Expected{ kind: .allowed }, .writable, world)
	// Source scenario at line 778.
	t.push('/dev/null, /dev/stderr and pipes are usable', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .devices }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 788.
	t.push('the command\'s own /proc entries are readable', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .own_proc }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 796.
	t.push('the command has no capabilities', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .no_capabilities }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 804.
	t.push('the command\'s namespaces are private', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .namespaces }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 812.
	t.push('append to a file in a grant', [file('proj/log.txt', 'line one\n')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .append , path: relative_path('proj/log.txt')! }, Expected{ kind: .allowed }, .writable, world)
	t.after([contents('proj/log.txt', 'line one\ncontent\n')!])
	// Source scenario at line 826.
	t.push('create a directory in a grant', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .create_directory , path: relative_path('proj/a/b/c')! }, Expected{ kind: .allowed }, .writable, world)
	// Source scenario at line 836.
	t.push('list a denied directory is still allowed (listing is not reading)', [directory('secret')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .list , path: relative_path('secret')! }, Expected{ kind: .allowed }, .protected, world)
	// Source scenario at line 846.
	t.push('stat a denied file is still allowed', [file('proj/.git/config', 'original')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .stat , path: relative_path('proj/.git/config')! }, Expected{ kind: .allowed }, .protected, world)
	// Source scenario at line 856.
	t.push('symlink a denied target is allowed (writing the link, not reading it)', [file('secret/key', 'password')!, directory('proj')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .symlink , path: relative_path('secret/key')!, other: relative_path('proj/link')! }, Expected{ kind: .allowed }, .protected, world)
	// Source scenario at line 867.
	t.push('a symlink into a grant lets a write through', [directory('outside')!, directory('proj')!, symlink('proj', 'outside/qux')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .write , path: relative_path('outside/qux/via.txt')! }, Expected{ kind: .allowed }, .protected, world)
	t.after([contents('proj/via.txt', 'content\n')!])
	// Source scenario at line 888.
	t.push('read a denied file', [file('secret/key', 'password')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .open_denied , path: relative_path('secret/key')!, open_mode: .read }, Expected{ kind: .errno, errnos: [13] }, .protected, world)
	t.reported(RequestedAccess{ permission: .read, path: 'secret/key' })
	// Source scenario at line 903.
	t.push('write a protected file', [file('proj/.git/config', 'original')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .open_denied , path: relative_path('proj/.git/config')!, open_mode: .write }, Expected{ kind: .errno, errnos: [13, 30] }, .protected, world)
	t.reported(RequestedAccess{ permission: .write, path: 'proj/.git/config' })
	t.after([contents('proj/.git/config', 'original')!])
	// Source scenario at line 922.
	t.push('delete a protected file', [file('proj/.git/config', 'original')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .delete , path: relative_path('proj/.git/config')! }, Expected{ kind: .denied }, .protected, world)
	// Source scenario at line 932.
	t.push('rename a protected directory', [directory('proj/.git')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .rename , path: relative_path('proj/.git')!, other: relative_path('proj/gitx')! }, Expected{ kind: .denied }, .protected, world)
	// Source scenario at line 943.
	t.push('read a .env file (glob-deny)', [file('proj/app.env', 'API_KEY=hunter2')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .read , path: relative_path('proj/app.env')! }, Expected{ kind: .denied }, .protected, world)
	// Source scenario at line 961.
	t.push('copy a .env file', [file('proj/app.env', 'API_KEY=hunter2')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .copy , path: relative_path('app.env')!, other: relative_path('copy.txt')! }, Expected{ kind: .denied }, .protected, world)
	// Source scenario at line 991.
	t.push('write outside the grant', [directory('outside')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .open_denied , path: relative_path('outside/new.txt')!, open_mode: .create_write }, Expected{ kind: .errno, errnos: [13, 30] }, .protected, world)
	t.reported(RequestedAccess{ permission: .write, path: 'outside/new.txt' })
	// Source scenario at line 1041.
	t.push('an asked write, answered late, still succeeds', [directory('ask')!],
		Ask{ delay_ms: 600, answer: Answer{ kind: .allow } }, Action{ kind: .write , path: relative_path('ask/slow.txt')! }, Expected{ kind: .allowed }, .ask_write, world)
	t.prompts(1)
	t.blocked_for(ask_delay_ms - timing_slack_ms)
	t.after([contents('ask/slow.txt', 'content\n')!])
	// Source scenario at line 1058.
	t.push('an asked write, answered late with a denial, fails', [directory('ask')!],
		Ask{ delay_ms: 600, answer: Answer{ kind: .deny } }, Action{ kind: .write , path: relative_path('ask/no.txt')! }, Expected{ kind: .denied }, .ask_write, world)
	t.prompts(1)
	t.blocked_for(ask_delay_ms - timing_slack_ms)
	t.reported(RequestedAccess{ permission: .write, path: 'ask/no.txt' })
	t.after([absent('ask/no.txt')!])
	// Source scenario at line 1076.
	t.push('a remembered rule covers a later write', [directory('ask')!],
		Ask{ delay_ms: 600, answer: Answer{ kind: .remember, pattern: 'remember*' } }, Action{ kind: .remembered_writes }, Expected{ kind: .allowed }, .ask_write, world)
	t.prompts(1)
	t.blocked_for(ask_delay_ms - timing_slack_ms)
	t.after([contents('ask/remember-a.txt', 'x\n')!, contents('ask/remember-b.txt', 'x\n')!])
	// Source scenario at line 1097.
	t.push('a panicking handler denies', [directory('ask')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .panic_handler } }, Action{ kind: .write , path: relative_path('ask/panic.txt')! }, Expected{ kind: .denied }, .ask_write, world)
	t.prompts(1)
	t.after([absent('ask/panic.txt')!])
	// Source scenario at line 1112.
	t.push('creating a directory beneath existing ones asks only for the new one', [directory('ask/existing')!],
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .create_directory , path: relative_path('ask/existing/new')! }, Expected{ kind: .allowed }, .ask_write, world)
	t.prompts(1)
	// Source scenario at line 1126.
	t.push('connect to an allowed unix socket', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect_unix , host: world.unix_allowed.clone() }, Expected{ kind: .allowed }, .unix, world)
	// Source scenario at line 1136.
	t.push('connect to another unix socket is refused', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect_unix , host: world.unix_denied.clone() }, Expected{ kind: .errno, errnos: [13] }, .unix, world)
	// Source scenario at line 1157.
	t.push('serve on a unix socket in TMPDIR', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .unix_server , path: relative_path('server.sock')! }, Expected{ kind: .allowed }, .unix, world)
	// Source scenario at line 1167.
	t.push('bind a unix socket in a writable directory', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .bind_unix , path: relative_path('bound.sock')! }, Expected{ kind: .allowed }, .unix, world)
	t.after([HostCheck{ kind: .socket, path: relative_path('bound.sock')! }])
	// Source scenario at line 1178.
	t.push('bind a unix socket outside the grant is refused', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .bind_unix , host: world.unix_denied_bind.clone() }, Expected{ kind: .errno, errnos: [13, 30] }, .unix, world)
	// Source scenario at line 1188.
	t.push('serve on an abstract unix socket (namespace-local)', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .abstract_unix_server , host: 'zed-sandbox-test' }, Expected{ kind: .allowed }, .unix, world)
	// Source scenario at line 1198.
	t.push('stream socketpairs work', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .socket_pair , socket_kind: 1 }, Expected{ kind: .allowed }, .unix, world)
	// Source scenario at line 1208.
	t.push('seqpacket socketpairs work', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .socket_pair , socket_kind: 5 }, Expected{ kind: .allowed }, .unix, world)
	// Source scenario at line 1218.
	t.push('datagram unix sockets fail with EPERM', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .datagram_unix }, Expected{ kind: .errno, errnos: [1] }, .unix, world)
	// Source scenario at line 1229.
	t.push('tcp to an allowed port', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect , host: '127.0.0.1', port: world.tcp_allowed }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1240.
	t.push('non-blocking tcp to an allowed port', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect_nonblocking , host: '127.0.0.1', port: world.tcp_allowed }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1251.
	t.push('blocking tcp to an allowed closed port is refused', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect , host: '127.0.0.1', port: world.tcp_closed }, Expected{ kind: .errno, errnos: [111] }, .net, world)
	// Source scenario at line 1262.
	t.push('non-blocking tcp to an allowed closed port is reset', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect_nonblocking , host: '127.0.0.1', port: world.tcp_closed }, Expected{ kind: .reset }, .net, world)
	// Source scenario at line 1273.
	t.push('tcp to an unlisted port is refused with EACCES', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect , host: '127.0.0.1', port: world.tcp_unlisted }, Expected{ kind: .errno, errnos: [13] }, .net, world)
	t.reported(RequestedAccess{ network: true, host: '127.0.0.1', port: world.tcp_unlisted, protocol: .tcp })
	// Source scenario at line 1289.
	t.push('tcp to a public address is refused with EACCES', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect , host: '1.1.1.1', port: 80 }, Expected{ kind: .errno, errnos: [13] }, .net, world)
	t.reported(RequestedAccess{ network: true, host: '1.1.1.1', port: 80, protocol: .tcp })
	// Source scenario at line 1305.
	t.push('tcp to an unknown fake address is refused', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect , host: '198.18.255.254', port: 80 }, Expected{ kind: .errno, errnos: [111] }, .net, world)
	// Source scenario at line 1316.
	t.push('tcp within the sandbox needs no rule', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .local_server }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1324.
	t.push('tcp to an allowed name', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .connect_by_name , host: 'localhost', port: world.tcp_allowed }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1377.
	t.push('an asked name, answered late, connects', []Fixture{},
		Ask{ delay_ms: 600, answer: Answer{ kind: .allow } }, Action{ kind: .connect_by_name , host: 'localhost', port: world.tcp_asked }, Expected{ kind: .allowed }, .asked_name, world)
	t.prompts(1)
	t.blocked_for(ask_delay_ms - timing_slack_ms)
	// Source scenario at line 1391.
	t.push('udp to an allowed port, connected', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .udp , host: '127.0.0.1', port: world.udp_allowed, connected: true }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1403.
	t.push('udp to an allowed port, sendto', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .udp , host: '127.0.0.1', port: world.udp_allowed, connected: false }, Expected{ kind: .allowed }, .net, world)
	// Source scenario at line 1415.
	t.push('udp to an unlisted port is blocked', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .udp , host: '127.0.0.1', port: world.udp_unlisted, connected: true }, Expected{ kind: .denied }, .net, world)
	t.reported(RequestedAccess{ network: true, host: '127.0.0.1', port: world.udp_unlisted, protocol: .udp })
	// Source scenario at line 1433.
	t.push('dns: an allowed name resolves to a fake address', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .dns , host: 'localhost' }, Expected{ kind: .fake_address }, .net, world)
	// Source scenario at line 1441.
	t.push('dns: an asked name resolves', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .dns , host: 'ask.test' }, Expected{ kind: .fake_address }, .net, world)
	// Source scenario at line 1449.
	t.push('dns: an unlisted name does not resolve', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .dns , host: 'unlisted.test' }, Expected{ kind: .nx_domain }, .net, world)
	// Source scenario at line 1459.
	t.push('dns: AAAA answers are empty', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .dns , host: 'localhost' }, Expected{ kind: .empty_record }, .net, world)
	// Source scenario at line 1467.
	t.push('getaddrinfo goes through the sandbox\'s DNS', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .resolve , host: 'ask.test' }, Expected{ kind: .fake_address }, .net, world)
	// Source scenario at line 1475.
	t.push('an address outside loopback, though nothing is allowed', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .outward_address }, Expected{ kind: .allowed }, .read_all, world)
	// Source scenario at line 1483.
	t.push('ping sockets fail', []Fixture{},
		Ask{ delay_ms: 0, answer: Answer{ kind: .allow } }, Action{ kind: .ping }, Expected{ kind: .errno, errnos: [13] }, .net, world)
	return t
}
