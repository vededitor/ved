module conversation

fn test_thread_confusable_scans_complete_locally_and_cache_by_kind() {
	mut cx := ViewContext{}
	host := '*.xn--pple-43d.com'
	pending := te_confusable_scan('host', host.clone(), &cx) or { panic('pending') }
	assert pending.pending
	te_request_confusable_scan('host', host.clone(), mut cx)
	te_request_confusable_scan('host', host.clone(), mut cx)
	assert cx.notifications == 1
	assert cx.effects.len == 0
	finding := te_confusable_scan('host', host.clone(), &cx) or { panic('host') }
	assert !finding.pending
	assert finding.display == '*.аpple.com'
	assert finding.characters[0].description == '‘а’ (U+0430 Cyrillic)'
	again := te_confusable_scan('host', host.clone(), &cx) or { panic('cached host') }
	assert again.display == finding.display
	assert again.characters[0].description == finding.characters[0].description
	assert te_confusable_scan('path', host.clone(), &cx) == none
	path := 'folder/\u200bfile'
	te_request_confusable_scan('path', path.clone(), mut cx)
	warning := te_confusable_scan('path', path.clone(), &cx) or { panic('path') }
	assert warning.display == path
	assert warning.characters[0].description == 'U+200B zero-width space'
	assert cx.notifications == 2
}
