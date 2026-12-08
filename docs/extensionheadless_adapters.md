# Headless extension store translation

The port covers every production function in the pinned
`crates/extension_host/src/headless_host.rs`. It implements requested/loaded
reconciliation, retrying failed removals, development fingerprints, version
validation, grammar-free remote language loading, replacement registrations,
surviving-provider selection, install rollback and cleanup, sync/install RPC
payload conversion, stale uploads, and ordered directory hashing.

## Imported services

- `FileSystem` supplies the native filesystem operations, including directory
  entry failures and optional metadata. Hash traversal sorts children, visits
  directories with the source's stack order, hashes relative components and
  distinct file/directory/symlink tags, and includes bytes or symlink targets.
- `Runtime` supplies the operation guard, manifest and TOML decoding, Wasm load,
  debug-schema path resolution, background sweep scheduler and `DirectoryHasher`.
  Its hasher must implement the imported `collections::FxHasher` and Rust `Hash`
  encodings. The typed token stream separates strings, tags and byte vectors;
  tests check those exact traversal tokens using an independent recording hasher.
- `RegistryProxy` supplies language-server stop jobs, registry mutations and
  extension events. All removal jobs are awaited; logged failures preserve the
  source's subsequent cleanup behavior.

The adapter is responsible for awaiting native futures and dispatching entity
operations on the correct context. `start_sweep` owns a `SweepJob`, runs it
immediately and then every three remote-sync timeout intervals, and returns a
cancellable task. Native operations are required implementations, with no
fabricated success defaults.

## Ownership and behavior

The store and sweep jobs retain shared filesystem/runtime ownership with
`sync.arc`. Loaded Wasm handles also use `Arc`; replacement snapshots retain the
same underlying extension object. Guards serialize sync and install. Registration
closures are represented by an owning `LanguageRegistration.load` object that
returns cloned configuration and empty queries.

Stale removal handles both old and future timestamps, preserving Rust's absolute
age rule. Failed installs clear temporary uploads, invalidate touched installed
state, record pending removal, and notify listeners. Surviving providers are
selected in lexical extension-ID order, matching the source's BTreeMap.

The validation receipt covers production ownership compilation, sync/load
behavior, rollback and cleanup, surviving-provider order, stale sweep, sorted
hash traversal tokens, move rejection, positive borrowing and ASAN/UBSAN. Native
Wasm/registry integration and the concrete external FxHasher adapter remain
integration boundaries.
