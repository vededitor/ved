// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comment ledger. Source lines refer to crates/feature_flags/src/feature_flags.rs.
module featureflags

// Source line 1
// Makes the derive macro's reference to `::feature_flags::FeatureFlagValue`

// Source line 2
// resolve when the macro is invoked inside this crate itself.

// Source line 29
/// Every possible value for this flag, in the order the UI should display them.

// Source line 32
/// A stable identifier for this variant used when persisting overrides.

// Source line 37
/// Human-readable label for use in the configuration UI.

// Source line 42
/// The variant that represents "on" — what the store resolves to when

// Source line 43
/// staff rules, `enabled_for_all`, or a server announcement apply.

// Source line 44
///

// Source line 45
/// For enum flags this is usually the same as [`Default::default`] (the

// Source line 46
/// variant marked `#[default]` in the derive). [`PresenceFlag`] overrides

// Source line 47
/// this so that `default() == Off` (the "unconfigured" state) but

// Source line 48
/// `on_variant() == On` (the "enabled" state).

// Source line 54
/// Default value type for simple on/off feature flags.

// Source line 55
///

// Source line 56
/// The fallback value is [`PresenceFlag::Off`] so that an absent / unknown

// Source line 57
/// flag reads as disabled; the `on_variant` override pins the "enabled"

// Source line 58
/// state to [`PresenceFlag::On`] so staff / server / `enabled_for_all`

// Source line 59
/// resolution still lights the flag up.

// Source line 67
/// Presence flags deref to a `bool` so call sites can use `if *flag` without

// Source line 68
/// spelling out the enum variant — or pass them anywhere a `&bool` is wanted.

// Source line 108
/// To create a feature flag, implement this trait on a trivial type and use it as

// Source line 109
/// a generic parameter when called [`FeatureFlagAppExt::has_flag`].

// Source line 110
///

// Source line 111
/// Feature flags are enabled for members of Zed staff by default. To disable this behavior

// Source line 112
/// so you can test flags being disabled, set ZED_DISABLE_STAFF=1 in your environment,

// Source line 113
/// which will force Zed to treat the current user as non-staff.

// Source line 117
/// The type of value this flag can hold. Use [`PresenceFlag`] for simple

// Source line 118
/// on/off flags.

// Source line 121
/// Returns whether this feature flag is enabled for Zed staff.

// Source line 126
/// Returns whether this feature flag is enabled for everyone.

// Source line 127
///

// Source line 128
/// This is generally done on the server, but we provide this as a way to entirely enable a feature flag client-side

// Source line 129
/// without needing to remove all of the call sites.

// Source line 134
/// Subscribes the current view to changes in the feature flag store, so

// Source line 135
/// that any mutation of flags or overrides will trigger a re-render.

// Source line 136
///

// Source line 137
/// The returned subscription is immediately detached; use [`observe_flag`]

// Source line 138
/// directly if you need to hold onto the subscription.

// Source line 146
/// Fires the callback whenever the resolved [`T::Value`] transitions.

// Source line 218
/// Whether feature flag overrides from settings are honored for the

// Source line 219
/// current user. Overrides are a staff-only affordance.
