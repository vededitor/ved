// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

// Embed this implementation for the Rust trait defaults; the required name
// and installer methods remain explicit unbound contracts until overridden.
pub struct AdapterDefaults {}

pub fn (_ &AdapterDefaults) name() LanguageServerName { panic('LspAdapter.name is unbound') }

pub fn (_ &AdapterDefaults) process_diagnostics(mut _ PublishDiagnosticsParams, _ u64) {}

pub fn (_ &AdapterDefaults) retain_old_diagnostic(_ &Diagnostic) bool { return false }

pub fn (_ &AdapterDefaults) underline_diagnostic(_ &Diagnostic) bool { return true }

pub fn (_ &AdapterDefaults) process_completions(items &[]CompletionItem) Future[[]CompletionItem] {
	return ready_future(items.clone())
}

pub fn (_ &AdapterDefaults) diagnostic_message_to_markdown(_ &string) ?string { return none }

pub fn (_ &AdapterDefaults) label_for_completion(_ &CompletionItem, _ &Shared[Language]) Future[OptionalValue[CodeLabel]] {
	return ready_future(OptionalValue[CodeLabel]{})
}

pub fn (_ &AdapterDefaults) label_for_symbol(_ &Symbol, _ &Shared[Language]) Future[OptionalValue[CodeLabel]] {
	return ready_future(OptionalValue[CodeLabel]{})
}

pub fn (_ &AdapterDefaults) labels_for_completions(owner SharedAdapter, items &[]CompletionItem, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]] {
	return future[CompletionLabelsTask, []OptionalValue[CodeLabel]](CompletionLabelsTask{ owner: owner, items: items.clone(), language: language.clone() })
}

pub fn (_ &AdapterDefaults) labels_for_symbols(owner SharedAdapter, items &[]Symbol, language &Shared[Language]) Future[[]OptionalValue[CodeLabel]] {
	return future[SymbolLabelsTask, []OptionalValue[CodeLabel]](SymbolLabelsTask{ owner: owner, items: items.clone(), language: language.clone() })
}

struct CompletionLabelsTask implements Owned {
	owner    SharedAdapter
	items    []CompletionItem
	language Shared[Language]
}

fn (mut task CompletionLabelsTask) run(mut cx AsyncApp) ![]OptionalValue[CodeLabel] {
	mut labels := []OptionalValue[CodeLabel]{}
	for index in 0 .. task.items.len {
		label := task.owner.get().label_for_completion(&task.items[index], &task.language).wait(mut cx) or {
			release_owned(labels)
			return err
		}
		if label.present() {
			for labels.len <= index { labels << OptionalValue[CodeLabel]{} }
			labels[index] = label
		} else {
			release_owned(label)
		}
	}
	return labels
}

struct SymbolLabelsTask implements Owned {
	owner    SharedAdapter
	items    []Symbol
	language Shared[Language]
}

fn (mut task SymbolLabelsTask) run(mut cx AsyncApp) ![]OptionalValue[CodeLabel] {
	mut labels := []OptionalValue[CodeLabel]{}
	for index in 0 .. task.items.len {
		label := task.owner.get().label_for_symbol(&task.items[index], &task.language).wait(mut cx) or {
			release_owned(labels)
			return err
		}
		if label.present() {
			for labels.len <= index { labels << OptionalValue[CodeLabel]{} }
			labels[index] = label
		} else {
			release_owned(label)
		}
	}
	return labels
}

struct AdapterValueTask[T] implements Owned {
	owner     SharedAdapter
	toolchain ?Toolchain
	uri       ?string
	targets   []LanguageServerName
mut:
	values []T
}

fn (mut task AdapterValueTask[T]) run(mut _ AsyncApp) !T { return task.values.pop() }

fn adapter_value[T](owner SharedAdapter, value T) Future[T] {
	return future[AdapterValueTask[T], T](AdapterValueTask[T]{ owner: owner, values: [value] })
}

pub fn (_ &AdapterDefaults) initialization_options(owner SharedAdapter, _ &SharedDelegate, mut _ AsyncApp) Future[OptionalValue[JsonValue]] {
	return adapter_value(owner, OptionalValue[JsonValue]{})
}

struct DefaultSchemaTask implements Owned, Drop {
mut:
	owner SharedAdapter
	guard CellGuard[BinaryCache]
}

fn (mut task DefaultSchemaTask) run(mut _ AsyncApp) !OptionalValue[JsonValue] {
	return OptionalValue[JsonValue]{}
}

@[markused]
fn (mut task DefaultSchemaTask) drop() {
	task.guard.drop()
	task.owner.drop()
}

pub fn (_ &AdapterDefaults) initialization_options_schema(owner SharedAdapter, _ &SharedDelegate, cache CellGuard[BinaryCache], mut _ AsyncApp) Future[OptionalValue[JsonValue]] {
	return future[DefaultSchemaTask, OptionalValue[JsonValue]](DefaultSchemaTask{ owner: owner, guard: cache })
}

pub fn (_ &AdapterDefaults) settings_schema(owner SharedAdapter, _ &SharedDelegate, cache CellGuard[BinaryCache], mut _ AsyncApp) Future[OptionalValue[JsonValue]] {
	return future[DefaultSchemaTask, OptionalValue[JsonValue]](DefaultSchemaTask{ owner: owner, guard: cache })
}

pub fn (_ &AdapterDefaults) workspace_configuration(owner SharedAdapter, _ &SharedDelegate, toolchain ?Toolchain, uri ?string, mut _ AsyncApp) Future[JsonValue] {
	return future[AdapterValueTask[JsonValue], JsonValue](AdapterValueTask[JsonValue]{ owner: owner, toolchain: toolchain, uri: uri, values: [JsonValue{ json: '{}' }] })
}

pub fn (_ &AdapterDefaults) additional_initialization_options(owner SharedAdapter, target LanguageServerName, _ &SharedDelegate) Future[OptionalValue[JsonValue]] {
	return future[AdapterValueTask[OptionalValue[JsonValue]], OptionalValue[JsonValue]](AdapterValueTask[OptionalValue[JsonValue]]{ owner: owner, targets: [target], values: [OptionalValue[JsonValue]{}] })
}

pub fn (_ &AdapterDefaults) additional_workspace_configuration(owner SharedAdapter, target LanguageServerName, _ &SharedDelegate, mut _ AsyncApp) Future[OptionalValue[JsonValue]] {
	return future[AdapterValueTask[OptionalValue[JsonValue]], OptionalValue[JsonValue]](AdapterValueTask[OptionalValue[JsonValue]]{ owner: owner, targets: [target], values: [OptionalValue[JsonValue]{}] })
}

pub fn (_ &AdapterDefaults) code_action_kinds() ?[]string { return none }

pub fn (_ &AdapterDefaults) disk_based_diagnostic_sources() []string { return []string{} }

pub fn (_ &AdapterDefaults) disk_based_diagnostics_progress_token() ?string { return none }

pub fn (_ &AdapterDefaults) language_ids() map[string]string { return map[string]string{} }

pub fn (_ &AdapterDefaults) is_opt_in_for(_ &LanguageName) bool { return false }

pub fn (_ &AdapterDefaults) prepare_initialize_params(original InitializeParams, _ &App) !InitializeParams {
	return original
}

pub fn (_ &AdapterDefaults) client_command(_ &string, _ &[]JsonValue, _ PathStyle) ?ClientCommand {
	return none
}

pub fn (_ &AdapterDefaults) is_primary_zed_json_schema_adapter() bool { return false }

pub fn (_ &AdapterDefaults) is_extension() bool { return false }

pub fn (_ &AdapterDefaults) process_prompt_response(_ &PromptResponseContext, mut _ AsyncApp) {}

pub fn (_ &AdapterDefaults) check_if_user_installed(_ &SharedDelegate, toolchain ?Toolchain, _ &AsyncApp) Future[OptionalValue[LanguageServerBinary]] {
	release_owned(toolchain)
	return ready_future(OptionalValue[LanguageServerBinary]{})
}

pub fn (_ &AdapterDefaults) check_if_version_installed(_ &ServerVersion, _ &string, _ &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	return ready_future(OptionalValue[LanguageServerBinary]{})
}

pub fn (_ &AdapterDefaults) fetch_latest_server_version(_ &SharedDelegate, _ bool, mut _ AsyncApp) Future[ServerVersion] {
	return failed_future[ServerVersion](error('LspInstaller.fetch_latest_server_version is unbound'))
}

pub fn (_ &AdapterDefaults) fetch_server_binary(version ServerVersion, container string, _ &SharedDelegate) Future[LanguageServerBinary] {
	release_owned(version)
	release_owned(container)
	return failed_future[LanguageServerBinary](error('LspInstaller.fetch_server_binary is unbound'))
}

pub fn (_ &AdapterDefaults) cached_server_binary(container string, _ &SharedDelegate) Future[OptionalValue[LanguageServerBinary]] {
	release_owned(container)
	return failed_future[OptionalValue[LanguageServerBinary]](error('LspInstaller.cached_server_binary is unbound'))
}

pub fn (_ &AdapterDefaults) try_fetch_server_binary(owner SharedAdapter, delegate &SharedDelegate, container string, pre_release bool, mut _ AsyncApp) Future[LanguageServerBinary] {
	return try_fetch_server_binary(owner, delegate.clone(), container, pre_release)
}

pub fn (_ &AdapterDefaults) get_language_server_command(owner SharedAdapter, delegate SharedDelegate, toolchain ?Toolchain, options LanguageServerBinaryOptions, cache CellGuard[BinaryCache], cx AsyncApp) Future[LanguageServerBinaryLocations] {
	return get_language_server_command(owner, delegate, toolchain, options, cache, cx)
}
