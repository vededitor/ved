# Language-model provider settings, rank 969

The port maps all sixteen provider settings groups from the existing `languagemodelsettings` content types. Every API URL unwrap, empty model-list default, compatible-provider label, reserved-header list, Bedrock optional field, and discovery/display boolean is retained. `version` remains a preserved settings key.

`SettingsContent` is the typed settings-store boundary. `ProviderSettings[T]` retains the concrete model type for each provider; provider modules can project these records to their own settings records. `BedrockSettings` and `CloudSettings` carry their distinct payloads. Authentication variants reuse the existing content enum with the same meaning.

Pass `ProviderHeaderResolver` to `from_settings` to validate custom headers at load time. It follows `crates/language_models/src/provider.rs` at the same revision as the settings file. It compares common and provider-specific reserved names case-insensitively, skips malformed names and values, lowercases accepted names and retains literal values. Warnings go to stderr without header values. The V map holds one value per normalized name, so the last visited entry wins for case variants.

The `HeaderResolver` interface still supports injected resolvers. Absent and empty header maps bypass resolution. Tests use `UnavailableHeaderResolver` to catch unexpected calls and a recording resolver to check labels and reserved names.

The source's initial settings clone is retained. Arrays, maps and strings are owning V values, borrowed through `&` when inspected and moved into the result. String keys reuse the settings-content representation of immutable Rust `Arc<str>` keys as owned V strings. UI registration remains the UI2 application's responsibility; no Rust UI dependency is introduced.

Validation covers the combined 20-module example, settings projection/defaults, compatible providers, empty-header lazy behavior, and imported ownership acceptance/rejection fixtures.
