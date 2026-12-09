// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from Zed crates/release_channel/src/lib.rs at 1ee5d079.
// Provides constructs for the Zed app version and release channel.
module releasechannel

import strconv

pub const zed_docs_url = 'https://zed.dev/docs'
pub const all_channels = [ReleaseChannel.dev, .nightly, .preview, .stable]!
// Rust str::trim uses Unicode White_Space, not only ASCII whitespace.
const rust_whitespace = '\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000'

// A Zed release channel. Dev is the default for local debug builds.
pub enum ReleaseChannel {
	dev
	nightly
	preview
	stable
}

// BuildEnvironment is the boundary for Rust's build-script/include_str inputs.
// The ui2 application supplies the bundled channel and compile-time environment;
// a runtime override is considered only for debug builds, as in the source.
pub struct BuildEnvironment implements IClone {
pub:
	debug_assertions bool
	compile_time_channel ?string
	bundled_channel string
	runtime_channel ?string
}

pub fn compile_time_release_channel_name(config &BuildEnvironment) string {
	// Separately vendored crates cannot include the neighbouring RELEASE_CHANNEL
	// file; their build script supplies ZED_RELEASE_CHANNEL instead.
	if value := config.compile_time_channel {
		return value.trim(rust_whitespace)
	}
	return config.bundled_channel.trim(rust_whitespace)
}

// The application owns this cache in place of GPUI's process-global LazyLock.
pub struct ChannelCache {
mut:
	value ?ReleaseChannel
}

pub fn (mut cache ChannelCache) get(config &BuildEnvironment) !ReleaseChannel {
	if value := cache.value {
		return value
	}
	mut name := compile_time_release_channel_name(config)
	if config.debug_assertions {
		if value := config.runtime_channel {
			name = value.clone()
		}
	}
	value := from_str(&name)!
	cache.value = value
	return value
}

// The app identifier for the current release channel on Windows.
pub fn (channel ReleaseChannel) app_identifier() string {
	return match channel {
		.dev { 'Zed-Editor-Dev' }
		.nightly { 'Zed-Editor-Nightly' }
		.preview { 'Zed-Editor-Preview' }
		.stable { 'Zed-Editor-Stable' }
	}
}

// The Git commit SHA that Zed was built at. Construction consumes the string.
pub struct AppCommitSha implements IClone {
pub:
	value string
}

pub fn new_commit_sha(sha string) AppCommitSha {
	return AppCommitSha{value: sha}
}

pub fn (sha &AppCommitSha) full() string {
	return sha.value.clone()
}

// Rust takes seven Unicode scalar values, not seven UTF-8 bytes.
pub fn (sha &AppCommitSha) short() string {
	runes := sha.value.runes()
	return runes[..if runes.len < 7 { runes.len } else { 7 }].string()
}

// Owned semver representation. Numeric components retain Rust semver's u64 range.
pub struct Version implements IClone {
pub:
	major u64
	minor u64
	patch u64
	prerelease string
	build string
}

pub fn (version &Version) str() string {
	mut text := '${version.major}.${version.minor}.${version.patch}'
	if version.prerelease.len > 0 {
		text += '-${version.prerelease}'
	}
	if version.build.len > 0 {
		text += '+${version.build}'
	}
	return text
}

fn valid_identifiers(value &string, prerelease bool) bool {
	if value.len == 0 { return false }
	for part in value.split('.') {
		if part.len == 0 { return false }
		mut numeric := true
		for byte in part.bytes() {
			if !(byte >= `0` && byte <= `9`) { numeric = false }
			if !((byte >= `0` && byte <= `9`) || (byte >= `A` && byte <= `Z`)
				|| (byte >= `a` && byte <= `z`) || byte == `-`) { return false }
		}
		if prerelease && numeric && part.len > 1 && part[0] == `0` { return false }
	}
	return true
}

fn version_number(value &string) !u64 {
	if value.len == 0 || (value.len > 1 && (*value)[0] == `0`) {
		return error('invalid semantic version number')
	}
	for byte in value.bytes() {
		if byte < `0` || byte > `9` { return error('invalid semantic version number') }
	}
	return strconv.parse_uint(*value, 10, 64)!
}

pub fn parse_version(value &string) !Version {
	mut core := value.clone()
	mut build := ''
	mut prerelease := ''
	if split := core.index('+') {
		build = core[split + 1..].clone()
		core = core[..split].clone()
		if !valid_identifiers(&build, false) { return error('invalid semantic version build metadata') }
	}
	if split := core.index('-') {
		prerelease = core[split + 1..].clone()
		core = core[..split].clone()
		if !valid_identifiers(&prerelease, true) { return error('invalid semantic version prerelease') }
	}
	parts := core.split('.')
	if parts.len != 3 { return error('semantic version requires major.minor.patch') }
	return Version{
		major: version_number(&parts[0])!
		minor: version_number(&parts[1])!
		patch: version_number(&parts[2])!
		prerelease: prerelease
		build: build
	}
}

// Load the app version, preferring the supplied ZED_APP_VERSION snapshot.
// Invalid build metadata leaves existing version metadata intact, as in Rust.
pub fn load_version(pkg_version &string, environment_version ?string, build_id ?string,
	commit_sha ?AppCommitSha, channel ReleaseChannel) !Version {
	has_override := environment_version != none
	version_text := if override := environment_version { override.clone() } else { pkg_version.clone() }
	base := parse_version(&version_text) or {
		if has_override { return error('invalid ZED_APP_VERSION: ${err}') }
		return error('invalid version in Cargo.toml: ${err}')
	}
	mut metadata := channel.dev_name().clone()
	if id := build_id { metadata += '.${id}' }
	if sha := commit_sha { metadata += '.${sha.value}' }
	return Version{
		major: base.major
		minor: base.minor
		patch: base.patch
		prerelease: base.prerelease.clone()
		build: if valid_identifiers(&metadata, false) { metadata } else { base.build.clone() }
	}
}

// The ui2 application owns globals; getters borrow and return independent values.
pub struct AppGlobals {
mut:
	version ?Version
	commit_sha ?AppCommitSha
	channel ?ReleaseChannel
}

pub fn (globals &AppGlobals) try_commit_sha() ?AppCommitSha {
	if sha := globals.commit_sha { return sha.clone() }
	return none
}

pub fn (mut globals AppGlobals) set_commit_sha(sha AppCommitSha) {
	globals.commit_sha = sha
}

pub fn (globals &AppGlobals) global_version() Version {
	if version := globals.version { return version.clone() }
	return Version{}
}

pub fn (mut globals AppGlobals) init(version Version, channel ReleaseChannel) {
	globals.version = version
	globals.channel = channel
}

pub fn (mut globals AppGlobals) init_test(version Version, channel ReleaseChannel) {
	globals.init(version, channel)
}

pub fn (globals &AppGlobals) global_channel() !ReleaseChannel {
	return globals.channel or { return error('release channel has not been initialized') }
}

pub fn (globals &AppGlobals) try_channel() ?ReleaseChannel { return globals.channel }

pub fn (globals &AppGlobals) docs_url(slug &string, default_channel ReleaseChannel) string {
	channel := globals.try_channel() or { default_channel }
	return channel.docs_url(slug)
}

pub fn (channel ReleaseChannel) poll_for_updates() bool { return channel != .dev }

pub fn (channel ReleaseChannel) display_name() string {
	return match channel {
		.dev { 'Zed Dev' }
		.nightly { 'Zed Nightly' }
		.preview { 'Zed Preview' }
		.stable { 'Zed' }
	}
}

pub fn (channel ReleaseChannel) dev_name() string {
	return match channel {
		.dev { 'dev' }
		.nightly { 'nightly' }
		.preview { 'preview' }
		.stable { 'stable' }
	}
}

// Wayland application ID, X11 WM_CLASS and macOS bundle identifier.
pub fn (channel ReleaseChannel) app_id() string {
	return match channel {
		.dev { 'dev.zed.Zed-Dev' }
		.nightly { 'dev.zed.Zed-Nightly' }
		.preview { 'dev.zed.Zed-Preview' }
		.stable { 'dev.zed.Zed' }
	}
}

pub fn (channel ReleaseChannel) release_query_param() ?string {
	return match channel {
		.nightly { 'nightly=1' }
		.preview { 'preview=1' }
		else { none }
	}
}

pub fn (channel ReleaseChannel) docs_url(slug &string) string {
	segment := match channel { .dev, .nightly { 'nightly' } .preview { 'preview' } .stable { '' } }
	mut url := zed_docs_url.clone()
	if segment.len > 0 { url += '/${segment}' }
	if slug.len > 0 { url += '/${*slug}' }
	return url
}

pub fn from_str(channel &string) !ReleaseChannel {
	return match *channel {
		'dev' { ReleaseChannel.dev }
		'nightly' { ReleaseChannel.nightly }
		'preview' { ReleaseChannel.preview }
		'stable' { ReleaseChannel.stable }
		else { return error('invalid release channel ${*channel}') }
	}
}
