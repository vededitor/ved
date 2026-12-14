# Project toolchain store translation

Rank 500 translates all 27 production functions and retains the four original comment tokens. Local and remote stores use Arc identity; weak language-toolchain adapters stop resolving when the store is released. Active toolchains are selected from the nearest matching ancestor path. User scopes retain the Rust ordering, insertion order and equality rules, including equality that deliberately ignores hidden JSON data.

The `Host` interface provides typed imports for the worktree store, language registry, project environment, manifest root lookup, language-specific toolchain listers, RPC and application event dispatch. Native callbacks await imported futures and own cancellation while waiting. Toolchain scope filtering, local activation, duplicate removal, protocol conversion, relative path validation and remote response handling are implemented in this module. Missing request implementations return explicit errors; absent optional worktrees/manifests return `none`.

Existing `relpath` validates the RPC paths. JSON payloads are validated before accepting remote toolchains, invalid list entries are skipped, and platform-width checks guard group indices. Native host resources use an Arc-backed lease and release callback. Mutex guards protect shared active selections. The borrowed local-store accessor has an explicit lifetime.

Five behavior groups cover ancestor activation, scoped custom toolchains and duplicate detection, JSON/path handling, native release with Weak expiration, and invalid remote list entries. The fresh receipt also includes ownership rejection, an imported positive control and ASAN/UBSAN runs.
