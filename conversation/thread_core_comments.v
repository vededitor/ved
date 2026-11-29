// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

// Verbatim source-comment ledger for this translated production range.

// thread_view.rs:1391
// /// Schedule a throttled save of the thread state (draft prompt, scroll position, etc.).

// thread_view.rs:1392
// /// Multiple calls within `SERIALIZATION_THROTTLE_TIME` are coalesced into a single save.

// thread_view.rs:1414
// // The three skill-watcher trigger points all live here:

// thread_view.rs:1415
// // - `Focus` fires when the user clicks into the input box.

// thread_view.rs:1416
// // - `SlashAutocompleteOpened` fires when the completion

// thread_view.rs:1417
// //   provider is asked for slash commands.

// thread_view.rs:1418
// // - `Send` fires when the user submits the conversation.

// thread_view.rs:1419
// // All three triggers are idempotent; firing the same one

// thread_view.rs:1420
// // repeatedly is a no-op once a scan or watch is active.

// thread_view.rs:1474
// // Shown after positive feedback, replacing the inline button state.

// thread_view.rs:1504
// /// Resolves the message editor's contents into content blocks. For profiles

// thread_view.rs:1505
// /// that do not enable any tools, directory mentions are expanded to inline

// thread_view.rs:1506
// /// file contents since the agent can't read files on its own.

// thread_view.rs:1572
// /// Returns the currently active editor, either for a message that is being

// thread_view.rs:1573
// /// edited or the editor for a new message.

// thread_view.rs:1604
// // events

// thread_view.rs:1728
// // turns

// thread_view.rs:1731
// // A previous response may have settled while the new prompt's contents were loading.

// thread_view.rs:1782
// // Unknown activity neither ends the current turn nor starts a new one.

// thread_view.rs:1923
// // The editor is not a lossless ACP round trip. Keep the original until explicit discard.

// thread_view.rs:2213
// // sending

// thread_view.rs:2270
// // Does the agent have a specific logout command? Prefer that in case they need to reset internal state.

// thread_view.rs:2301
// // A built-in command (e.g. `/compact`): run the bare command without

// thread_view.rs:2302
// // echoing it as a user message, and queue any trailing text the user

// thread_view.rs:2303
// // typed so it isn't silently dropped.

// thread_view.rs:2316
// /// Sends a bare `/command` turn and queues everything the user typed after

// thread_view.rs:2317
// /// it as a follow-up message. The queued remainder auto-processes when the

// thread_view.rs:2318
// /// command turn stops, so e.g. `/compact do X` compacts and then runs `do X`

// thread_view.rs:2319
// /// rather than discarding it.

// thread_view.rs:2327
// // Resolve the editor contents before clearing it: the resolve task

// thread_view.rs:2328
// // reads the editor lazily, so clearing first would wipe the contents.

// thread_view.rs:2343
// // Strip the leading `/command` from the first text block; whatever

// thread_view.rs:2344
// // remains (including any later mention blocks) becomes the queued

// thread_view.rs:2345
// // follow-up message.

// thread_view.rs:2360
// // Queue the remainder first, then start the command turn; the

// thread_view.rs:2361
// // queue auto-processes when the command turn stops.

// thread_view.rs:2388
// // Sending a message is active engagement: un-freeze the queue if it

// thread_view.rs:2389
// // was paused by a manual stop.

// thread_view.rs:2565
// // Cancellation can return control to the UI before this response settles.

// thread_view.rs:2873
// // Check if there are any edits from prompts before the one being regenerated.

// thread_view.rs:2874
// //

// thread_view.rs:2875
// // If there are, we keep/accept them since we're not regenerating the prompt that created them.

// thread_view.rs:2876
// //

// thread_view.rs:2877
// // If editing the prompt that generated the edits, they are auto-rejected

// thread_view.rs:2878
// // through the `rewind` function in the `acp_thread`.

// thread_view.rs:2879
// //

// thread_view.rs:2880
// // Subagent edits never show up as diffs in the parent thread's entries (they

// thread_view.rs:2881
// // are only forwarded to the parent's action log), so treat any earlier

// thread_view.rs:2882
// // subagent tool call as potentially having edits. Keeping all edits is a

// thread_view.rs:2883
// // no-op when the subagent didn't make any.

// thread_view.rs:2906
// // Rewind can outlive a source update that replaces the editor with a fallback.

// thread_view.rs:2925
// // message queueing

// thread_view.rs:2967
// // The ID must be allocated up front so the editor event subscription

// thread_view.rs:2968
// // can capture it before the entry (which owns the subscription) exists.

// thread_view.rs:3099
// // By default queued messages wait for the turn to fully complete.

// thread_view.rs:3100
// // Only a "steering" front message ends the turn at the next boundary.

// thread_view.rs:3170
// /// The shared "actually send this entry" path, used by fast-track,

// thread_view.rs:3171
// /// auto-processing on Stopped, and "Send Now". The entry must already have

// thread_view.rs:3172
// /// been removed from the queue.

// thread_view.rs:3191
// // A queued message can itself be a built-in command (e.g. the user typed

// thread_view.rs:3192
// // `/compact` while a turn was generating). Detect that so we run it as a

// thread_view.rs:3193
// // command turn without echoing it as a user message, matching the

// thread_view.rs:3194
// // non-queued path.

// thread_view.rs:3321
// // editor methods

// thread_view.rs:3378
// // BufferEdited has no origin; equal text can still be an explicit user rename.

// thread_view.rs:3398
// /// Renames the thread, mirroring the editor text and persisting the new

// thread_view.rs:3399
// /// title. Used by callers outside of the title editor (e.g. the sidebar's

// thread_view.rs:3400
// /// inline rename) so that they go through the same persistence path as

// thread_view.rs:3401
// /// the in-thread title editor.

// thread_view.rs:3487
// /// Whether the currently pending permission prompt is blocked by an

// thread_view.rs:3488
// /// unacknowledged surprising-Unicode warning, so the keyboard allow

// thread_view.rs:3489
// /// shortcuts must be ignored (mirroring the disabled allow buttons).

// thread_view.rs:3876
// // edits

// thread_view.rs:3940
// // thread stuff
