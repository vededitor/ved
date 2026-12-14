// vtest vflags: -ownership
module fakedefinitionlsp

import sync.arc

fn parse_fixture(content &string) ![]QueryMatch {
	mut matches := []QueryMatch{}
	for name in ['Person', 'Other'] {
		needle := 'struct ${name}'
		if offset := content.index(needle) {
			matches << QueryMatch{
				captures: [
					Capture{ index: 2, range: ByteRange{ start: offset, end: offset + needle.len } },
					Capture{ index: 1, range: ByteRange{ start: offset + 7, end: offset + needle.len } },
				]
			}
		}
	}
	return matches
}

fn language_fixture() arc.Arc[Language] {
	return arc.new(Language{ name: 'Rust', grammar_available: true, outline_available: true, outline_config: OutlineConfig{ name_capture_ix: 1, item_capture_ix: 2 }, parse: parse_fixture })
}

fn test_type_annotation_unwrapping_and_skip_rules() {
	input := '&mut Option<Box<dyn Person>>,'.to_owned()
	assert extract_base_type_name(&input) == 'Person'
	constructor := 'Arc::new(Person {'.to_owned()
	assert extract_base_type_name(&constructor) == 'Person'
	text := 'owner: Arc<Person>\n// skipped: Bad\nuse thing: Bad\npub use other: Bad\nUpper: Bad\ninvalid-name: Bad\nother: Vec<Other>,\n'
	annotations := extract_type_annotations(&text)
	assert annotations.len == 2
	assert annotations[0].name == 'owner' && annotations[0].type_name == 'Person'
	assert annotations[1].name == 'other' && annotations[1].type_name == 'Other'
}

fn test_capture_order_deduplication_and_item_requirement() {
	text := 'Person Other Person'
	matches := [
		QueryMatch{
			captures: [Capture{ index: 1, range: ByteRange{ start: 0, end: 6 } }, Capture{ index: 2 }]
		},
		QueryMatch{
			captures: [Capture{ index: 1, range: ByteRange{ start: 13, end: 19 } },
				Capture{ index: 2 }]
		},
		QueryMatch{ captures: [Capture{ index: 1, range: ByteRange{ start: 7, end: 12 } }] },
	]
	declarations := extract_declarations_from_tree(&matches, &text, OutlineConfig{ name_capture_ix: 1, item_capture_ix: 2 })
	assert declarations.len == 1 && declarations[0].name == 'Person'
	assert declarations[0].range.start == 0
}

fn test_index_definitions_types_reindex_and_removal() {
	mut index := new_index(language_fixture())
	text := 'struct Person;\nowner: Arc<Person>\nowner\nPerson\n'
	uri := 'file:///root/main.rs'.to_owned()
	index.open_buffer(uri.clone(), &text)
	assert index.is_buffer_open(&uri)
	definition := index.get_definitions(&uri, Position{ line: 3, character: 2 })?
	assert definition.len == 1 && definition[0].range.start.character == 7
	types := index.get_type_definitions(&uri, Position{ line: 2, character: 2 })?
	assert types[0].uri == uri
	index.mark_buffer_closed(&uri)
	assert !index.is_buffer_open(&uri)
	other := 'struct Other;\nOther'
	index.index_file(uri.clone(), &other)
	assert 'Person' !in index.definitions && 'Other' in index.definitions
	index.remove_definitions_for_file(&uri)
	assert index.files.len == 0 && index.definitions.len == 0
}

fn test_extra_locations_and_source_position_conventions() {
	text := '// fake-definition-lsp-extra Person /root/a.rs 2 3 4 5\n// fake-definition-lsp-extra Missing relative.rs 0 0 0 1\n// fake-definition-lsp-extra Bad /root/b.rs -1 0 0 0\n'
	extras := extract_extra_definition_locations(&text)
	assert extras.len == 1 && extras[0].location.uri == 'file:///root/a.rs'
	assert extras[0].location.range.end.character == 5
	unicode_text := 'é😀\nword_name tail'.to_owned()
	position := byte_offset_to_position(&unicode_text, 6)
	assert position.line == 0 && position.character == 2
	word := word_at_position(&unicode_text, Position{ line: 1, character: 4 })?
	assert word == 'word_name'
	assert word_at_position(&unicode_text, Position{ line: 0, character: 1 }) == none
	path := '/root/a b.rs'.to_owned()
	uri := uri_from_path(&path)?
	assert uri == 'file:///root/a%20b.rs'
	assert path_from_uri(&uri)? == path
}

fn retained_word() string {
	text := 'owned_word tail'.to_owned()
	return word_at_position(&text, Position{ character: 4 }) or { panic('missing word') }
}

fn test_selected_word_owns_storage_after_source_scope_ends() {
	word := retained_word()
	assert word == 'owned_word'
	assert word.clone() == 'owned_word'
}

struct FixtureFs {
	data map[string]string
}

fn (fs &FixtureFs) load(path &string) !string {
	if *path !in fs.data { return error('missing file') }
	return fs.data[*path].clone()
}

fn (fs &FixtureFs) files() []string { return fs.data.keys() }

struct FixtureRegistry {}

fn (mut _ FixtureRegistry) register(registration Registration) !ServerReceiver {
	assert registration.definition_provider && registration.type_definition_provider && registration.full_document_sync
	assert registration.notifications.len == 5 && registration.requests.len == 2
	return ServerReceiver{ servers: [registration.server] }
}

fn test_registration_and_notifications_retain_shared_server_state() {
	mut registry := FixtureRegistry{}
	mut receiver := register_fake_definition_server(mut registry, language_fixture(), FixtureFs{
		data: {
			'/root/main.rs':   'struct Other;\nOther'
			'/rooted/skip.rs': 'struct Person;'
		}
	})!
	server := receiver.servers.pop()
	other_owner := server.clone()
	text := 'struct Person;\nPerson'
	uri := 'file:///root/main.rs'.to_owned()
	server.did_open(uri.clone(), &text)
	events := [FileEvent{ uri: uri.clone(), kind: .deleted }]
	other_owner.did_change_watched_files(&events)
	assert server.goto_definition(&uri, Position{ line: 1, character: 1 })? != []Location{}
	server.did_close(uri.clone())
	assert other_owner.goto_definition(&uri, Position{ line: 1, character: 1 })?[0].range.start.character == 7
	server.did_change(uri.clone(), ['ignored', 'struct Person;\nPerson'])
	other_owner.did_change_watched_files(&events)
	assert server.goto_definition(&uri, Position{ line: 1, character: 1 }) == none
	folders := ['file:///root']
	server.did_change_workspace_folders(&folders)
	assert server.goto_definition(&uri, Position{ line: 1, character: 1 })? != []Location{}
}

fn test_missing_grammar_drops_stale_entry_and_parser_errors_do_not_fake_success() {
	mut index := new_index(arc.new(Language{ name: 'unavailable' }))
	uri := 'file:///root/main.rs'.to_owned()
	content := 'struct Person;'
	assert !index.index_file_inner(uri.clone(), &content, true)
	assert !index.is_buffer_open(&uri)
	mut unbound := new_index(arc.new(Language{ name: 'unbound', grammar_available: true, outline_available: true }))
	assert !unbound.index_file_inner(uri.clone(), &content, false)
}

fn test_extra_locations_unicode_whitespace_and_u32_limits() {
	text := '\u3000// fake-definition-lsp-extra Person\u00a0\t/root/a.rs\u2003+2 3 4 4294967295\r\n'
		+ '// fake-definition-lsp-extra Overflow /root/b.rs 4294967296 0 0 1\n'
		+ '// fake-definition-lsp-extra Invalid /root/c.rs + 0 0 1\n'
		+ '// fake-definition-lsp-extra Double /root/d.rs ++1 0 0 1\n'
		+ '// fake-definition-lsp-extra Separated /root/e.rs 1_0 0 0 1'
	extras := extract_extra_definition_locations(&text)
	assert extras.len == 1
	assert extras[0].name == 'Person'
	assert extras[0].location.range.start.line == 2
	assert extras[0].location.range.end.character == max_u32
}

fn test_annotations_use_unicode_whitespace_without_changing_identifiers() {
	text := 'pub\u2003owner\u00a0:\u3000Option<\u2009Arc<Person>\u2009>,\n'
		+ '\u3000// skipped: Wrong\n'
		+ 'pub\u000célève: Box<dyn Étudiant>'
	annotations := extract_type_annotations(&text)
	assert annotations.len == 2
	assert annotations[0].name == 'owner' && annotations[0].type_name == 'Person'
	assert annotations[1].name == 'élève' && annotations[1].type_name == 'Étudiant'
}
