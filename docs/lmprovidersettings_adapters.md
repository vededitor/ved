# Language-model provider settings, rank 969

The port maps all sixteen provider settings groups from the existing `languagemodelsettings` content types. Every API URL unwrap, empty model-list default, compatible-provider label, reserved-header list, Bedrock optional field, and discovery/display boolean is retained. `version` remains a preserved settings key.

`SettingsContent` is the typed settings-store boundary. `ProviderSettings[T]` retains the concrete model type for each provider; provider modules can project these records to their own settings records. `BedrockSettings` and `CloudSettings` carry their distinct payloads. Authentication variants reuse the existing content enum with the same meaning.

`HeaderResolver.resolve_custom_headers` is an explicit boundary for the missing common provider helper that expands and validates headers. `UnavailableHeaderResolver` panics only if a nonempty header map actually requires that helper; absent and empty header maps return an empty header collection without invoking it. It does not silently accept invalid or reserved headers. Tests use a recording resolver to verify provider labels and reserved-header arguments.

The source's initial settings clone is retained. Arrays, maps and strings are owning V values, borrowed through `&` when inspected and moved into the result. String keys reuse the settings-content representation of immutable Rust `Arc<str>` keys as owned V strings. UI registration remains the UI2 application's responsibility; no Rust UI dependency is introduced.

Validation covers production shared-library compilation, settings projection/defaults, compatible providers, empty-header lazy behavior, and imported ownership acceptance/rejection fixtures.
