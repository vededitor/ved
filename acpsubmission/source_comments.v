// SPDX-License-Identifier: GPL-3.0-or-later
module acpsubmission

/// The transport response and, for ordered transports, acknowledgement of model application.
/// The shared tracker applies the outcome before acknowledging; transports must not
/// wait for that acknowledgement before producing their response.
/// The acknowledgement reports successful or failed model application.
/// Dropping it instead means application was abandoned.
/// A local receipt withdrawn by cancellation before the message was accepted.
/// Local loss of a receipt waiter does not establish that the agent rejected the message.
/// Absence means acceptance is unknown, not that insertion failed.
/// Each prompt is a request whose response ends the turn, so Zed derives
/// foreground state from its own turns.
/// The agent acknowledges each prompt when it accepts it and reports
/// foreground state separately.
/// The agent owns the session's work, such as an ACP subagent: Zed cannot
/// submit prompts, and foreground state comes only from agent reports.
// A ready receipt can race with disconnect cleanup. Retain its
// acceptance evidence without reopening the disconnected record.
/// The agent reported that it cannot currently determine foreground activity.
/// Earlier activity is no longer confirmed, but its work has not ended either.
/// Whether the current generation's work has started and not yet been confirmed
/// idle. Unlike the phase, this stays set while activity is `Unknown`.
