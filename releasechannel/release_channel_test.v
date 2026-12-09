// vtest vflags: -ownership
module releasechannel

fn test_channels_and_global_ownership() {
	for channel in all_channels {
		name := channel.dev_name()
		assert from_str(&name)! == channel
		assert channel.poll_for_updates() == (channel != .dev)
	}
	mut globals := AppGlobals{}
	assert globals.global_version().str() == '0.0.0'
	globals.set_commit_sha(new_commit_sha('éabcdefg'.to_owned()))
	sha := globals.try_commit_sha()?
	assert sha.short() == 'éabcdef'
	assert sha.full() == 'éabcdefg'
	text := '1.2.3-beta.1+old'
	version := load_version(&text, none, '42', new_commit_sha('abc123'), .nightly)!
	assert version.str() == '1.2.3-beta.1+nightly.42.abc123'
	globals.init(version, .preview)
	assert globals.global_channel()! == .preview
	empty := ''
	slug := 'settings'
	assert globals.docs_url(&empty, .stable) == 'https://zed.dev/docs/preview'
	assert ReleaseChannel.dev.docs_url(&slug) == 'https://zed.dev/docs/nightly/settings'
	assert ReleaseChannel.stable.docs_url(&empty) == 'https://zed.dev/docs'
	assert ReleaseChannel.dev.release_query_param() == none
	assert ReleaseChannel.preview.app_identifier() == 'Zed-Editor-Preview'
}

fn test_semver_and_build_metadata_fallback() {
	for invalid in ['1.2', '01.2.3', '1.2.3-01', '1.2.3+', '1.2.3+a..b', '1.2.3-β', '18446744073709551616.1.2'] {
		if _ := parse_version(&invalid) { assert false, invalid }
	}
	valid := '18446744073709551615.2.3-rc.1+00'
	assert parse_version(&valid)!.str() == valid
	base := '1.2.3+old'
	version := load_version(&base, none, 'invalid space', none, .dev)!
	assert version.str() == base
	mut cache := ChannelCache{}
	config := BuildEnvironment{debug_assertions: true, bundled_channel: ' stable\n', runtime_channel: 'preview'}
	assert cache.get(&config)! == .preview
	other := BuildEnvironment{bundled_channel: 'nightly'}
	assert cache.get(&other)! == .preview
	mut production := ChannelCache{}
	prod_config := BuildEnvironment{compile_time_channel: 'nightly\n', runtime_channel: 'invalid'}
	assert production.get(&prod_config)! == .nightly
	mut unicode := ChannelCache{}
	unicode_config := BuildEnvironment{compile_time_channel: '\u00a0preview\u2007'}
	assert unicode.get(&unicode_config)! == .preview
	mut debug_override := ChannelCache{}
	untrimmed := BuildEnvironment{debug_assertions: true, bundled_channel: 'stable', runtime_channel: ' preview '}
	if _ := debug_override.get(&untrimmed) { assert false, 'runtime channel overrides must remain untrimmed' }
}
