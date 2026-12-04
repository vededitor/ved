// SPDX-License-Identifier: GPL-3.0-or-later
module callroom

// Exact source comment tokens at 1ee5d079e0c70319134f3579db345be210b808bb.
// Source line 382
// Even if we're initially connected, any future change of the status means we momentarily disconnected.

// Source line 393
// Wait for client to re-establish a connection to the server.

// Source line 427
// If we successfully joined the room, go back around the loop

// Source line 428
// waiting for future connection status changes.

// Source line 440
// The client failed to re-establish a connection to the server

// Source line 441
// or an error occurred while trying to re-join the room. Either way

// Source line 442
// we leave the room and return an error.

// Source line 651
/// Returns the most 'active' projects, defined as most people in the project

// Source line 722
// Filter ourselves out from the room's participants.

// Source line 877
// When joining a room start_room_connection gets

// Source line 878
// called but we have already played the join sound.

// Source line 879
// Dont play extra sounds over that.

// Source line 883
// Do not play join sound in large meetings

// Source line 1247
// If the user's location is in this project, it changes from UnsharedProject to SharedProject.

// Source line 1607
// When unmuting, undeafen if the user was deafened before.

// Source line 1633
// When deafening, mute the microphone if it was not already muted.

// Source line 1634
// When un-deafening, unmute the microphone, unless it was explicitly muted.

// Source line 1772
// Always open the microphone track on join, even when

// Source line 1773
// `muted_by_user` is set. Note that the microphone will still

// Source line 1774
// be muted, as it is still gated in `share_microphone` by

// Source line 1775
// `muted_by_user`. For users that have `mute_on_join` enabled,

// Source line 1776
// this moves the Bluetooth profile switch (A2DP -> HFP) (which

// Source line 1777
// can cause 1-2 seconds of audio silence on some Bluetooth

// Source line 1778
// headphones) from first unmute to channel join, where

// Source line 1779
// instability is expected.

// Source line 1796
/// Shared atomic storing the most recent input lag measurement in microseconds.

// Source line 1797
/// Written by the audio capture/transmit pipeline, read here for diagnostics.

// Source line 1799
/// Tracks whether we're currently in a muted state due to auto-mute from deafening or manual mute performed by user.
