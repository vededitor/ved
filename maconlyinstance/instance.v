// Zed crates/zed/src/zed/mac_only_instance.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module maconlyinstance

pub const localhost = '127.0.0.1'
pub const connect_timeout_ms = 10
pub const receive_timeout_ms = 35
pub const send_timeout_ms = 20
pub const user_block = u16(100)

pub enum ReleaseChannel { dev preview stable nightly }
pub enum IsOnlyInstance { yes no }

pub fn address(channel ReleaseChannel, uid u32) string {
	// These port numbers are offset by the user ID to avoid conflicts between
	// different users on the same machine. In addition to that the ports for each
	// release channel are spaced out by 100 to avoid conflicts between different
	// users running different release channels on the same machine. This ends up
	// interleaving the ports between different users and different release channels.
	//
	// On macOS user IDs start at 501 and on Linux they start at 1000. The first user
	// on a Mac with ID 501 running a dev channel build will use port 44238, and the
	// second user with ID 502 will use port 44239, and so on. User 501 will use ports
	// 44338, 44438, and 44538 for the preview, stable, and nightly channels,
	// respectively. User 502 will use ports 44339, 44439, and 44539 for the preview,
	// stable, and nightly channels, respectively.
	port := u32(43737) + u32(channel) * u32(user_block)
	// Ensure that the user ID is not too large to avoid overflow when
	// calculating the port number. This seems unlikely but it doesn't
	// hurt to be safe.
	max_uid := u32(65535) - port
	user_port := port + uid % max_uid
	return '${localhost}:${user_port}'
}
pub fn instance_handshake(channel ReleaseChannel) string {
	return match channel {
		.dev { 'Zed Editor Dev Instance Running' }
		.nightly { 'Zed Editor Nightly Instance Running' }
		.preview { 'Zed Editor Preview Instance Running' }
		.stable { 'Zed Editor Stable Instance Running' }
	}
}
// Missing native socket/thread adapter; handles are owned by the caller
// until transferred to the listener worker or explicitly closed.
pub interface InstanceHost {
mut:
	connect(address &string, timeout_ms int) !u64
	bind(address &string) !u64
	read_exact(stream u64, size int, timeout_ms int) ![]u8
	accept(listener u64) !u64
	set_nodelay(stream u64) !
	set_read_timeout(stream u64, timeout_ms int) !
	write_all(stream u64, bytes &[]u8) !
	close_stream(stream u64)
	close_listener(listener u64)
	start_listener_worker(listener u64, channel ReleaseChannel, name string) !
	warn(message &string)
	info(message &string)
}
pub fn check_got_handshake(channel ReleaseChannel, uid u32, mut host InstanceHost) bool {
	addr := address(channel, uid)
	stream := host.connect(&addr, connect_timeout_ms) or { return false }
	defer { host.close_stream(stream) }
	expected := instance_handshake(channel).bytes()
	actual := host.read_exact(stream, expected.len, receive_timeout_ms) or {
		message := 'Connected to single instance port but failed to read: ${err.msg()}'
		host.warn(&message)
		return false
	}
	if actual == expected {
		message := 'Got instance handshake'
		host.info(&message)
		return true
	}
	message := 'Got wrong instance handshake value'
	host.warn(&message)
	return false
}
pub fn serve_listener(listener u64, channel ReleaseChannel, mut host InstanceHost) {
	defer { host.close_listener(listener) }
	bytes := instance_handshake(channel).bytes()
	for {
		stream := host.accept(listener) or { return }
		host.set_nodelay(stream) or {}
		host.set_read_timeout(stream, send_timeout_ms) or {}
		host.write_all(stream, &bytes) or {}
		host.close_stream(stream)
	}
}
pub fn ensure_only_instance(channel ReleaseChannel, uid u32, mut host InstanceHost) IsOnlyInstance {
	if check_got_handshake(channel, uid, mut host) { return .no }
	addr := address(channel, uid)
	listener := host.bind(&addr) or {
		message := 'Error binding to single instance port: ${err.msg()}'
		host.warn(&message)
		if check_got_handshake(channel, uid, mut host) { return .no }
		// Avoid failing to start when some other application by chance already has
		// a claim on the port. This is sub-par as any other instance that gets launched
		// will be unable to communicate with this instance and will duplicate
		fallback := 'Backup handshake request failed, continuing without handshake'
		host.warn(&fallback)
		return .yes
	}
	host.start_listener_worker(listener, channel, 'EnsureSingleton') or {
		host.close_listener(listener)
		panic(err.msg())
	}
	return .yes
}
