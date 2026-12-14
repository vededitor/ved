// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger for crates/release_channel/src/lib.rs.
// Executable V logic and adapted API documentation are in release_channel.v.
module releasechannel

// Rust source line 1: //! Provides constructs for the Zed app version and release channel.
// Rust source line 12: /// stable | dev | nightly | preview
// Rust source line 21: /// When a crate in zed is used as a dependency that uses the `crane` nix
// Rust source line 22: /// library, it vendors each crate separately and builds it in isolation, which
// Rust source line 23: /// makes the `include_str!` fail.
// Rust source line 24: ///
// Rust source line 25: /// The build script checks for `$ZED_RELEASE_CHANNEL` and emits the `cfg`
// Rust source line 43: /// The app identifier for the current release channel, Windows only.
// Rust source line 54: /// The Git commit SHA that Zed was built at.
// Rust source line 63: /// Creates a new [`AppCommitSha`].
// Rust source line 68: /// Returns the global [`AppCommitSha`], if one is set.
// Rust source line 74: /// Sets the global [`AppCommitSha`].
// Rust source line 79: /// Returns the full commit SHA.
// Rust source line 84: /// Returns the short (7 character) commit SHA.
// Rust source line 94: /// The version of Zed.
// Rust source line 98: /// Load the app version from env.
// Rust source line 127: /// Returns the global version number.
// Rust source line 137: /// A Zed release channel.
// Rust source line 140: /// The development release channel.
// Rust source line 141: ///
// Rust source line 142: /// Used for local debug builds of Zed.
// Rust source line 146: /// The Nightly release channel.
// Rust source line 149: /// The Preview release channel.
// Rust source line 152: /// The Stable release channel.
// Rust source line 160: /// Initializes the release channel.
// Rust source line 166: /// Initializes the release channel for tests that rely on fake release channel.
// Rust source line 172: /// Returns the Zed docs URL for the current release channel for the given
// Rust source line 173: /// `slug`.
// Rust source line 181: /// All release channels.
// Rust source line 189: /// Returns the global [`ReleaseChannel`].
// Rust source line 194: /// Returns the global [`ReleaseChannel`], if one is set.
// Rust source line 200: /// Returns whether we want to poll for updates for this [`ReleaseChannel`]
// Rust source line 205: /// Returns the display name for this [`ReleaseChannel`].
// Rust source line 215: /// Returns the programmatic name for this [`ReleaseChannel`].
// Rust source line 225: /// Returns the application ID that's used by Wayland as application ID
// Rust source line 226: /// and WM_CLASS on X11.
// Rust source line 227: /// This also has to match the bundle identifier for Zed on macOS.
// Rust source line 237: /// Returns the query parameter for this [`ReleaseChannel`].
// Rust source line 247: /// Returns the Zed docs URL for this [`ReleaseChannel`] for the given
// Rust source line 248: /// `slug`.
// Rust source line 265: /// Error indicating that release channel string does not match any known release channel names.
