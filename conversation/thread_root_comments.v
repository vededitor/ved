// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// Verbatim source-comment ledger for the constructor, helpers and root renderer.

// thread_view.rs:64
// /// How a parent's view names a subagent. An ACP parent's own title for the subagent

// thread_view.rs:65
// /// describes it in that view, so it wins over the subagent's title for itself.

// thread_view.rs:74
// /// Most agents echo an accepted prompt almost immediately, so the in-flight status row

// thread_view.rs:75
// /// only appears for submissions that stay unsettled long enough to be worth reporting.

// thread_view.rs:331
// /// `cat -n`-style numbered code block, already stripped of its line-number

// thread_view.rs:332
// /// prefixes and ready to render. Line numbers are guaranteed to be contiguous

// thread_view.rs:333
// /// starting at `first_number`, so we only store the first number and the line

// thread_view.rs:334
// /// count rather than allocating a per-line `Vec`.

// thread_view.rs:362
// /// Walks `code` exactly once: for each line it validates and strips the

// thread_view.rs:363
// /// `NNN\t` prefix, then pushes the line's content into the accumulating

// thread_view.rs:364
// /// code buffer (with `\n` between lines, no trailing newline). Verifies that

// thread_view.rs:365
// /// the line numbers form a contiguous, increasing sequence.

// thread_view.rs:456
// // Line numbers are contiguous (verified during parsing), so the largest

// thread_view.rs:457
// // line number is `first_number + line_count - 1`. Sizing the gutter to

// thread_view.rs:458
// // that number's digit count means every rendered line contributes exactly

// thread_view.rs:459
// // `gutter_width` bytes to the gutter, plus a newline between adjacent

// thread_view.rs:460
// // lines.

// thread_view.rs:472
// // Writes to a `String` are infallible, so the `Result` can be ignored.

// thread_view.rs:485
// // Share `code` between syntax highlighting, the rendered `StyledText`, and

// thread_view.rs:486
// // the copy button via a single `SharedString` (cheap `Arc` clones) instead

// thread_view.rs:487
// // of cloning the underlying `String`.

// thread_view.rs:502
// // `overflow_x_scroll` only actually scrolls when the container is laid out

// thread_view.rs:503
// // as a flex container: in GPUI the default `Display` is `Block`, and a

// thread_view.rs:504
// // block-level child fills its parent's content width instead of overflowing

// thread_view.rs:505
// // it, so there is nothing for the scroll viewport to scroll. Using `flex()`

// thread_view.rs:506
// // on the scroll wrapper plus `flex_none()` on the inner item lets the inner

// thread_view.rs:507
// // item take its natural width (the unwrapped code), which is what overflows.

// thread_view.rs:508
// // `restrict_scroll_to_axis` then keeps vertical wheel events flowing through

// thread_view.rs:509
// // to the outer thread scroller. This mirrors the standard markdown

// thread_view.rs:510
// // code-block path in `crates/markdown/src/markdown.rs`.

// thread_view.rs:682
// /// Tracks the user's permission dropdown selection state for a specific request.

// thread_view.rs:683
// ///

// thread_view.rs:684
// /// Default (no entry in the map) means the last dropdown choice is selected,

// thread_view.rs:685
// /// which is typically "Only this time".

// thread_view.rs:688
// /// A specific choice from the dropdown (e.g., "Always for terminal", "Only this time").

// thread_view.rs:689
// /// The index corresponds to the position in the `choices` list from `PermissionOptions`.

// thread_view.rs:691
// /// "Select options…" mode where individual command patterns can be toggled.

// thread_view.rs:692
// /// Contains the indices of checked patterns in the `patterns` list.

// thread_view.rs:693
// /// Only the pattern the user clicked is checked when this mode is first activated;

// thread_view.rs:694
// /// the user must explicitly check any additional patterns.

// thread_view.rs:699
// /// Returns the choice index if a specific dropdown choice is selected,

// thread_view.rs:700
// /// or `None` if in per-command pattern mode.

// thread_view.rs:765
// /// Sandbox escalation prompts whose "surprising Unicode" warning the user

// thread_view.rs:766
// /// has explicitly acknowledged. Until a prompt's tool call is in this set,

// thread_view.rs:767
// /// its allow buttons stay disabled. See [`Self::sandbox_confusable_findings`].

// thread_view.rs:797
// /// Cache + worktree snapshot for resolving paths in markdown code spans.

// thread_view.rs:798
// /// Cloned from the parent `ConversationView` so the cache is shared and the

// thread_view.rs:799
// /// snapshot stays in sync via the parent's project-event subscription.

// thread_view.rs:809
// /// Issues the user has explicitly dismissed. Each entry is matched against

// thread_view.rs:810
// /// emitted issues by full equality; when an issue no longer appears in the

// thread_view.rs:811
// /// latest replacement list (because the underlying file was fixed/removed), it's

// thread_view.rs:812
// /// dropped from this set so a future regression of the same kind would

// thread_view.rs:813
// /// re-show.

// thread_view.rs:851
// /// Below a finalized assistant message.

// thread_view.rs:856
// /// Below the last entry when it isn't an assistant message.

// thread_view.rs:860
// /// How a tool call is rendered relative to its surroundings.

// thread_view.rs:861
// ///

// thread_view.rs:862
// /// `Standalone` draws its own border/margin/location header. `Embedded` is

// thread_view.rs:863
// /// hosted by a container that provides its own framing (e.g. the subagent

// thread_view.rs:864
// /// card). `Floating` is like `Embedded`, but used for the floating

// thread_view.rs:865
// /// awaiting-permission row above the message editor: the tool call's content

// thread_view.rs:866
// /// is height-capped and scrollable so the row can never grow to consume the

// thread_view.rs:867
// /// entire panel and squeeze the conversation list out of view.

// thread_view.rs:876
// /// Stable discriminant used to disambiguate element ids when the same tool

// thread_view.rs:877
// /// call is rendered in more than one layout at once (e.g. inline in the

// thread_view.rs:878
// /// list *and* in the floating awaiting-permission row).

// thread_view.rs:1059
// // Request-owned controls change row height without changing the tool snapshot.

// thread_view.rs:1102
// // SECURITY: Be explicit about not auto submitting prompt from external source.

// thread_view.rs:1186
// // If this thread is backed by a NativeAgent, listen for skill loading

// thread_view.rs:1187
// // issues so we can surface them as banners. The agent emits a single

// thread_view.rs:1188
// // replacement-style event per project refresh, so we overwrite our

// thread_view.rs:1189
// // local list rather than appending — this also clears stale issues

// thread_view.rs:1190
// // once a user resolves them.

// thread_view.rs:1204
// // Drop dismissals for issues that no longer appear in the emitted

// thread_view.rs:1205
// // list — the underlying file must have been fixed or removed, so a

// thread_view.rs:1206
// // future regression should re-show.

// thread_view.rs:1210
// // Show only issues that haven't been dismissed.

// thread_view.rs:1221
// // A "no model selected" error is stale as soon as the thread has a

// thread_view.rs:1222
// // usable model

// thread_view.rs:1239
// // The thread-only indicator follows the thread's mark.

// thread_view.rs:1276
// // Submissions that were already in flight when this view was built have had

// thread_view.rs:1277
// // time to settle, so they are shown without a reveal delay.

// thread_view.rs:1369
// // N.B. We must defer because the scroll handler is called while the

// thread_view.rs:1370
// // ListState's RefCell is mutably borrowed. Reading logical_scroll_top()

// thread_view.rs:1371
// // directly would panic from a double borrow.

// thread_view.rs:14142
// // Keep the message editor's local slash commands in sync with the

// thread_view.rs:14143
// // current availability of feedback/sharing, which can change between

// thread_view.rs:14144
// // renders (settings, connection state, feature flags).

// thread_view.rs:14179
// // Esc can arrive as `editor::Cancel` from the query editor.

// thread_view.rs:14664
// // Percent escapes in bare paths are ambiguous: prefer the decoded

// thread_view.rs:14665
// // interpretation, falling back to the literal one (e.g. a file

// thread_view.rs:14666
// // actually named `a%20b.rs`) only when the decoded path doesn't

// thread_view.rs:14667
// // resolve in the project but the literal one does.

// thread_view.rs:14769
// /// The first markdown heading, used as the collapsed summary of a markdown plan.

// thread_view.rs:14853
// /// Returns the name of the leading built-in (native-category) slash command —

// thread_view.rs:14854
// /// e.g. `compact` for `/compact` or `/compact summarize the API work` — whether

// thread_view.rs:14855
// /// or not the user typed any trailing text after it. Built-in commands ignore

// thread_view.rs:14856
// /// trailing arguments, so the caller sends the bare command and queues any

// thread_view.rs:14857
// /// remainder rather than discarding it. Commands from MCP servers and ACP

// thread_view.rs:14858
// /// agents are excluded: their trailing text is a real argument the agent

// thread_view.rs:14859
// /// consumes.

// thread_view.rs:14860
// ///

// thread_view.rs:14861
// /// Native commands run a turn that produces its own thread entry, so the typed

// thread_view.rs:14862
// /// command is never echoed as a user message (see `send_command_queueing_remainder`).

// thread_view.rs:14878
// /// Removes a leading `/command_name` token from `text`, returning the trimmed

// thread_view.rs:14879
// /// remainder. Falls back to the trimmed input if the prefix isn't present.
