// SPDX-License-Identifier: GPL-3.0-or-later
module workspacecontent

// Transparent siblings from settings_content. Schema ranges do not clamp their
// deserialized values; the application applies those bounds at a later stage.
pub type DelayMs = u64

pub struct PixelSetting {
pub:
	value f32
}

pub struct InactiveOpacity {
pub:
	value f32
}

pub struct CenteredPaddingSettings {
pub:
	value f32 = 0.2
}

pub struct NonZeroUsize {
	value u64
}

pub fn nonzero_usize(value u64) !NonZeroUsize {
	if value == 0 { return error('expected a nonzero unsigned integer') }
	$if x32 {
		if value > 0xffff_ffff { return error('usize overflow') }
	}
	return NonZeroUsize{ value: value }
}

pub fn (value NonZeroUsize) get() u64 { return value.value }

pub struct CommandAliasTarget implements Owned, IClone, Drop {
pub mut:
	value string
}

pub fn (mut value CommandAliasTarget) drop() { value.value = '' }

pub fn (mut value WorkspaceSettingsContent) drop() {
	value.command_aliases = map[string]CommandAliasTarget{}
	value.resize_all_panels_in_dock = none
	value.window_title_format = none
	value.window_title_separator = none
}

pub fn new_command_alias(name string) CommandAliasTarget {
	return CommandAliasTarget{ value: name }
}

pub fn (value &'a CommandAliasTarget) as_str['a]() &'a string { return &value.value }

pub fn (value &'a WorkspaceSettingsContent) aliases['a]() &'a map[string]CommandAliasTarget {
	return &value.command_aliases
}
