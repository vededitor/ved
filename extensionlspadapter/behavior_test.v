// vtest vflags: -ownership
module extensionlspadapter
import sync.arc

struct TestApi { options string schema string }
fn (api &TestApi) language_server_command(server &string, language &string, delegate &WorktreeDelegateAdapter, source ?u64) !Command { return Command{ command: '/C:/bin/server.exe', args: ['/D:/data', '--stdio'], env: { 'K': 'V' } } }
fn (api &TestApi) initialization_options(server &string, language &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return OptionalString{ value: api.options.clone() } }
fn (api &TestApi) workspace_configuration(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return OptionalString{} }
fn (api &TestApi) initialization_options_schema(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return OptionalString{ value: api.schema.clone() } }
fn (api &TestApi) workspace_configuration_schema(server &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return error('unsupported') }
fn (api &TestApi) additional_initialization_options(server &string, target &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return OptionalString{} }
fn (api &TestApi) additional_workspace_configuration(server &string, target &string, delegate &WorktreeDelegateAdapter, source ?u64) !OptionalString { return OptionalString{ value: 'null' } }
fn (api &TestApi) labels_for_completions(server &string, values []Completion) ![]OptionalLabel { return []OptionalLabel{} }
fn (api &TestApi) labels_for_symbols(server &string, values []Symbol) ![]OptionalLabel { return []OptionalLabel{} }
struct TestDelegate {}
fn (delegate &TestDelegate) worktree_id() u64 { return 7 }
fn (delegate &TestDelegate) worktree_root_path() string { return '/project' }
fn (delegate &TestDelegate) read_text_file(path &string) !string { return '${*path}:contents' }
fn (delegate &TestDelegate) which(binary_name &string) ?string { return '/bin/${*binary_name}' }
fn (delegate &TestDelegate) shell_env() map[string]string { return { 'HOME': '/project' } }
fn (delegate &TestDelegate) status_source_id() ?u64 { return 9 }
fn test_worktree_and_installer_contracts() {
	delegate := new_worktree_delegate(TestDelegate{})
	assert delegate.id() == 7 && delegate.root_path() == '/project'
	path := 'file'
	assert delegate.read_text_file(&path)! == 'file:contents' && delegate.which('v')? == '/bin/v'
	assert delegate.shell_env()[0].name == 'HOME'
	adapter := new_adapter(arc.new(ExtensionState{ api: TestApi{ options: '{"setting":true}', schema: '{}' }, root: '/extension', manifest: Manifest{ language_servers: { 'server': LanguageServerConfig{ language_ids: {'V': 'v'}, opt_in_languages: ['V'] } } } }), 'server', 'V')
	binary := adapter.get_language_server_command(&delegate, true)!
	assert binary.path == 'C:/bin/server.exe' && binary.arguments[0] == 'D:/data' && binary.env?['K'] == 'V'
	assert adapter.name() == 'server' && adapter.is_extension()
	assert adapter.code_action_kinds() == ['', 'quickfix', 'refactor', 'refactor.extract', 'source']
	language := 'V'
	assert adapter.is_opt_in_for(&language) && adapter.language_ids()['V'] == 'v'
	assert adapter.initialization_options(&delegate)!.value?.raw == '{"setting":true}'
	assert adapter.workspace_configuration(&delegate)!.raw == '{}'
	assert adapter.initialization_options_schema(&delegate)?.raw == '{}'
	assert adapter.settings_schema(&delegate) == none
	assert adapter.additional_initialization_options('other', &delegate)!.value == none
	assert adapter.additional_workspace_configuration('other', &delegate)!.value == none
	if _ := adapter.try_fetch_server_binary() { assert false }
}
fn test_options_validation_and_windows_path_boundaries() {
	if _ := decode_options('invalid', 'initialization_options') { assert false }
	assert decode_options('null', 'initialization_options')!.value == none
	assert decode_schema('invalid') == none
	paths := ['/C:/a', '/c:\\a', '/z:relative', '/1:/a', 'C:/a']
	assert normalize_wasi_windows_path(&paths[0], true) == 'C:/a'
	assert normalize_wasi_windows_path(&paths[1], true) == 'c:\\a'
	assert normalize_wasi_windows_path(&paths[2], true) == '/z:relative'
	assert normalize_wasi_windows_path(&paths[3], true) == '/1:/a'
	assert normalize_wasi_windows_path(&paths[0], false) == '/C:/a'
}
fn test_reordered_code_ranges_and_utf8_rejection() {
	language := plain_text_language()
	code := 'const a: fn(Bcd(Efgh)) -> Ijklm = pqrs.tuv'
	parsed := [HighlightRun{ range: Range{ start: 9, end: 11 }, id: 1 }, HighlightRun{ range: Range{ start: 12, end: 15 }, id: 2 }, HighlightRun{ range: Range{ start: 16, end: 20 }, id: 3 }, HighlightRun{ range: Range{ start: 26, end: 31 }, id: 4 }]
	label := ExtensionCodeLabel{ code: code.clone(), spans: [CodeLabelSpan{ range: Range{ start: 34, end: code.len } }, CodeLabelSpan{ range: Range{ start: 7, end: 31 } }], filter_range: Range{ end: 7 } }
	result := build_code_label(&label, &parsed, &language)?
	assert result.text == code[34..] + code[7..31]
	assert result.runs.len == 4 && result.runs[0].range.start == 10
	invalid := ExtensionCodeLabel{ code: '🏀', spans: [CodeLabelSpan{ range: Range{ start: 1, end: 4 } }] }
	assert build_code_label(&invalid, &[]HighlightRun{}, &language) == none
	bad_filter := ExtensionCodeLabel{ spans: [CodeLabelSpan{ kind: .literal, text: 'abc' }], filter_range: Range{ end: 5 } }
	assert build_code_label(&bad_filter, &[]HighlightRun{}, &language) == none
}
fn test_completion_kind_and_unknown_values() {
	for kind in 1 .. 26 { assert lsp_completion_item_kind_to_extension(i32(kind)).kind != .other }
	assert lsp_completion_item_kind_to_extension(27).other == 27
	assert lsp_insert_text_format_to_extension(2).kind == .snippet
	assert lsp_insert_text_format_to_extension(19).other == 19
	assert extract_int('not an integer') == -1
	assert symbol_kind_to_extension(.namespace) == .namespace
	completion := lsp_completion_to_extension(LspCompletion{ label: 'label', kind: 3, insert_text_format: 2, label_details: CompletionLabelDetails{ detail: 'suffix' } })
	assert completion.kind?.kind == .function_ && completion.label_details?.detail? == 'suffix'
}
