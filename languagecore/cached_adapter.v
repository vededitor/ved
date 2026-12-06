// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

pub struct CachedLspAdapter implements Owned, Drop {
pub mut:
	cached_name                           LanguageServerName
	disk_based_diagnostic_sources         []string
	disk_based_diagnostics_progress_token ?string
	language_ids                          map[string]string
	adapter                               SharedAdapter
	cached_binary                         SharedCell[BinaryCache]
}

pub fn cached_lsp_adapter(adapter SharedAdapter) Shared[CachedLspAdapter] {
	name := adapter.get().name()
	sources := adapter.get().disk_based_diagnostic_sources()
	progress := adapter.get().disk_based_diagnostics_progress_token()
	ids := adapter.get().language_ids()
	return shared(CachedLspAdapter{ cached_name: name, disk_based_diagnostic_sources: sources, disk_based_diagnostics_progress_token: progress, language_ids: ids, adapter: adapter, cached_binary: shared_cell(BinaryCache{}) })
}

@[markused]
pub fn (mut cached CachedLspAdapter) drop() {
	cached.adapter.drop()
	cached.cached_binary.drop()
	cached.cached_name = LanguageServerName{}
	cached.disk_based_diagnostic_sources = []string{}
	cached.disk_based_diagnostics_progress_token = none
	cached.language_ids = map[string]string{}
}

pub fn (cached &CachedLspAdapter) str() string {
	return 'CachedLspAdapter { name: ${cached.cached_name.text}, disk_based_diagnostic_sources: ${cached.disk_based_diagnostic_sources}, disk_based_diagnostics_progress_token: ${cached.disk_based_diagnostics_progress_token}, language_ids: ${cached.language_ids}, .. }'
}

pub fn (cached &CachedLspAdapter) name() LanguageServerName { return cached.adapter.get().name() }

pub fn (cached &CachedLspAdapter) is_opt_in_for(language &LanguageName) bool {
	return cached.adapter.get().is_opt_in_for(language)
}

pub fn (cached &CachedLspAdapter) code_action_kinds() ?[]string {
	return cached.adapter.get().code_action_kinds()
}

pub fn (cached &CachedLspAdapter) process_diagnostics(mut params PublishDiagnosticsParams, server_id u64) {
	cached.adapter.get().process_diagnostics(mut params, server_id)
}

pub fn (cached &CachedLspAdapter) retain_old_diagnostic(diagnostic &Diagnostic) bool {
	return cached.adapter.get().retain_old_diagnostic(diagnostic)
}

pub fn (cached &CachedLspAdapter) underline_diagnostic(diagnostic &Diagnostic) bool {
	return cached.adapter.get().underline_diagnostic(diagnostic)
}

pub fn (cached &CachedLspAdapter) diagnostic_message_to_markdown(message &string) ?string {
	return cached.adapter.get().diagnostic_message_to_markdown(message)
}

pub fn (cached &CachedLspAdapter) process_completions(items &[]CompletionItem) Future[[]CompletionItem] {
	return cached.adapter.get().process_completions(items)
}

pub fn (cached &CachedLspAdapter) labels_for_completions(items &[]CompletionItem, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]] {
	return cached.adapter.get().labels_for_completions(cached.adapter.clone(), items, language)
}

pub fn (cached &CachedLspAdapter) labels_for_symbols(items &[]Symbol, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]] {
	return cached.adapter.get().labels_for_symbols(cached.adapter.clone(), items, language)
}

pub fn (cached &CachedLspAdapter) language_id(language &LanguageName) string {
	if language.text in cached.language_ids { return cached.language_ids[language.text].clone() }
	return language.lsp_id()
}

pub fn (cached &CachedLspAdapter) process_prompt_response(context &PromptResponseContext, mut cx AsyncApp) {
	cached.adapter.get().process_prompt_response(context, mut cx)
}

pub fn cached_get_language_server_command(owner Shared[CachedLspAdapter], delegate SharedDelegate, toolchains ?Toolchain, options LanguageServerBinaryOptions, cx &AsyncApp) Future[Future[LanguageServerBinaryLocations]] {
	return future[CachedCommandTask, Future[LanguageServerBinaryLocations]](CachedCommandTask{ owner: owner, delegate: delegate, toolchain: into_optional(toolchains), options: options, context: cx.clone() })
}

struct CachedCommandTask implements Owned, Drop {
mut:
	owner     Shared[CachedLspAdapter]
	delegate  SharedDelegate
	toolchain OptionalValue[Toolchain]
	options   LanguageServerBinaryOptions
	context   AsyncApp
}

fn (mut task CachedCommandTask) run(mut _ AsyncApp) !Future[LanguageServerBinaryLocations] {
	guard := task.owner.get().cached_binary.lock()
	mut toolchain := ?Toolchain(none)
	if task.toolchain.present() { toolchain = task.toolchain.values.pop() }
	return task.owner.get().adapter.get().get_language_server_command(task.owner.get().adapter.clone(), task.delegate.clone(), toolchain, task.options, guard, task.context.clone())
}

@[markused]
fn (mut task CachedCommandTask) drop() {
	task.owner.drop()
	task.delegate.drop()
	task.toolchain.drop()
	task.context.drop()
}

enum SchemaKind {
	initialization
	settings
}

struct CachedSchemaTask implements Owned, Drop {
mut:
	adapter  SharedAdapter
	delegate SharedDelegate
	cache    SharedCell[BinaryCache]
	context  AsyncApp
	kind     SchemaKind
}

fn (mut task CachedSchemaTask) run(mut _ AsyncApp) !OptionalValue[JsonValue] {
	guard := task.cache.lock()
	request := match task.kind {
		.initialization {
			task.adapter.get().initialization_options_schema(task.adapter.clone(), &task.delegate, guard, mut task.context)
		}
		.settings {
			task.adapter.get().settings_schema(task.adapter.clone(), &task.delegate, guard, mut task.context)
		}
	}
	return request.wait(mut task.context)
}

@[markused]
fn (mut task CachedSchemaTask) drop() {
	task.adapter.drop()
	task.delegate.drop()
	task.cache.drop()
	task.context.drop()
}

pub fn (cached &CachedLspAdapter) initialization_options_schema(delegate &SharedDelegate, cx &AsyncApp) Future[OptionalValue[JsonValue]] {
	return future[CachedSchemaTask, OptionalValue[JsonValue]](CachedSchemaTask{ adapter: cached.adapter.clone(), delegate: delegate.clone(), cache: cached.cached_binary.clone(), context: cx.clone(), kind: .initialization })
}

pub fn (cached &CachedLspAdapter) settings_schema(delegate &SharedDelegate, cx &AsyncApp) Future[OptionalValue[JsonValue]] {
	return future[CachedSchemaTask, OptionalValue[JsonValue]](CachedSchemaTask{ adapter: cached.adapter.clone(), delegate: delegate.clone(), cache: cached.cached_binary.clone(), context: cx.clone(), kind: .settings })
}
