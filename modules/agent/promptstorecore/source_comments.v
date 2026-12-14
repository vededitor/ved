// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger for the pinned source.
module promptstorecore

/// Init starts loading the PromptStore in the background and assigns
/// a shared future to a global.
/// Built-in prompts that have default content and can be customized by users.
/// Returns the default content for this built-in prompt.
// Fail-open: skip records that can't be decoded (e.g. from a different branch)
// rather than failing the entire prompt store initialization.
// Insert all the built-in prompts that were not customized by the user
// 1GB
// Metadata and bodies (possibly v1 of both as well)
/// Deprecated: Legacy V1 prompt ID format, used only for migrating data from old databases. Use `PromptId` instead.
/// Deprecated: Legacy V1 prompt metadata format, used only for migrating data from old databases. Use `PromptMetadata` instead.
/// Wraps a shared future to a prompt store so it can be assigned as a context global.
