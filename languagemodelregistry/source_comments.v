// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelregistry

// Production commentary retained from the pinned source.
/// Function type for checking if a built-in provider should be hidden.
/// Returns Some(extension_id) if the provider should be hidden when that extension is installed.
/// True if the user has *NO* default model configured in settings
/// This model is automatically configured by a user's environment after
/// authenticating all providers. It's only used when `default_model` is not set.
/// Set of installed extension IDs that provide language models.
/// Used to determine which built-in providers should be hidden.
/// Function to check if a built-in provider should be hidden by an extension.
/// Parse string identifiers like `provider_id/model_id` into a `SelectedModel`
/// Whether `other` is the same model from the same provider, regardless
/// of changes to its capabilities.
/// Emitted when provider visibility changes due to extension install/uninstall.
/// Installs a registry whose only provider is a fake, with its model as
/// the default, and returns the fake.
/// Returns providers, filtering out hidden built-in providers.
/// Sets the function used to check if a built-in provider should be hidden.
/// Called when an extension is installed/loaded.
/// If the extension provides language models, track it so we can hide the corresponding built-in.
/// Called when an extension is uninstalled/unloaded.
/// Sync the set of installed LLM extension IDs.
/// Returns true if a provider should be hidden from the UI.
/// Built-in providers are hidden when their corresponding extension is installed.
/// Returns `true` if at least one provider that is authenticated.
/// The registered provider that serves `model`.
///
/// # Errors
///
/// Returns [`LanguageModelCompletionError::ModelUnavailable`] when no
/// provider is registered under the model's provider id.
/// Selects and sets the inline alternatives for language models based on
/// provider name and id.
// If the fallback model was already set or we don't want to use it, do nothing
/// Returns the configured compaction model without falling back through
/// `default_fast_model`/`default_model`. Callers that want a fallback to
/// the thread's primary model should handle `None` themselves.
/// The models to use for inline assists. Returns the union of the active
/// model and all inline alternatives. When there are multiple models, the
/// user will be able to cycle through results.
// Since we're authenticating these providers in the
// background for the purposes of populating the
// language selector, we don't care about providers
// where the credentials are not found.
// Not logging connection refused errors as they are mostly from LM Studio's noisy auth failures.
// LM Studio only has one auth method (endpoint call) which fails for users who haven't enabled it.
// TODO: Better manage LM Studio auth logic to avoid these noisy failures.
// Some providers have noisy failure states that we
// don't want to spam the logs with every time the
// language model selector is initialized.
//
// Ideally these should have more clear failure modes
// that we know are safe to ignore here, like what we do
// with `CredentialsNotFound` above.
// LM Studio and Ollama both make fetch requests to the local APIs to determine if they are "authenticated".
//
// These fail noisily, so we don't log them.
// Copilot Chat returns an error if Copilot is not enabled, so we don't log those errors.
