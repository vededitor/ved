// vtest vflags: -ownership
module zlogfilter

import sync.arc

fn make_scope(text string) [4]string { return scope_alloc_from_scope_str(&text) or { panic(text) } }

fn test_scope_depth_and_level_parsing() {
	assert make_scope('foo..bar') == ['foo', 'bar', '', '']!
	assert make_scope('.a.b.c.d') == ['a', 'b', 'c', 'd']!
	assert check_scope('') == none
	assert check_scope('....') == none
	assert check_scope('a.b.c.d.') == none
	assert check_scope('a.b.c.d.e') == none
	assert check_level('TrAcE')? == .trace
	assert check_level('')? == .trace
	assert check_level('disabled')? == .off
	assert check_level('unknown') == none
}

fn test_breadth_first_tree_and_inherited_scope() {
	settings := {
		'a.b.c.d': 'trace'
		'e.f.g.h': 'debug'
		'i.j.k.l': 'info'
		'm.n.o.p': 'warn'
		'q.r.s.t': 'error'
	}
	defaults := []Directive{}
	scopes := new_from_settings_and_env(&settings, none, &defaults)
	assert scopes.root_count == 5
	assert scopes.entries.len == 20
	assert scopes.entries[0].scope == 'a'
	assert scopes.entries[4].scope == 'q'
	path := make_scope('e.f.g.h')
	assert scopes.is_enabled(&path, none, .debug) == .enabled
	assert scopes.is_enabled(&path, none, .trace) == .disabled
	missing := make_scope('e.f.g')
	assert scopes.is_enabled(&missing, none, .info) == .not_configured
	parent_settings := {
		'a':     'warn'
		'a.b':   'debug'
		'a.b.c': 'off'
	}
	parents := new_from_settings_and_env(&parent_settings, none, &defaults)
	a := make_scope('a.x.y')
	ab := make_scope('a.b.x')
	abc := make_scope('a.b.c.d')
	assert parents.is_enabled(&a, none, .info) == .disabled
	assert parents.is_enabled(&ab, none, .debug) == .enabled
	assert parents.is_enabled(&abc, none, .error) == .disabled
}

fn test_precedence_and_module_exact_match() {
	defaults := [Directive{'a.b', .warn}, Directive{'crate::fallback', .error}]
	env := EnvFilter{
		directive_names:  ['a.b', 'a.b.c', 'crate::module', 'ignored']
		directive_levels: [
			.trace,
			.info,
			.debug,
		]
	}
	settings := {
		'a.b':           'error'
		'crate':         'trace'
		'crate::module': 'warn'
		'bad':           'invalid'
	}
	scopes := new_from_settings_and_env(&settings, &env, &defaults)
	ab := make_scope('a.b')
	abc := make_scope('a.b.c')
	assert scopes.is_enabled(&ab, none, .warn) == .disabled
	assert scopes.is_enabled(&abc, none, .info) == .enabled
	empty_scope := [4]string{}
	just_crate := make_scope('crate')
	specific := make_scope('crate.specific')
	assert scopes.is_enabled(&empty_scope, 'crate::module', .debug) == .enabled
	assert scopes.is_enabled(&just_crate, 'crate::module', .debug) == .disabled
	assert scopes.is_enabled(&specific, 'crate::module', .debug) == .enabled
	assert scopes.is_enabled(&empty_scope, 'crate::module::child', .debug) == .enabled
	unknown := make_scope('unknown')
	assert scopes.is_enabled(&unknown, 'crate::fallback', .warn) == .disabled
	assert scopes.is_enabled(&unknown, 'crate::fallback::child', .error) == .not_configured
	ignored := make_scope('ignored')
	assert scopes.is_enabled(&ignored, none, .trace) == .not_configured
}

fn read_filter(filter Filter) bool {
	path := make_scope('work.part')
	for _ in 0 .. 50 { if !filter.is_scope_enabled(&path, none, .trace) { return false } }
	return true
}

fn test_shared_filter_refresh_fast_path_and_cleanup() {
	filter := new_filter()
	other := filter.clone()
	assert filter.state.strong_count() == 2
	filter.init_env_filter(EnvFilter{ level_global: .warn })
	settings := {
		'work': 'trace'
	}
	filter.refresh_from_settings(&settings)
	assert other.is_possibly_enabled_level(.trace)
	work := make_scope('work.part')
	missing := make_scope('other')
	assert other.is_scope_enabled(&work, none, .trace)
	assert !other.is_scope_enabled(&missing, none, .info)
	thread_a := spawn read_filter(filter.clone())
	thread_b := spawn read_filter(other.clone())
	assert thread_a.wait()
	assert thread_b.wait()
	assert filter.state.strong_count() == 2
	empty_settings := map[string]string{}
	filter.refresh_from_settings(&empty_settings)
	assert !other.is_possibly_enabled_level(.debug)
	assert !other.is_scope_enabled(&work, none, .trace)
	assert other.is_scope_enabled(&missing, none, .warn)
}

fn test_platform_defaults_and_empty_map() {
	assert empty().is_empty()
	defaults := default_filters()
	settings := map[string]string{}
	scopes := new_from_settings_and_env(&settings, none, &defaults)
	empty_scope := [4]string{}
	assert scopes.is_enabled(&empty_scope, 'usvg::parser', .warn) == .disabled
	assert scopes.is_enabled(&empty_scope, 'usvg::parser', .error) == .enabled
	pet := make_scope('pet')
	assert scopes.is_enabled(&pet, none, .info) == .disabled
}

fn test_environment_survives_repeated_settings_refreshes() {
	filter := new_filter()
	filter.init_env_filter(EnvFilter{
		level_global:     .warn
		directive_names:  ['environment']
		directive_levels: [.trace]
	})
	settings := {
		'configured': 'debug'
	}
	empty_settings := map[string]string{}
	environment_scope := make_scope('environment.child')
	configured_scope := make_scope('configured')
	for _ in 0 .. 3 {
		filter.refresh_from_settings(&settings)
		assert filter.is_scope_enabled(&environment_scope, none, .trace)
		assert filter.is_scope_enabled(&configured_scope, none, .debug)
		filter.refresh_from_settings(&empty_settings)
		assert filter.is_scope_enabled(&environment_scope, none, .trace)
		assert !filter.is_scope_enabled(&configured_scope, none, .debug)
		// The initialization bit remains set after every read of the environment.
		assert filter.state.get().env_initialized
	}
}

fn lock_after_final_filter_scope() arc.Weak[FilterRwLock] {
	filter := new_filter()
	other := filter.clone()
	filter.init_env_filter(EnvFilter{ directive_names: ['retained'], directive_levels: [.debug] })
	settings := {
		'owned.scope': 'trace'
	}
	other.refresh_from_settings(&settings)
	assert filter.state.strong_count() == 2
	assert filter.state.get().lock.strong_count() == 1
	return filter.state.get().lock.downgrade()
}

fn test_final_filter_drop_releases_nested_native_lock_owner() {
	witness := lock_after_final_filter_scope()
	// A weak child witness detects omission of recursive field destruction:
	// dropping only the state control block would leave this lock upgradeable.
	assert witness.upgrade() == none
}

fn check_scope(text string) ?[4]string { return scope_alloc_from_scope_str(&text) }

fn check_level(text string) ?LevelFilter { return level_filter_from_str(&text) }
