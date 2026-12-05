// SPDX-License-Identifier: GPL-3.0-or-later
module agentuiinit

// Exact production comment corpus; comments also accompany translated logic and actions.
/// Opens `abs_path` in the workspace, moving the cursor to `point` when one
/// is given. Paths outside every worktree are only opened when a file exists
/// there, so broken agent links don't create empty buffers.
/// Toggles the menu to create new agent threads.
/// Toggles the options menu for agent settings and preferences.
/// Toggles the profile or mode selector for switching between agent profiles.
/// Cycles through available session modes.
/// Expands the message editor to full size.
/// Archives the currently selected thread.
/// Removes the currently selected thread.
/// Renames the currently selected thread.
/// Starts a chat conversation with follow-up enabled.
/// Cycles to the next inline assist suggestion.
/// Cycles to the previous inline assist suggestion.
/// Opens the active thread as a markdown file.
/// Opens the agent diff view to review changes.
/// Copies the current thread to the clipboard as JSON for debugging.
/// Loads a thread from the clipboard JSON for debugging.
/// Reruns the rules-to-skills migration.
/// Keeps the current suggestion or change.
/// Rejects the current suggestion or change.
/// Rejects all suggestions or changes.
/// Undoes the most recent reject operation, restoring the rejected changes.
/// Keeps all suggestions or changes.
/// Allow this operation only this time.
/// Allow this operation and remember the choice.
/// Reject this operation only this time.
/// Follows the agent's suggestions.
/// Resets the trial upsell notification.
/// Resets the trial end upsell notification.
/// Re-enables the fast mode warning for every provider and model.
/// Opens the "Add Context" menu in the message editor.
/// Interrupts the current generation and sends the message immediately.
/// Sends the next queued message immediately.
/// Removes the first message from the queue (the next one to be sent).
/// Edits the first message in the queue (the next one to be sent).
/// Toggles steering for the first queued message: when on, it interrupts
/// the agent at its next step instead of waiting for it to finish.
/// Clears all messages from the queue.
/// Opens the permission granularity dropdown for the current tool call.
/// Toggles thinking mode for models that support extended thinking.
/// Cycles through available thinking effort levels for the current model.
/// Toggles the thinking effort selector menu open or closed.
/// Toggles fast mode for models that support it.
/// Switches between Fast and Ultrafast when faster responses are enabled.
/// Resets a thread-only thread to your default profile, model, and model options.
/// Saves a thread-only thread's profile, model, and model options as your defaults.
/// Scroll the output by one page up.
/// Scroll the output by one page down.
/// Scroll the output up by three lines.
/// Scroll the output down by three lines.
/// Scroll the output to the top.
/// Scroll the output to the bottom.
/// Scroll the output to the previous user message.
/// Scroll the output to the next user message.
/// Toggles in-thread search over the current agent thread's contents.
/// Import agent threads from other Zed release channels (e.g. Preview, Nightly).
/// Starts a new terminal thread.
/// Shows metadata for the currently active thread.
/// Shows metadata for all threads in the sidebar.
/// Action to authorize a tool call with a specific permission option.
/// This is used by the permission granularity dropdown to authorize tool calls.
/// The tool call ID to authorize.
/// The permission option ID to use.
/// The kind of permission option (serialized as string).
/// Action to select a permission granularity option from the dropdown.
/// This updates the selected granularity without triggering authorization.
/// The tool call ID for which to select the granularity.
/// The index of the selected granularity option.
/// Action to toggle a command pattern checkbox in the permission dropdown.
/// The tool call ID for which to toggle the pattern.
/// The index of the command pattern to toggle.
/// Creates a new conversation thread, optionally based on an existing thread.
/// Creates a new external agent conversation thread.
/// The agent id to use for the conversation.
/// Content to initialize new external agent with.
/// Opens the profile management interface for configuring agent tools and settings.
/// Initializes the `agent` crate.
// Initializing the language model from the user settings messes with the eval, so we only initialize them when
// we're not running inside of the eval.
// Update command palette filter based on AI settings
// Watch for settings changes
// When settings change, update the command palette filter
// Kick off the one-time migration of non-Default Rules to global
// Skills. Test builds keep the old feature-flag deferral because
// server flags are never received in `gpui::test` contexts, avoiding
// sqlite worker activity that can race with the deterministic scheduler.
// Skills are surfaced through the settings UI now, so this command
// should never appear in the palette.
