# Release channel (rank 1000)

`releasechannel/` translates every production function in the pinned Zed source,
including both build-script configurations. `source_comments.v` preserves all
41 production comment tokens. Inline Rust tests are excluded; V regressions
exercise channel names, globals, Unicode SHA shortening, version metadata,
strict semantic-version parsing, and debug-only environment overrides.

The ui2 application owns `AppGlobals` and `ChannelCache`. Supply a
`BuildEnvironment` with the bundled RELEASE_CHANNEL contents, the optional
compile-time `ZED_RELEASE_CHANNEL`, and the runtime environment snapshot.
`ChannelCache.get` initializes once. Runtime channel overrides apply only to debug
builds. This replaces GPUI's application-global storage and Rust's lazy static;
it does not introduce a Rust UI dependency. `init` receives the resolved channel.

`load_version` consumes optional environment/build/SHA values and borrows the
package-version string. It returns an owned `Version`; invalid metadata keeps
the parsed version's prior build metadata. Invalid version/channel inputs are
reported as V errors so the application's startup policy can decide whether to
abort. Semver components preserve the upstream unsigned 64-bit range.

SHA/version getters borrow globals and explicitly clone independent results.
`short` counts Unicode scalar values, matching Rust `chars().take(7)`.
There are no missing executable source-local functions. Environment/build inputs
and ui2 app storage are the integration boundaries.
