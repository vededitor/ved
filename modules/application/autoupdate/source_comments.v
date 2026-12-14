// SPDX-License-Identifier: GPL-3.0-or-later
module autoupdate

// Exact pinned source documentation retained with its source-line locations.

// Rust source line 103
/// Checks for available updates.

// Rust source line 105
/// Dismisses the update error message.

// Rust source line 107
/// Opens the release notes for the current version in a browser.

// Rust source line 128
/// Download progress as a fraction in the range `0.0..=1.0`, or `None`

// Rust source line 129
/// when the total download size is not yet known.

// Rust source line 144
// `progress` is deliberately not compared: two `Downloading` statuses for

// Rust source line 145
// the same version are equal regardless of how far the download is.

// Rust source line 177
/// A manual check received a release response and found no newer version.

// Rust source line 204
/// Unmounts the disk image and waits for completion. This must happen

// Rust source line 205
/// before the `InstallerDir` is dropped: deleting the temp dir while the

// Rust source line 206
/// image is still mounted inside it fails silently and leaks the

// Rust source line 207
/// directory (and the downloaded DMG) in the system temp dir.

// Rust source line 217
// Safety net for early exits and cancellation; the happy path calls

// Rust source line 218
// `unmount`, which leaves the path empty.

// Rust source line 253
/// Whether or not to automatically check for updates.

// Rust source line 254
///

// Rust source line 255
/// Default: true

// Rust source line 435
// On windows, executable files cannot be overwritten while they are

// Rust source line 436
// running, so we must wait to overwrite the application until quitting

// Rust source line 437
// or restarting. When quitting the app, we spawn the auto update helper

// Rust source line 438
// to finish the auto update process after Zed exits. When restarting

// Rust source line 439
// the app after an update, we use `set_restart_path` to run the auto

// Rust source line 440
// update helper instead of the app, so that it can overwrite the app

// Rust source line 441
// and then spawn the new binary.

// Rust source line 452
// A download or check that was in flight when the machine went to sleep

// Rust source line 453
// is almost certainly riding a TCP connection that silently died during

// Rust source line 454
// suspend, so it would otherwise appear to stall indefinitely.

// Rust source line 475
// Only network phases can be safely restarted. `Installing` is a local

// Rust source line 476
// operation (mounting a dmg, rsync, etc.) that must not be interrupted.

// Rust source line 550
// Be quiet if the check was automated (e.g. when offline)

// Rust source line 596
// If you are packaging Zed and need to override the place it downloads SSH remotes from,

// Rust source line 597
// you can override this function. You should also update get_remote_server_release_url to return

// Rust source line 598
// Ok(None).

// Rust source line 964
// For non-nightly releases, ignore build and pre-release fields as they're not provided by our endpoints right now.

// Rust source line 1112
// Only report when the whole-number percentage changes to avoid notifying the UI on every chunk.

// Rust source line 1238
// Await the unmount (even if rsync failed) so that the installer temp dir

// Rust source line 1239
// can be deleted once this function returns.

// Rust source line 1253
/// Removes stale installer dirs from the system temp dir. Older Zed versions

// Rust source line 1254
/// leaked one per update by deleting the dir while the downloaded disk image

// Rust source line 1255
/// was still mounted inside it, which made the deletion fail silently.

// Rust source line 1276
// Leave recent dirs alone, as they may belong to an update currently

// Rust source line 1277
// in progress in another Zed instance.

// Rust source line 1305
// keep in sync with crates/auto_update_helper/src/updater.rs

// Rust source line 1324
// We return the path to the update helper program, because it will

// Rust source line 1325
// perform the final steps of the update process, copying the new binary,

// Rust source line 1326
// deleting the old one, and launching the new binary.

// Rust source line 1343
// The installer will create a flag file after it finishes updating
