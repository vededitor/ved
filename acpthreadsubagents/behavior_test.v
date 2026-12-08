module acpthreadsubagents

fn test_omission_null_and_capability_replacement() {
	mut association := SubagentAssociation{}
	announced := UpdateV2{
		session_id: 'child'
		title: reported('Investigator'.to_owned())
		description: reported('Looks into failures'.to_owned())
		capabilities: reported(SessionCapabilities{cancel: CancelCapabilities{}})
	}
	association.apply(&announced)
	assert association.title or { '' } == 'Investigator'
	assert association.can_cancel
	before := association.clone()
	association.apply(&UpdateV2{session_id: 'child'})
	assert association == before
	association.apply(&UpdateV2{
		session_id: 'child'
		title: cleared[string]()
		capabilities: reported(SessionCapabilities{})
	})
	assert association.title == none
	assert association.description or { '' } == 'Looks into failures'
	assert !association.can_cancel
	association.apply(&announced)
	association.apply(&UpdateV2{capabilities: cleared[SessionCapabilities]()})
	assert !association.can_cancel
	drop_owned(announced)
	assert association.title or { '' } == 'Investigator'
}

fn test_directory_fields_inherit_independently_and_deduplicate() {
	parent := PathList{['/project'.to_owned(), '/shared'.to_owned()]}
	mut association := SubagentAssociation{}
	assert association.effective_work_dirs(none) == none
	inherited := association.effective_work_dirs(&parent) or { panic('missing inherited dirs') }
	assert inherited.ordered_paths == ['/project', '/shared']
	association.apply(&UpdateV2{cwd: reported('/worktree'.to_owned())})
	cwd_only := association.effective_work_dirs(&parent) or { panic('missing cwd') }
	assert cwd_only.ordered_paths == ['/worktree', '/shared']
	association.apply(&UpdateV2{additional_directories: reported([]string{})})
	cleared_extra := association.effective_work_dirs(&parent) or { panic('missing cwd') }
	assert cleared_extra.ordered_paths == ['/worktree']
	association.apply(&UpdateV2{
		cwd: cleared[string]()
		additional_directories: reported(['/other'.to_owned(), '/project'.to_owned(), '/other'.to_owned()])
	})
	deduped := association.effective_work_dirs(&parent) or { panic('missing parent cwd') }
	assert deduped.ordered_paths == ['/project', '/other']
}

fn test_v1_paths_and_null_omission() {
	converted := update_from_v1(UpdateV1{
		session_id: 'child'
		cwd: reported('/worktree'.to_owned())
		additional_directories: reported(['/shared'.to_owned()])
	}) or { panic(err) }
	assert converted.cwd.kind == .value && converted.cwd.value == '/worktree'
	assert converted.additional_directories.value == ['/shared']
	invalid := update_from_v1(UpdateV1{
		cwd: reported('relative'.to_owned())
		additional_directories: reported(['/shared'.to_owned(), 'relative'.to_owned()])
	}) or { panic(err) }
	assert invalid.cwd.kind == .undefined
	assert invalid.additional_directories.kind == .undefined
	cleared_fields := update_from_v1(UpdateV1{
		cwd: cleared[string]()
		additional_directories: cleared[[]string]()
	}) or { panic(err) }
	assert cleared_fields.cwd.kind == .null_value
	assert cleared_fields.additional_directories.kind == .null_value
}

fn test_state_extensions_integer_tokens_and_metadata() {
	wire := '{"state":"_paused","reason":"x","count":18446744073709551615,"stopReason":"future"}'.to_owned()
	converted := update_from_v1(UpdateV1{
		session_id: 'child'
		state: reported(StateV1{wire.clone()})
		capabilities: reported(SessionCapabilities{
			cancel: CancelCapabilities{meta_json: '{"cancel":true}'}
			meta_json: '{"capabilities":true}'
		})
		meta_json: '{"dropped":true}'
	}) or { panic(err) }
	assert converted.state.kind == .value
	assert converted.state.value.wire_json == wire
	cap := converted.capabilities.value.cancel or { panic('cancel lost') }
	assert cap.meta_json or { '' } == '{"cancel":true}'
	assert converted.capabilities.value.meta_json or { '' } == '{"capabilities":true}'
	assert converted.session_id == 'child'
	if _ := state_from_v1(StateV1{'not JSON'}) { assert false }
	if _ := state_from_v1(StateV1{'[]'}) { assert false }
	null_state := update_from_v1(UpdateV1{state: cleared[StateV1]()}) or { panic(err) }
	assert null_state.state.kind == .null_value
	undefined_state := update_from_v1(UpdateV1{}) or { panic(err) }
	assert undefined_state.state.kind == .undefined
}

fn test_directory_dedup_uses_native_components_without_resolving_parents() {
	association := SubagentAssociation{}
	$if windows {
		parent := PathList{[r'C:\project\src\', 'C:/project/src/.', r'C:\shared\\lib',
			'C:/shared/lib', r'C:\project\src\..\src', 'C:/project/src/../src/.']}
		result := association.effective_work_dirs(&parent) or { panic('cwd') }
		assert result.ordered_paths == [r'C:\project\src\', r'C:\shared\\lib', r'C:\project\src\..\src']
		assert absolute_path_from_v1(r'\relative-to-drive-root') == none
		assert absolute_path_from_v1(r'C:relative-to-drive-cwd') == none
	} $else {
		parent := PathList{['/project//src/', '/project/src/.', '/shared//lib',
			'/shared/lib', '/project/src/../src', '/project/src/../src/.']}
		result := association.effective_work_dirs(&parent) or { panic('cwd') }
		assert result.ordered_paths == ['/project//src/', '/shared//lib', '/project/src/../src']
	}
}
