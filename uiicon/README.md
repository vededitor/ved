# Icon component ownership port

This module translates all 28 production functions and all 33 production
comments in rank 851, `crates/ui/src/components/icon.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

Icon sources use strong and weak `sync.arc` handles. Builders and render calls
consume their icon, while cloning retains the same source allocation. `AnyIcon`
preserves the host animation through mapping and rendering. The current V C
backend incorrectly cleans up direct partial moves from an aggregate containing
multiple owners; wrapper conversion explicitly retains the two shared resources
and drops the consumed wrapper before returning or invoking the mapping. Source
identity and strong counts are preserved, without changing the compiler.

The missing icons crate supplies `Catalog`: all identities, asset paths, display
names, and preview enumeration. `IconName` stays a copyable numeric identity.
`Theme` and `Metrics` carry the live palette, rem size, and dynamic spacing.
Native SVG, raster, and animation rendering receive complete typed render
commands. Raster commands intentionally omit SVG transformations, rotation, and
group-hover color, matching the Rust early-return branch. An unconnected image
asset loader returns an explicit error; external-image preloading immediately
drops its waiter while the host cache owns the actual fetch.

Behavior checks cover size/density calculations, provider mapping and catalog
errors, SVG/raster branches, source sharing and expiry, animation mapping and
release, indicator geometry, full preview enumeration, and preload waiter
release. Imported ownership fixtures reject reusing a consumed builder and
exercise independent cloned owners through final destruction.
