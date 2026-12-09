// vtest vflags: -ownership -gc none
module zedmigrate

import sync.arc

struct MemoryHost {
mut:
	text string = 'old'
	changed bool = true
	parse_error bool
	load_error bool
	exists bool = true
	canonical_error bool
	fail_write int
	writes []string
	loads []MigrationType
}

fn (mut host MemoryHost) load(kind MigrationType) !string {
	host.loads << kind
	if host.load_error { return error('load failure') }
	return host.text.clone()
}

fn (mut host MemoryHost) migrate(kind MigrationType, text &string) !MigrationOutput {
	if host.parse_error { return error('parse failure') }
	return MigrationOutput{changed: host.changed, text: '${*text}-${kind}'}
}

fn (mut host MemoryHost) is_file(path &string) bool { return host.exists && path.len > 0 }
fn (mut host MemoryHost) canonicalize(path &string) !string {
	if host.canonical_error { return error('resolution failure') }
	return '/resolved${*path}'
}
fn (mut host MemoryHost) atomic_write(path string, text string) ! {
	if host.fail_write == host.writes.len + 1 { return error('write failure') }
	host.writes << '${path}=${text}'
}

fn fixture_paths() Paths {
	return Paths{keymap: '/keymap.json', settings: '/settings.json', keymap_backup: '/keymap.backup.json', settings_backup: '/settings.backup.json'}
}

fn test_backup_precedes_symlink_resolution_and_write() {
	paths := fixture_paths()
	mut host := MemoryHost{}
	assert should_migrate_keymap(mut host)!
	write_keymap_migration(&paths, mut host)!
	assert host.writes == ['/keymap.backup.json=old', '/resolved/keymap.json=old-keymap']
	mut missing := MemoryHost{exists: false}
	write_settings_migration(&paths, mut missing)!
	assert missing.writes == ['/settings.json=old-settings']
}

fn test_parser_no_change_and_error_do_not_write() {
	paths := fixture_paths()
	mut invalid := MemoryHost{parse_error: true}
	assert !should_migrate_settings(mut invalid)!
	write_settings_migration(&paths, mut invalid)!
	assert invalid.writes.len == 0
	mut unchanged := MemoryHost{changed: false}
	write_keymap_migration(&paths, mut unchanged)!
	assert unchanged.writes.len == 0
	mut unreadable := MemoryHost{load_error: true}
	should_migrate_keymap(mut unreadable) or { assert err.msg() == 'load failure'; return }
	assert false
}

fn test_backup_failure_stops_before_original_write() {
	paths := fixture_paths()
	mut host := MemoryHost{fail_write: 1}
	write_settings_migration(&paths, mut host) or {
		assert err.msg().starts_with('Failed to create settings backup in home directory')
		assert host.writes.len == 0
		return
	}
	assert false
}

fn test_canonicalization_failure_keeps_backup_and_original() {
	paths := fixture_paths()
	mut host := MemoryHost{canonical_error: true}
	write_keymap_migration(&paths, mut host) or {
		assert err.msg().starts_with('Failed to canonicalize keymap path')
		assert host.writes == ['/keymap.backup.json=old']
		return
	}
	assert false
}

fn test_banner_event_render_and_cancelled_background_result() {
	mut app := App{}
	assert try_global(&app) == none
	set_global(arc.new(MigrationNotification{id: 1}), mut app)
	workspace := arc.new(Workspace{id: 'workspace'.to_owned()})
	mut banner := new(workspace.downgrade(), fixture_paths(), &app)
	assert banner.subscribed
	assert banner.set_active_pane_item('/keymap.json') == .hidden
	old := banner.pending_check() or { panic('missing check') }
	assert banner.set_active_pane_item('/settings.json') == .hidden
	banner.finish_check(old, true)
	assert banner.markdown == none
	current := banner.pending_check() or { panic('missing current check') }
	mut host := MemoryHost{}
	banner.finish_check(current, run_check(current, mut host)!)
	assert banner.location == .secondary
	view := banner.render(ThemeStyle{font_family: 'UI'.to_owned(), font_size: 20})
	assert view.line_height == 26
	assert view.max_text_height == 52
	assert (view.markdown or { '' }).contains('settings.backup.json')
	assert view.notification_workspace() != none
	view.backup_and_update(mut host)!
	assert host.writes[0].starts_with('/settings.backup.json=')
	banner.handle_notification(MigrationEvent{migration_type: .settings, migrating_in_memory: false})
	assert banner.location == .hidden
	assert banner.markdown == none
	assert banner.migration_type == none
}

fn expired_notifier_after_banner() arc.Weak[MigrationNotification] {
	mut app := App{}
	notifier := arc.new(MigrationNotification{id: 42})
	weak := notifier.downgrade()
	set_global(notifier, mut app)
	workspace := arc.new(Workspace{id: 'workspace'.to_owned()})
	banner := new(workspace.downgrade(), fixture_paths(), &app)
	assert banner.subscribed
	return weak
}

fn test_banner_subscription_check_does_not_leak_notifier_owner() {
	weak := expired_notifier_after_banner()
	assert weak.upgrade() == none
}
