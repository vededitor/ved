module featureflagstore

// Original production comment inventory.
/// Submits a [`FeatureFlagDescriptor`] for this flag so it shows up in the
/// configuration UI and in `FeatureFlagStore::known_flags()`.
// Touch the global so anything observing `FeatureFlagStore` re-runs
/// Whether feature flag overrides from settings should be honored.
///
/// Overrides are a staff-only affordance, so non-staff users in release
/// builds can't flip flags through `settings.json` or the settings UI.
/// Debug builds are always treated as staff, and `ZED_DISABLE_STAFF`
/// forces the user to be treated as non-staff for testing.
/// The user's override key for this flag, read directly from
/// [`FeatureFlagsSettings`].
/// Applies an override by writing to `settings.json`. The store's own
/// `overrides` field will be updated when the settings-store observer
/// fires. Pass the [`FeatureFlagValue::override_key`] of the variant
/// you want forced.
/// Removes any override for the given flag from `settings.json`. Leaves
/// an empty `"feature_flags"` object rather than removing the key
/// entirely so the user can see it's still a meaningful settings surface.
/// The resolved value of the flag for the current user, taking overrides,
/// `enabled_for_all`, staff rules, and server flags into account in that
/// order of precedence. Overrides are read directly from
/// [`FeatureFlagsSettings`].
// `enabled_for_all` always wins, including over user overrides.
// Only apply overrides when they are specifically enabled.
// Staff default: resolve to the enabled variant.
// Server-delivered flag.
/// Whether the flag resolves to its "on" value. Best for presence-style
/// flags. For enum flags with meaningful non-default variants, prefer
/// [`crate::FeatureFlagAppExt::flag_value`].
/// Mirrors the resolution order of [`Self::try_flag_value`], but falls
/// back to the [`Default`] variant when no rule applies so the UI always
/// shows *something* selected — matching what
/// [`crate::FeatureFlagAppExt::flag_value`] would return.
// Only apply overrides when they are specifically enabled.
/// Whether this flag is forced on by `enabled_for_all` and therefore not
/// user-overridable. The UI uses this to render the row as disabled.
/// Fallback used when the store isn't installed as a global yet (e.g. very
/// early in startup). Matches the pre-existing default behavior.
