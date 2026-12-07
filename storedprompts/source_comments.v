// SPDX-License-Identifier: GPL-3.0-or-later
module storedprompts

// Pinned production comment inventory; logic comments also accompany the port.
/// Whether any worktree has a rules_file. Provided as a field because handlebars can't do this.
// Similarly to `has_rules`, `has_skills` is a derived flag exposed
// to the handlebars template (which can't do
// `!skills.is_empty()`). These are `pub(crate)` so the only way to
// set them from outside is via `with_skills`, which keeps the two
// fields in sync.
// Hidden skills (`disable_model_invocation: true`) and any skills
// dropped to fit the catalog description budget are excluded
// upstream by `select_catalog_skills` in `agent.rs`, which already
// returns only catalog `SkillSummary` values.
// This used for opening rules files. TODO: Since it isn't related to prompt templating, this
// should be moved elsewhere.
/// Watches the filesystem for changes to prompt template overrides.
///
/// This function sets up a file watcher on the prompt templates directory. It performs
/// an initial scan of the directory and registers any existing template overrides.
/// Then it continuously monitors for changes, reloading templates as they are
/// modified or added.
///
/// If the templates directory doesn't exist initially, it waits for it to be created.
/// If the directory is removed, it restores the built-in templates and waits for the
/// directory to be recreated.
///
/// # Arguments
///
/// * `params` - A `PromptLoadingParams` struct containing the filesystem, repository path,
///   and application context.
/// * `handlebars` - An `Arc<Mutex<Handlebars>>` for registering and updating templates.
// Check if the templates directory exists and handle its status
// If it exists, log its presence and check if it's a symlink
// If it doesn't exist:
//   - Log that we're using built-in prompts
//   - Check if it's a broken symlink and log if so
//   - Set up a watcher to detect when it's created
// After the first check, set the `found_dir_once` flag
// This allows us to avoid logging when looping back around after deleting the prompt overrides directory.
// Initial scan of the prompt overrides directory
// Watch both the parent directory and the template overrides directory:
// - Monitor the parent directory to detect if the template overrides directory is deleted.
// - Monitor the template overrides directory to re-register templates when they change.
// Combine both watch streams into a single stream.
