// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/zed/src/zed/migrate.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module zedmigrate

import os
import sync.arc

pub enum MigrationType {
	keymap
	settings
}

pub enum ToolbarItemLocation {
	hidden
	secondary
}

pub struct MigrationEvent {
pub:
	migration_type MigrationType
	migrating_in_memory bool
}

// Typed adapters for paths, the Fs trait, and the sibling migrator module.
// Loading/writing errors propagate; a migration-parser error means no migration,
// matching the source's `let Ok(Some(...))` and `if let Ok(Some(...))` branches.
pub struct Paths implements IClone {
pub:
	keymap string
	settings string
	keymap_backup string
	settings_backup string
}

pub struct MigrationOutput {
pub:
	changed bool
	text string
}

pub interface MigrationHost {
mut:
	load(kind MigrationType) !string
	migrate(kind MigrationType, text &string) !MigrationOutput
	is_file(path &string) bool
	canonicalize(path &string) !string
	atomic_write(path string, text string) !
}

pub struct Workspace {
pub:
	id string
}

pub struct MigrationNotification {
pub:
	id u64
}

// The App adapter owns the global notifier, just as GPUI owns its Entity.
pub struct App {
mut:
	notifiers []arc.Arc[MigrationNotification]
}

pub fn try_global(app &App) ?arc.Arc[MigrationNotification] {
	if app.notifiers.len == 0 { return none }
	return app.notifiers[0].clone()
}

pub fn set_global(notifier arc.Arc[MigrationNotification], mut app App) {
	app.notifiers = [notifier]
}

// A check owns only Copy data. The generation identifies the retained Task;
// replacing/resetting it cancels delivery from an earlier background check.
pub struct MigrationCheck {
pub:
	generation u64
	kind MigrationType
}

pub struct MigrationBanner {
	workspace arc.Weak[Workspace]
	paths Paths
pub mut:
	migration_type ?MigrationType
	markdown ?string
	location ToolbarItemLocation
	notify_count int
	location_events []ToolbarItemLocation
	subscribed bool
mut:
	pending ?MigrationCheck
	generation u64
}

pub fn new(workspace arc.Weak[Workspace], paths Paths, app &App) MigrationBanner {
	return MigrationBanner{
		workspace: workspace
		paths: paths
		// Only existence is needed. Comparing a temporary Option[Arc] would
		// leave an unretained owner with the current upstream compiler.
		subscribed: app.notifiers.len > 0
	}
}

pub fn (mut banner MigrationBanner) handle_notification(event MigrationEvent) {
	if event.migrating_in_memory {
		banner.migration_type = event.migration_type
		banner.show()
	} else {
		banner.location = .hidden
		banner.location_events << .hidden
		banner.reset()
	}
}

pub fn (mut banner MigrationBanner) show() {
	kind := banner.migration_type or { return }
	file_type := if kind == .keymap { 'keymap' } else { 'settings' }
	backup := if kind == .keymap { os.file_name(banner.paths.keymap_backup) } else { os.file_name(banner.paths.settings_backup) }
	banner.markdown = 'Your ${file_type} file uses deprecated settings which can be automatically updated. A backup will be saved to `${backup}`'
	banner.location = .secondary
	banner.location_events << .secondary
	banner.notify_count++
}

pub fn (mut banner MigrationBanner) reset() {
	banner.pending = none
	banner.generation++
	banner.migration_type = none
	banner.markdown = none
	banner.notify_count++
}

// The ItemHandle/Editor adapter supplies target_file_abs_path, or none for an
// item that cannot act as an Editor. The host runs the returned check off-thread
// and delivers it through finish_check; stale/cancelled results are ignored.
pub fn (mut banner MigrationBanner) set_active_pane_item(target ?string) ToolbarItemLocation {
	banner.reset()
	path := target or { return .hidden }
	if path == banner.paths.keymap {
		banner.migration_type = .keymap
		banner.pending = MigrationCheck{generation: banner.generation, kind: .keymap}
	} else if path == banner.paths.settings {
		banner.migration_type = .settings
		banner.pending = MigrationCheck{generation: banner.generation, kind: .settings}
	}
	return .hidden
}

pub fn (banner &MigrationBanner) pending_check() ?MigrationCheck { return banner.pending }

pub fn (mut banner MigrationBanner) finish_check(check MigrationCheck, should_migrate bool) {
	pending := banner.pending or { return }
	if check.generation != pending.generation || check.kind != pending.kind { return }
	banner.pending = none
	if should_migrate { banner.show() }
}

pub fn run_check(check MigrationCheck, mut host MigrationHost) !bool {
	return should_migrate(check.kind, mut host)
}

pub struct ThemeStyle implements IClone {
pub:
	font_family string
	font_size f32 = 16
	text_color u32
	background_color u32
	info_background u32
	border_variant u32
}

// The GPUI/Markdown adapter consumes this descriptor to build the original
// hierarchy. The button retains a Weak workspace, never a borrowed stack value.
pub struct BannerView {
pub:
	markdown ?string
	style ThemeStyle
	line_height f32
	max_text_height f32
	background_opacity f32 = 0.6
	padding_y int = 1
	padding_left int = 2
	padding_right int = 1
	gap int = 2
	border_width int = 1
	rounded_small bool = true
	justify_between bool = true
	overflow_hidden bool = true
	text_size string = 'Default'
	warning_icon string = 'Warning'
	warning_size string = 'XSmall'
	warning_color string = 'Warning'
	button_id string = 'backup-and-migrate'
	button_label string = 'Backup and Update'
	migration_type ?MigrationType
mut:
	workspace arc.Weak[Workspace]
	paths Paths
}

pub fn (banner &MigrationBanner) render(style ThemeStyle) BannerView {
	line_height := style.font_size * 1.3
	return BannerView{
		markdown: if text := banner.markdown { text.clone() } else { none }
		style: style
		line_height: line_height
		max_text_height: 2 * line_height
		migration_type: banner.migration_type
		workspace: banner.workspace.clone()
		paths: banner.paths.clone()
	}
}

// The scheduler calls this for the button's retained job and uses the weak
// workspace to present any returned error, matching detach_and_notify_err.
pub fn (view &BannerView) backup_and_update(mut host MigrationHost) ! {
	kind := view.migration_type or { return error('migration button has no migration type') }
	write_migration(kind, &view.paths, mut host)!
}

pub fn (view &BannerView) notification_workspace() ?arc.Arc[Workspace] {
	return view.workspace.upgrade()
}

fn should_migrate(kind MigrationType, mut host MigrationHost) !bool {
	old_text := host.load(kind)!
	result := host.migrate(kind, &old_text) or { return false }
	return result.changed
}

pub fn should_migrate_keymap(mut host MigrationHost) !bool {
	return should_migrate(.keymap, mut host)
}

pub fn should_migrate_settings(mut host MigrationHost) !bool {
	return should_migrate(.settings, mut host)
}

fn write_migration(kind MigrationType, paths &Paths, mut host MigrationHost) ! {
	old_text := host.load(kind)!
	result := host.migrate(kind, &old_text) or { return }
	if !result.changed { return }
	path := if kind == .keymap { paths.keymap.clone() } else { paths.settings.clone() }
	label := if kind == .keymap { 'keymap' } else { 'settings' }
	if host.is_file(&path) {
		backup := if kind == .keymap { paths.keymap_backup.clone() } else { paths.settings_backup.clone() }
		host.atomic_write(backup, old_text) or {
			return error('Failed to create settings backup in home directory: ${err.msg()}')
		}
		resolved := host.canonicalize(&path) or {
			return error('Failed to canonicalize ${label} path "${path}": ${err.msg()}')
		}
		host.atomic_write(resolved.clone(), result.text) or {
			return error('Failed to write ${label} to file "${resolved}": ${err.msg()}')
		}
	} else {
		host.atomic_write(path.clone(), result.text) or {
			return error('Failed to write ${label} to file "${path}": ${err.msg()}')
		}
	}
}

pub fn write_keymap_migration(paths &Paths, mut host MigrationHost) ! {
	write_migration(.keymap, paths, mut host)!
}

pub fn write_settings_migration(paths &Paths, mut host MigrationHost) ! {
	write_migration(.settings, paths, mut host)!
}
