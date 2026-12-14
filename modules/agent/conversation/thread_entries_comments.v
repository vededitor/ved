// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// Exact source comments retained with their pinned source locations.

// thread_view.rs:7659
// // Drop shadows render as a dark halo on transparent windows.

// thread_view.rs:7876
// // A canceled tool call that produced visible output is still worth

// thread_view.rs:7877
// // showing, but one that was canceled before producing anything just

// thread_view.rs:7878
// // renders as a useless "Canceled" card — hide those entirely.

// thread_view.rs:8251
// /// A turn ends when no further assistant output (message or tool call)

// thread_view.rs:8252
// /// follows before the next user message, and it's finalized once a user

// thread_view.rs:8253
// /// message follows it.

// thread_view.rs:8298
// // Not `Some(entry_ix)` for turn ends: a turn that only has thoughts would copy nothing

// thread_view.rs:8299
// // but still show the copied state. The search stops at `entry_ix` when it has text.

// thread_view.rs:8478
// // The local slash commands the message editor should currently expose.

// thread_view.rs:8479
// // Kept in sync with the availability of the corresponding actions via

// thread_view.rs:8480
// // `sync_local_commands`.

// thread_view.rs:8492
// // Pushes the current set of available local commands to the message

// thread_view.rs:8493
// // editor so they appear in its slash-command popup.

// thread_view.rs:8523
// // Scroll to the provided user message, or fall back to the most recent one.

// thread_view.rs:8524
// // (Fallback: if no user message exists, scroll to the bottom.)

// thread_view.rs:8688
// /// Hides the thread search bar, clears its highlights, and returns focus to

// thread_view.rs:8689
// /// the message editor. Returns `true` if the search bar was visible.

// thread_view.rs:8722
// // Avoid re-entering `ThreadView` when search navigation is forwarded

// thread_view.rs:8723
// // from a `ThreadView` action handler.

// thread_view.rs:8760
// // Re-focus an open bar unless it already owns focus.

// thread_view.rs:8822
// /// Ensures the list item count includes (or excludes) an extra item for the generating indicator

// thread_view.rs:9356
// // The RFD allows messages naming a session this conversation never learned about.

// thread_view.rs:9423
// /// Opens the other participant of the session message at `entry_ix`, at its view of the

// thread_view.rs:9424
// /// message when the two views are linked.

// thread_view.rs:9458
// /// How this conversation names another of its sessions, or `None` when it has no thread

// thread_view.rs:9459
// /// for that session.

// thread_view.rs:9465
// // Read the thread through the conversation rather than its view: an expanded subagent

// thread_view.rs:9466
// // card renders the subagent's entries while the parent's view is being updated.

// thread_view.rs:9484
// // The label's markdown source is a fenced code block (```\n...\n```);

// thread_view.rs:9485
// // strip the fences so the copy button yields just the command text.

// thread_view.rs:9498
// // Soft-wrap the command instead of horizontally scrolling it: the card is

// thread_view.rs:9499
// // narrow, and in scroll mode a long command wraps anyway but its wrapped

// thread_view.rs:9500
// // lines don't pick up the code block's left padding. Wrap mode lays the

// thread_view.rs:9501
// // text out as a normal block inside the padded content box, so every

// thread_view.rs:9502
// // line (wrapped or not) is padded consistently.

// thread_view.rs:9517
// // Suppress the code block's built-in copy button so we don't stack two

// thread_view.rs:9518
// // copy buttons on top of each other; the outer button below is the one

// thread_view.rs:9519
// // we want, because it copies the unfenced command text.

// thread_view.rs:9767
// // (title, detail line, docs section slug)

// thread_view.rs:9776
// // The grant only exists because an earlier command failed to

// thread_view.rs:9777
// // create a sandbox; surface that same explanation here.

// thread_view.rs:9802
// /// Find the first terminal tool call in the thread whose sandbox couldn't be

// thread_view.rs:9803
// /// created, so a later "disabled for this thread" warning can reuse the same

// thread_view.rs:9804
// /// explanation of *why* the sandbox failed.

// thread_view.rs:9844
// // Give every tool-call subtree a unique element-id prefix derived from

// thread_view.rs:9845
// // the globally-unique tool call id and the layout. This single wrapper

// thread_view.rs:9846
// // is what keeps all the `entry_ix`-keyed element ids inside the card

// thread_view.rs:9847
// // collision-free, even when the same tool call is rendered in multiple

// thread_view.rs:9848
// // places at once (inline list + floating awaiting-permission row) or

// thread_view.rs:9849
// // when subagent entries are inlined into the parent view's element tree.

// thread_view.rs:10460
// /// A small "Learn more" link to the sandboxing docs, deep-linked to

// thread_view.rs:10461
// /// `section` when provided. Shared by the sandbox warning and the two

// thread_view.rs:10462
// /// sandbox approval prompts so the user can always reach an explanation of

// thread_view.rs:10463
// /// what they're being asked about.

// thread_view.rs:10533
// // Align text with the allow/deny button icons below,

// thread_view.rs:10534
// // which sit at p_1 (container) + Base04 (button) ≈ px_2.

// thread_view.rs:10625
// // Sort by the path that is actually granted (the resolved canonical

// thread_view.rs:10626
// // when present, else the requested path).

// thread_view.rs:10725
// // The command stays in the tool-call title above; here we show what the

// thread_view.rs:10726
// // command is asking for (paths / domains) and the agent's reason.

// thread_view.rs:10755
// /// Scan the hosts and paths in a sandbox escalation request for surprising

// thread_view.rs:10756
// /// Unicode characters (homoglyphs, invisible characters, bidi overrides).

// thread_view.rs:10757
// /// Returns, for each offending value, the display string shown to the user

// thread_view.rs:10758
// /// and the distinct suspicious characters it contains. Hosts are decoded from

// thread_view.rs:10759
// /// Punycode first, so the display string is the Unicode form the user should

// thread_view.rs:10760
// /// scrutinize. Empty when nothing is surprising.

// thread_view.rs:10772
// // Scan both the requested path and the resolved target (when they

// thread_view.rs:10773
// // differ), so a confusable in either the shown request or the real

// thread_view.rs:10774
// // grant destination is surfaced.

// thread_view.rs:10790
// /// Whether the surprising-Unicode warning is enabled in settings (on by

// thread_view.rs:10791
// /// default). When off, prompts neither show the banner nor gate their allow

// thread_view.rs:10792
// /// buttons on it.

// thread_view.rs:10799
// /// Whether this tool call's sandbox escalation shows surprising Unicode that

// thread_view.rs:10800
// /// the user hasn't acknowledged yet. While true, the prompt's allow buttons

// thread_view.rs:10801
// /// stay disabled so the user can't grant access to a lookalike target

// thread_view.rs:10802
// /// without first ticking the acknowledgement checkbox.

// thread_view.rs:10819
// /// Red banner warning that a requested domain or path contains surprising

// thread_view.rs:10820
// /// Unicode characters, with a checkbox the user must tick to unlock the

// thread_view.rs:10821
// /// allow buttons. See [`Self::sandbox_confusables_block_allow`].

// thread_view.rs:10927
// // The command itself is shown in the tool-call header (a collapsible

// thread_view.rs:10928
// // command), so here we only explain *why* the sandbox couldn't be

// thread_view.rs:10929
// // created — the user needs both to decide whether to run unsandboxed.

// thread_view.rs:10971
// // The path that is actually granted is the resolved canonical target.

// thread_view.rs:10972
// // When the request went through a symlink to a *different* target, both

// thread_view.rs:10973
// // paths are shown, each explicitly captioned, so it's unmistakable which

// thread_view.rs:10974
// // string was requested and which location write access is really granted

// thread_view.rs:10975
// // to.

// thread_view.rs:10978
// // A genuine symlink/junction redirect is just a plain inequality between

// thread_view.rs:10979
// // the request and its resolved canonical.

// thread_view.rs:11017
// // Not a genuine redirect: show what the user asked for (e.g.

// thread_view.rs:11018
// // the `C:\...` path), not the internal Linux canonical.

// thread_view.rs:11032
// // When true, the "allow" choices are disabled (e.g. an unacknowledged

// thread_view.rs:11033
// // surprising-Unicode warning is showing). "Deny"/"Retry" stay enabled.

// thread_view.rs:11385
// // Granularity choices: "Always for terminal", "Only this time"

// thread_view.rs:11503
// // The sandbox-fallback prompt offers a "Retry" option

// thread_view.rs:11504
// // that re-attempts creating the sandbox; it isn't an

// thread_view.rs:11505
// // allow/deny choice, so give it its own icon and no

// thread_view.rs:11506
// // keybinding.

// thread_view.rs:11551
// // An "allow" choice is disabled while a surprising-Unicode

// thread_view.rs:11552
// // warning is unacknowledged; "deny"/"retry" stay enabled.

// thread_view.rs:11755
// // Concentric border radius

// thread_view.rs:11868
// // ACP numbers lines from 1; editor rows start at 0.

// thread_view.rs:12040
// // The reference is display-only, so a session this conversation has no thread for

// thread_view.rs:12041
// // is shown rather than loaded.

// thread_view.rs:12161
// // Split off an optional `#L<line>` fragment so the path still resolves.

// thread_view.rs:12806
// /// Returns whether the card is expanded afterwards.

// thread_view.rs:12883
// // Include the card id so the same subagent session

// thread_view.rs:12884
// // rendered in multiple parent cards gets distinct element

// thread_view.rs:12885
// // ids for its inlined entries (avoids duplicate a11y ids).
