// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

pub interface LspAdapterDelegate {
	show_notification(message &string, mut cx App)
	http_client() Shared[HttpClient]
	background_executor() &BackgroundExecutor
	worktree_id() u64
	worktree_root_path() &string
	resolve_relative_path(path string) string
	status_source_id() u64
	update_status(language LanguageServerName, status BinaryStatus)
	registered_lsp_adapters() []SharedAdapter
	language_server_download_dir(name &LanguageServerName) Future[OptionalValue[string]]
	npm_package_installed_version(name &string) Future[OptionalValue[InstalledPackage]]
	which(command &string) Future[OptionalValue[string]]
	shell_env() Future[map[string]string]
	read_text_file(path &string) Future[string]
	try_exec(binary LanguageServerBinary) Future[Unit]
}

pub interface LspInstaller {
	check_if_user_installed(delegate &SharedDelegate, toolchain ?Toolchain, cx &AsyncApp) Future[OptionalValue[LanguageServerBinary]]
	fetch_latest_server_version(delegate &SharedDelegate, pre_release bool, mut cx AsyncApp) Future[ServerVersion]
	check_if_version_installed(version &ServerVersion, container &string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]]
	fetch_server_binary(version ServerVersion, container string, delegate &SharedDelegate) Future[LanguageServerBinary]
	cached_server_binary(container string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]]
}

pub interface LspAdapter {
	name() LanguageServerName
	process_diagnostics(mut params PublishDiagnosticsParams, server_id u64)
	retain_old_diagnostic(diagnostic &Diagnostic) bool
	underline_diagnostic(diagnostic &Diagnostic) bool
	process_completions(items &[]CompletionItem) Future[[]CompletionItem]
	diagnostic_message_to_markdown(message &string) ?string
	labels_for_completions(owner SharedAdapter, items &[]CompletionItem, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]]
	label_for_completion(item &CompletionItem, language &Shared[Language]) Future[OptionalValue[CodeLabel]]
	labels_for_symbols(owner SharedAdapter, items &[]Symbol, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]]
	label_for_symbol(item &Symbol, language &Shared[Language]) Future[OptionalValue[CodeLabel]]
	initialization_options(owner SharedAdapter, delegate &SharedDelegate, mut cx AsyncApp) Future[OptionalValue[JsonValue]]
	initialization_options_schema(owner SharedAdapter, delegate &SharedDelegate, cache CellGuard[BinaryCache], mut cx AsyncApp) Future[OptionalValue[JsonValue]]
	settings_schema(owner SharedAdapter, delegate &SharedDelegate, cache CellGuard[BinaryCache], mut cx AsyncApp) Future[OptionalValue[JsonValue]]
	workspace_configuration(owner SharedAdapter, delegate &SharedDelegate, toolchain ?Toolchain, uri ?string, mut cx AsyncApp) Future[JsonValue]
	additional_initialization_options(owner SharedAdapter, target LanguageServerName, delegate &SharedDelegate) Future[OptionalValue[JsonValue]]
	additional_workspace_configuration(owner SharedAdapter, target LanguageServerName, delegate &SharedDelegate, mut cx AsyncApp) Future[OptionalValue[JsonValue]]
	code_action_kinds() ?[]string
	disk_based_diagnostic_sources() []string
	disk_based_diagnostics_progress_token() ?string
	language_ids() map[string]string
	is_opt_in_for(language &LanguageName) bool
	prepare_initialize_params(original InitializeParams, cx &App) !InitializeParams
	client_command(name &string, arguments &[]JsonValue, path_style PathStyle) ?ClientCommand
	is_primary_zed_json_schema_adapter() bool
	is_extension() bool
	process_prompt_response(context &PromptResponseContext, mut cx AsyncApp)
	try_fetch_server_binary(owner SharedAdapter, delegate &SharedDelegate, container string, pre_release bool, mut cx AsyncApp) Future[LanguageServerBinary]
	get_language_server_command(owner SharedAdapter, delegate SharedDelegate, toolchain ?Toolchain, options LanguageServerBinaryOptions, cache CellGuard[BinaryCache], cx AsyncApp) Future[LanguageServerBinaryLocations]
	check_if_user_installed(delegate &SharedDelegate, toolchain ?Toolchain, cx &AsyncApp) Future[OptionalValue[LanguageServerBinary]]
	fetch_latest_server_version(delegate &SharedDelegate, pre_release bool, mut cx AsyncApp) Future[ServerVersion]
	check_if_version_installed(version &ServerVersion, container &string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]]
	fetch_server_binary(version ServerVersion, container string, delegate &SharedDelegate) Future[LanguageServerBinary]
	cached_server_binary(container string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]]
}

pub interface DynLspInstaller {
	try_fetch_server_binary(owner SharedAdapter, delegate &SharedDelegate, container string, pre_release bool, mut cx AsyncApp) Future[LanguageServerBinary]
	get_language_server_command(owner SharedAdapter, delegate SharedDelegate, toolchain ?Toolchain, options LanguageServerBinaryOptions, cache CellGuard[BinaryCache], cx AsyncApp) Future[LanguageServerBinaryLocations]
}

struct AdapterHolder implements Owned {
	values []LspAdapter
}

pub struct SharedAdapter implements Owned, IClone, Drop {
	owner Shared[AdapterHolder]
}

pub fn share_adapter[T](value T) SharedAdapter {
	return SharedAdapter{ owner: shared(AdapterHolder{ values: [LspAdapter(value)] }) }
}

pub fn (value &SharedAdapter) clone() SharedAdapter {
	return SharedAdapter{ owner: value.owner.clone() }
}

pub fn (value &'a SharedAdapter) get['a]() &'a LspAdapter { return &value.owner.get().values[0] }

pub fn (value &SharedAdapter) strong_count() u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut value SharedAdapter) drop() { value.owner.drop() }

struct DelegateHolder implements Owned {
	values []LspAdapterDelegate
}

pub struct SharedDelegate implements Owned, IClone, Drop {
	owner Shared[DelegateHolder]
}

pub fn share_delegate[T](value T) SharedDelegate {
	return SharedDelegate{ owner: shared(DelegateHolder{ values: [LspAdapterDelegate(value)] }) }
}

pub fn (value &SharedDelegate) clone() SharedDelegate {
	return SharedDelegate{ owner: value.owner.clone() }
}

pub fn (value &'a SharedDelegate) get['a]() &'a LspAdapterDelegate {
	return &value.owner.get().values[0]
}

pub fn (value &SharedDelegate) strong_count() u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut value SharedDelegate) drop() { value.owner.drop() }

pub fn delegate_show_notification(value &LspAdapterDelegate, message &string, mut cx App) {
	value.show_notification(message, mut cx)
}

pub fn delegate_http_client(value &LspAdapterDelegate) Shared[HttpClient] {
	return value.http_client()
}

pub fn delegate_background_executor['a](value &'a LspAdapterDelegate) &'a BackgroundExecutor {
	return value.background_executor()
}

pub fn delegate_worktree_id(value &LspAdapterDelegate) u64 { return value.worktree_id() }

pub fn delegate_worktree_root_path['a](value &'a LspAdapterDelegate) &'a string {
	return value.worktree_root_path()
}

pub fn delegate_resolve_relative_path(value &LspAdapterDelegate, path string) string {
	return value.resolve_relative_path(path)
}

pub fn delegate_status_source_id(value &LspAdapterDelegate) u64 { return value.status_source_id() }

pub fn delegate_update_status(value &LspAdapterDelegate, language LanguageServerName, status BinaryStatus) {
	value.update_status(language, status)
}

pub fn delegate_registered_lsp_adapters(value &LspAdapterDelegate) []SharedAdapter {
	return value.registered_lsp_adapters()
}

pub fn delegate_language_server_download_dir(value &LspAdapterDelegate, name &LanguageServerName) Future[OptionalValue[string]] {
	return value.language_server_download_dir(name)
}

pub fn delegate_npm_package_installed_version(value &LspAdapterDelegate, name &string) Future[OptionalValue[InstalledPackage]] {
	return value.npm_package_installed_version(name)
}

pub fn delegate_which(value &LspAdapterDelegate, command &string) Future[OptionalValue[string]] {
	return value.which(command)
}

pub fn delegate_shell_env(value &LspAdapterDelegate) Future[map[string]string] {
	return value.shell_env()
}

pub fn delegate_read_text_file(value &LspAdapterDelegate, path &string) Future[string] {
	return value.read_text_file(path)
}

pub fn delegate_try_exec(value &LspAdapterDelegate, binary LanguageServerBinary) Future[Unit] {
	return value.try_exec(binary)
}

pub fn installer_check_if_user_installed(value &LspInstaller, delegate &SharedDelegate, toolchain ?Toolchain, cx &AsyncApp) Future[OptionalValue[LanguageServerBinary]] {
	return value.check_if_user_installed(delegate, toolchain, cx)
}

pub fn installer_fetch_latest_server_version(value &LspInstaller, delegate &SharedDelegate, pre_release bool, mut cx AsyncApp) Future[ServerVersion] {
	return value.fetch_latest_server_version(delegate, pre_release, mut cx)
}

pub fn installer_check_if_version_installed(value &LspInstaller, version &ServerVersion, container &string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	return value.check_if_version_installed(version, container, delegate)
}

pub fn installer_fetch_server_binary(value &LspInstaller, version ServerVersion, container string, delegate &SharedDelegate) Future[LanguageServerBinary] {
	return value.fetch_server_binary(version, container, delegate)
}

pub fn installer_cached_server_binary(value &LspInstaller, container string, delegate &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	return value.cached_server_binary(container, delegate)
}

pub fn dynamic_installer_try_fetch_server_binary(value &DynLspInstaller, owner SharedAdapter, delegate &SharedDelegate, container string, pre_release bool, mut cx AsyncApp) Future[LanguageServerBinary] {
	return value.try_fetch_server_binary(owner, delegate, container, pre_release, mut cx)
}

pub fn dynamic_installer_get_language_server_command(value &DynLspInstaller, owner SharedAdapter, delegate SharedDelegate, toolchain ?Toolchain, options LanguageServerBinaryOptions, cache CellGuard[BinaryCache], cx AsyncApp) Future[LanguageServerBinaryLocations] {
	return value.get_language_server_command(owner, delegate, toolchain, options, cache, cx)
}

pub fn adapter_name(value &LspAdapter) LanguageServerName { return value.name() }
