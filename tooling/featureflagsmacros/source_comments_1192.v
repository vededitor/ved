module featureflagsmacros

// Original source prose, retained for translation review (rank 1192).
// crates/feature_flags_macros/src/feature_flags_macros.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L6: Derives [`feature_flags::FeatureFlagValue`] for a unit-only enum.
// L7:
// L8: Exactly one variant must be marked with `#[default]`. The default variant
// L9: is the one returned when the feature flag is announced by the server,
// L10: enabled for all users, or enabled by the staff rule — it's the "on"
// L11: value, and also the fallback for `from_wire`.
// L12:
// L13: The generated impl derives:
// L14:
// L15: * `all_variants` — every variant, in source order.
// L16: * `override_key` — the variant name, lower-cased with dashes between
// L17:   PascalCase word boundaries (e.g. `NewWorktree` → `"new-worktree"`).
// L18: * `label` — the variant name with PascalCase boundaries expanded to
// L19:   spaces (e.g. `NewWorktree` → `"New Worktree"`).
// L20: * `from_wire` — always returns the default variant, since today the
// L21:   server wire format is just presence and does not carry a variant.
// L22:
// L23: ## Example
// L24:
// L25: ```ignore
// L26: #[derive(Clone, Copy, PartialEq, Eq, Debug, EnumFeatureFlag)]
// L27: enum Intensity {
// L28:     #[default]
// L29:     Low,
// L30:     High,
// L31: }
// L32: ```
// L33: `attributes(default)` lets users write `#[default]` on a variant even when
// L34: they're not also deriving `Default`. If `#[derive(Default)]` is present in
// L35: the same list, it reuses the same attribute — there's no conflict, because
// L36: helper attributes aren't consumed.
// L140: Converts a PascalCase identifier to lowercase kebab-case.
// L141:
// L142: `"NewWorktree"` → `"new-worktree"`, `"Low"` → `"low"`,
// L143: `"HTTPServer"` → `"httpserver"` (acronyms are not split — keep variant
// L144: names descriptive to avoid this).
// L160: Converts a PascalCase identifier to space-separated word form for display.
// L161:
// L162: `"NewWorktree"` → `"New Worktree"`, `"Low"` → `"Low"`.
