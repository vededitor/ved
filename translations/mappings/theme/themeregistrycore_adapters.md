# Theme registry (rank 869)

All 23 production functions and 42 production comment tokens from the pinned
`crates/theme/src/registry.rs` are mapped. The test-support-only registration
methods are excluded by the established source inventory. Comments are kept
beside the V declarations and in a complete source-comment ledger.

The registry preserves global lookup/default insertion, shared theme identity,
reader/writer synchronization, name sorting, removals, not-found errors, icon
family decoding, relative/absolute icon paths, default-map overrides, unique
theme IDs, and the exact pre-extension icon-cache invalidation rules. The
`file_icons` map is intentionally built from the supplied family instead of
inheriting default icons, as in Rust; only stems, suffixes and named directory
icons inherit the corresponding defaults.

`AssetSource`, `Theme`, `ThemeFamily` and `Defaults` are typed adapters for
neighboring modules. The basic constructor supplies the default theme's name
and appearance and the default icon-theme identity. `new_with_defaults`
accepts the complete external theme/icon defaults; default color definitions
and bundled icon tables are outside this source and are not fabricated here.
Theme payload strings preserve an external schema payload without interpreting
it. `x.json2` decodes the selected icon-family fields; attaching the complete
theme schema and native App remains integration work.

The existing `pathcomponents` module supplies Rust-compatible path joining and
component equality for icon paths and cache keys. Unix literal backslashes and
noncanonical components are preserved; equivalent Rust path component sequences
reuse the same cached icon allocation.

Registry clones share Arc allocations. Map values are Arc owners; lookups clone
the handle, so removing a map entry does not invalidate existing owners.
`assets()` returns a named-lifetime borrow tied to the registry. The private
interior-mutation cast is always used under the cell's RwMutex and never exposed
as a public mutable reference. Its custom destructor destroys the native lock
and directly frees each owned map/array. Direct storage cleanup is required:
on the current unmodified compiler, `drop_owned` on a borrowed field clones
that field before destroying it, which leaves the original allocation alive.

Behavior tests cover shared globals, ordering, retained theme handles after
removal, fallback merging, path resolution, cached allocation identity,
extension-completion invalidation, removal invalidation, invalid JSON and final
Arc-owner release. Ownership controls reject moved asset reuse and references
escaping their registry owner. Native theme attachment and full Rust borrow
checker equivalence are not claimed by these module gates.
