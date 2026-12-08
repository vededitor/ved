module agentregistrystore

// Concrete applications implement Host using their Fs, HTTP client, executor,
// paths and libc-probe modules. Unattached operations fail explicitly.
pub struct MissingHost {}

pub fn (mut _ MissingHost) now_ms() i64 { panic('missing agentregistrystore dependency: monotonic clock') }
pub fn (mut _ MissingHost) external_agents_dir() !string { return error('missing agentregistrystore dependency: paths::external_agents_dir') }
pub fn (mut _ MissingHost) platform() !Platform { return error('missing agentregistrystore dependency: host OS and architecture') }
pub fn (mut _ MissingHost) is_musl() !bool { return error('missing agentregistrystore dependency: util::libc_type::host_libc_type') }
pub fn (mut _ MissingHost) is_file(_ &Fs, _ &string) !bool { return error('missing agentregistrystore dependency: Fs::is_file') }
pub fn (mut _ MissingHost) load_bytes(_ &Fs, _ &string) ![]u8 { return error('missing agentregistrystore dependency: Fs::load_bytes') }
pub fn (mut _ MissingHost) create_dir(_ &Fs, _ &string) ! { return error('missing agentregistrystore dependency: Fs::create_dir') }
pub fn (mut _ MissingHost) write(_ &Fs, _ &string, _ &[]u8) ! { return error('missing agentregistrystore dependency: Fs::write') }
pub fn (mut _ MissingHost) get(_ &HttpClient, _ &string, _ bool, _ i64) !ResponseHead { return error('missing agentregistrystore dependency: deadline-aware HttpClient::get') }
pub fn (mut _ MissingHost) read_body(_ ResponseHead, _ i64) ![]u8 { return error('missing agentregistrystore dependency: deadline-aware AsyncReadExt::read_to_end') }
pub fn (mut _ MissingHost) join_icon_jobs(_ []IconJob) ![]IconResult { return error('missing agentregistrystore dependency: executor join_all for registry icons') }
pub fn (mut _ MissingHost) log(level LogLevel, message string) { eprintln('[agentregistrystore ${level}] ${message}') }
