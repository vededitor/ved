module noderuntime

fn (mut _ MissingHost) log_event(level LogLevel, message string) { eprintln('[${level}] ${message}') }

// Missing dependencies fail explicitly.
pub fn (mut _ MissingHost) platform() !Platform { return error('missing noderuntime dependency: Host.platform') }
pub fn (mut _ MissingHost) data_directory() !string { return error('missing noderuntime dependency: Host.data_directory') }
pub fn (mut _ MissingHost) environment(name &string) !OptionalString { return error('missing noderuntime dependency: Host.environment') }
pub fn (mut _ MissingHost) options_current(receiver &OptionsReceiver) !OptionsValue { return error('missing noderuntime dependency: Host.options_current') }
pub fn (mut _ MissingHost) options_changed(receiver &OptionsReceiver) ! { return error('missing noderuntime dependency: Host.options_changed') }
pub fn (mut _ MissingHost) wait_shell_environment(signal &ShellEnvSignal) ! { return error('missing noderuntime dependency: Host.wait_shell_environment') }
pub fn (mut _ MissingHost) which_in(path &string, search_path ?&string, directory &string) !string { return error('missing noderuntime dependency: Host.which_in') }
pub fn (mut _ MissingHost) which(path &string) !string { return error('missing noderuntime dependency: Host.which') }
pub fn (mut _ MissingHost) absolute(path &string) !string { return error('missing noderuntime dependency: Host.absolute') }
pub fn (mut _ MissingHost) metadata(path &string) ! { return error('missing noderuntime dependency: Host.metadata') }
pub fn (mut _ MissingHost) create_directory(path &string, recursive bool) ! { return error('missing noderuntime dependency: Host.create_directory') }
pub fn (mut _ MissingHost) remove_directory_all(path &string) ! { return error('missing noderuntime dependency: Host.remove_directory_all') }
pub fn (mut _ MissingHost) write_file(path &string, contents []u8) ! { return error('missing noderuntime dependency: Host.write_file') }
pub fn (mut _ MissingHost) read_file(path &string) !string { return error('missing noderuntime dependency: Host.read_file') }
pub fn (mut _ MissingHost) execute(command NpmCommand) !CommandOutput { return error('missing noderuntime dependency: Host.execute') }
pub fn (mut _ MissingHost) proxy(client &HttpClient) !OptionalProxy { return error('missing noderuntime dependency: Host.proxy') }
pub fn (mut _ MissingHost) proxy_with_ipv4(proxy &ProxyUrl, address &string) !string { return error('missing noderuntime dependency: Host.proxy_with_ipv4') }
pub fn (mut _ MissingHost) get_download(client &HttpClient, url &string, follow_redirects bool) !Download { return error('missing noderuntime dependency: Host.get_download') }
pub fn (mut _ MissingHost) unpack_archive(download Download, archive ArchiveType, destination &string) ! { return error('missing noderuntime dependency: Host.unpack_archive') }
pub fn (mut _ MissingHost) parse_rfc3339(text &string) !Timestamp { return error('missing noderuntime dependency: Host.parse_rfc3339') }
