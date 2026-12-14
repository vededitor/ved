module featureflagpage

// Source comments: crates/settings_ui/src/pages/feature_flags.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L14: Sort by flag name so the list is stable between renders even though
// L15: `inventory::iter` order depends on link order.
// L114: Clicking an already-selected option is a no-op rather than a
// L115: "deselect" — there's no valid "nothing selected" state.
