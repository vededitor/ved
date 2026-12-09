// SPDX-License-Identifier: Apache-2.0
// Original production comment ledger. Source lines refer to crates/gpui_linux/src/linux/power.rs.
module linuxpower

// Source line 9
// The UPower namespace replaced net.hadess in v0.20; prefer it while retaining

// Source line 10
// compatibility with older daemons.

// Source line 11
// https://upower.pages.freedesktop.org/power-profiles-daemon/gdbus-org.freedesktop.UPower.PowerProfiles.html

// Source line 12
// https://gitlab.freedesktop.org/upower/power-profiles-daemon/-/releases/0.20

// Source line 62
// Subscribe before reading, and bypass property caches so service loss

// Source line 63
// cannot leave us reporting the previous owner's profile.
