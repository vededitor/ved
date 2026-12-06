// vtest vflags: -ownership
module settingsprofileselector

import sync.arc

fn fake_matcher(candidates &[]Candidate, query &string, smart bool, sensitive bool, limit int) ![]Match {
	assert !smart && sensitive && limit == 100
	mut result := []Match{}
	for c in candidates {
		if c.text.contains(*query) {
			result << Match{ candidate_id: c.id, text: c.text.clone(), positions: [0] }
		}
	}
	return result
}

fn test_initial_active_and_render() {
	store := SettingsStore{ configured: ['Work', 'Home'], active: profile_name('Home') }
	s := new_selector(&store, 7)
	assert s.delegate.selected_index() == 2
	assert s.delegate.match_count() == 3
	assert s.focus_handle() == 7
	assert s.render().initial_width_rem == 22
	assert s.delegate.render_match(0, true)?.label == 'Disabled'
}

fn test_preview_restore_and_confirm() {
	mut store := SettingsStore{ configured: ['Work'], active: profile_name('Work') }
	mut s := new_selector(&store, 1)
	s.delegate.set_selected_index(0, mut store)
	assert !store.active.present
	s.delegate.dismissed(mut store)
	assert store.active.value == 'Work'
	s.delegate.set_selected_index(0, mut store)
	s.delegate.confirm()
	s.delegate.dismissed(mut store)
	assert !store.active.present
	assert s.delegate.dismiss_count() == 3
}

fn test_matches_keep_original_ids_and_clamp() {
	mut store := SettingsStore{ configured: ['Work', 'Home'], active: profile_name('Home') }
	mut s := new_selector(&store, 1)
	task := s.delegate.update_matches('Work'.to_owned())
	assert task.run(mut s.delegate, mut store, fake_matcher)!
	assert s.delegate.selected_index() == 0
	assert store.active.value == 'Work'
	empty := s.delegate.update_matches('nothing'.to_owned())
	assert empty.run(mut s.delegate, mut store, fake_matcher)!
	assert s.delegate.match_count() == 0
	assert store.active.value == 'Work'
	s.delegate.dismissed(mut store)
	assert store.active.value == 'Home'
}

fn test_empty_query_without_matcher_and_error() {
	mut store := SettingsStore{ configured: ['Work'] }
	mut s := new_selector(&store, 1)
	task := s.delegate.update_matches(''.to_owned())
	assert task.run(mut s.delegate, mut store, unavailable_matcher)!
	bad := s.delegate.update_matches('Work'.to_owned())
	bad.run(mut s.delegate, mut store, unavailable_matcher) or {
		assert err.msg().contains('not connected')
		return
	}
	assert false
}

fn expired_token() arc.Weak[SelectorToken] {
	handle := arc.new(SelectorToken{8})
	return handle.downgrade()
}

fn test_expired_task_and_bounds() {
	mut store := SettingsStore{ configured: ['Work'] }
	mut d := new_delegate(expired_token(), &store)
	task := d.update_matches(''.to_owned())
	assert !task.run(mut d, mut store, unavailable_matcher)!
	assert d.render_match(40, false) == none
	d.set_selected_index(40, mut store)
	assert !store.active.present
}

fn selector_lifetime() arc.Weak[SelectorToken] {
	store := SettingsStore{}
	selector := new_selector(&store, 8)
	return selector.handle.downgrade()
}

fn test_selector_releases_its_strong_owner() {
	weak := selector_lifetime()
	assert weak.upgrade() == none
}
