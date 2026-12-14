# onboardingthemepreview translation adapters

## Source and scope

`crates/onboarding/src/theme_preview.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 874). All production functions and comments are mapped in the adjacent translation JSON.

## External integration

All skeleton widths, indentation, block counts, syntax-color selection/fallback, sidebar/pane/editor hierarchy, borderless/bordered/split layouts and registry-filtered previews are implemented as typed owned GPUI adapter trees. Current f32 sin and rounding reproduce the source numeric pipeline. The pinned corner helper is algebraically evaluated for its fixed arguments to child radius 5. Hosts must draw Node descriptors and provide the theme registry map. Dynamic theme internals are represented by copied ThemeColors and the syntax color map.

## Ownership

ThemePreviewTile consumes an Arc theme and the owned style payload. Cloning an Arc adds a shared owner; render produces independently owned nodes with copied scalar colors. Explicit scalar color reconstruction at Arc projection boundaries avoids a conservative borrowed-storage diagnostic without retaining raw references or modifying the compiler. Tests assert that rendering all styles restores each supplied Arc owner count.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`: production shared build with `-ownership -gc none -no-skip-unused -W`; 3 behavior groups compiled directly from `behavior_test.v` with ownership and ran successfully; imported positive fixture ran successfully; moved-owner fixture was rejected as expected. This validates the module and typed integration contracts, not native OS attachment.
