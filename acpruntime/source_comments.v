// SPDX-License-Identifier: GPL-3.0-or-later
module acpruntime

// Complete production comment ledger for the pinned source.
// Retained API handles can keep senders alive after disconnect cleanup completes.
// Raw test drivers have no cooperative shutdown callback and retain cancel-on-drop.
// SDK close callbacks must settle foreground owners before the dispatch task exits.
// Transport failures can bypass on_close; both paths await this one shared cleanup.
