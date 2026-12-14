// SPDX-License-Identifier: GPL-3.0-or-later
module wasmhostv080

pub struct Header implements IClone {
pub:
	name  string
	value string
}

pub enum RedirectKind {
	no_follow
	follow_limit
	follow_all
}

pub struct RedirectPolicy implements Copy {
pub:
	kind  RedirectKind
	limit u32
}

pub struct HttpRequest implements IClone {
pub:
	method          HttpMethod
	url             string
	headers         []Header
	body            ?[]u8
	redirect_policy RedirectPolicy
}

pub struct NativeHttpRequest {
pub:
	method          string
	url             string
	headers         []Header
	body            []u8
	redirect_policy RedirectPolicy
}

pub struct HttpResponse {
pub:
	body    []u8
	headers []Header
}

pub struct ResponseHeader {
pub:
	name       string
	utf8_value ?string
}

pub struct HttpStatus implements IClone {
pub:
	code    u16
	display string
}

pub struct ChunkRead {
pub:
	bytes_read int
pub mut:
	buffer []u8
}

pub struct OptionalBytes {
pub:
	values [][]u8
}

pub struct OptionalText {
pub:
	values []string
}

pub struct OptionalVersion {
pub:
	values []VersionText
}

pub struct VersionText {
pub:
	text string
}

pub struct GithubReleaseOptions implements Copy {
pub:
	require_assets bool
	pre_release    bool
}

pub enum PlatformOs {
	mac
	linux
	windows
}

pub enum Architecture {
	aarch64
	x8664
}

pub struct Platform implements Copy {
pub:
	os           PlatformOs
	architecture Architecture
}

pub enum DownloadedFileType {
	uncompressed
	gzip
	gzip_tar
	zip
	bzip2
	bzip2_tar
}

pub enum InstallationKind {
	checking_for_update
	downloading
	none
	failed
}

pub struct LanguageServerInstallationStatus {
pub:
	kind  InstallationKind
	error string
}

pub struct BinaryStatus {
pub:
	kind  InstallationKind
	error string
}

pub struct SettingsLocation implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct LanguageSettings implements Copy {
pub:
	tab_size              u32
	hard_tabs             bool
	preferred_line_length u32
}

pub struct SettingsCommand implements IClone {
pub:
	path      ?string
	arguments ?[]string
	env       ?map[string]string
}

pub struct LspSettings implements IClone {
pub:
	binary                 ?SettingsCommand
	settings               ?JsonValue
	initialization_options ?JsonValue
}

pub struct ContextSettings {
pub:
	command  ?SettingsCommand
	settings ?JsonValue
}

pub enum ContextServerKind {
	stdio
	extension
	http
}

pub struct NativeContextSettings implements IClone {
pub:
	kind      ContextServerKind
	path_utf8 ?string
	arguments []string
	env       ?map[string]string
	settings  JsonValue
}

pub type SettingsPayload = ContextSettings | LanguageSettings | LspSettings

// Required imported primitives. Source-local control flow stays in this module.
pub interface Host {
mut:
	resource(state &Handle, resource Resource, kind NativeKind) !Handle
	push_stream(state &Handle, stream Handle) !Resource
	project_worktree_ids(project &Handle) []u64
	worktree_id(worktree &Handle) u64
	worktree_root_path(worktree &Handle) string
	relative_unix_path(path string) !string
	begin_insert(store Handle, key string, value string) Job[Unit]
	begin_read_text(worktree Handle, path string) Job[string]
	begin_shell_env(worktree Handle) Job[map[string]string]
	begin_which(worktree Handle, binary_name string) Job[OptionalText]
	build_http_request(request NativeHttpRequest) !Handle
	begin_send_http(state &Handle, request Handle) Job[Handle]
	response_status(response &Handle) HttpStatus
	response_headers(response &Handle) []ResponseHeader
	begin_read_response(response Handle) Job[[]u8]
	response_stream(response Handle) Handle
	begin_lock_stream(stream Handle) Job[Handle]
	begin_read_chunk(guard Handle, buffer []u8) Job[ChunkRead]
	begin_node_binary(state &Handle) Job[NativePath]
	begin_npm_latest(state &Handle, package string) Job[VersionText]
	work_dir(state &Handle) NativePath
	begin_npm_installed(state &Handle, directory NativePath, package string) Job[OptionalVersion]
	grant_npm_install(state &Handle, package &string) !
	begin_npm_install(state &Handle, directory NativePath, packages []EnvVar) Job[Unit]
	begin_latest_release(state &Handle, repo string, require_assets bool, pre_release bool) Job[NativeGithubRelease]
	begin_release_by_tag(state &Handle, repo string, tag string) Job[NativeGithubRelease]
	os_name() string
	architecture_name() string
	grant_exec(state &Handle, command &string, args &[]string) !
	begin_command(state &Handle, command Command) Job[NativeProcessOutput]
	begin_resolve_tcp(template NativeTcpArgumentsTemplate) Job[NativeTcpArguments]
	begin_main_thread(state &Handle) Job[Handle]
	language_settings(permit &Handle, location &[]SettingsLocation, language &[]string) LanguageSettings
	lsp_settings(permit &Handle, location &[]SettingsLocation, key &string) ?LspSettings
	context_settings(permit &Handle, location &[]SettingsLocation, key &string) ?NativeContextSettings
	default_context_settings() NativeContextSettings
	serialize_settings(payload &SettingsPayload) !string
	update_language_server_status(state &Handle, name string, status BinaryStatus)
	parse_url(url string) !Handle
	grant_download(state &Handle, parsed_url &Handle) !
	begin_create_dir(state &Handle, directory NativePath) Job[Unit]
	begin_writeable_path(state &Handle, path NativePath) Job[NativePath]
	begin_get(state &Handle, url string, headers []Header, follow_redirects bool) Job[Handle]
	buffered_response_body(response Handle) Handle
	buffered_bytes(bytes []u8) Handle
	gzip_decoder(reader Handle) Handle
	bzip2_decoder(reader Handle) Handle
	archive(reader Handle) Handle
	begin_create_file(state &Handle, destination NativePath, reader Handle) Job[Unit]
	begin_read_all(reader Handle) Job[[]u8]
	begin_extract_tar(state &Handle, destination NativePath, archive Handle) Job[Unit]
	begin_extract_zip(destination NativePath, reader Handle) Job[Unit]
	begin_make_executable(path NativePath) Job[Unit]
	path_debug(path &NativePath) string
	with_error_context(error Failure, context string) Failure
}
