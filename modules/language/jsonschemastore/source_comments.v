// SPDX-License-Identifier: GPL-3.0-or-later
module jsonschemastore

// Production commentary retained from the pinned source.
// Runtime cache for dynamic schemas that depend on runtime state:
// - "settings": depends on installed fonts, themes, languages, LSP adapters (extensions can add these)
// - "settings/lsp/*": depends on LSP adapter initialization options
// - "debug_tasks": depends on DAP adapters (extensions can add these)
// Cache is invalidated via notify_schema_changed() when extensions or DAP registry change.
// Parse the schema type from the path:
// - "rust-analyzer/initialization_options" → initialization_options_schema
// - "rust-analyzer/settings" → settings_schema
// These are not allowed in project-specific settings but
// they're still fields required by the
// `SettingsJsonSchemaParams` struct.
// Path suffixes can be entire file names or just their extensions.
/// Swaps the placeholder [`settings::FeatureFlagsMap`] subschema produced by
/// schemars for an enriched one that lists each known flag's variants. The
/// placeholder is registered in the `settings_content` crate so the
/// `settings` crate doesn't need a reverse dependency on `feature_flags`.
