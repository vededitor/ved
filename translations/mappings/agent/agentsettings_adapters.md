# Agent settings ownership translation

Rank **136**, `crates/agent_settings/src/agent_settings.rs`, is translated at
Zed `1ee5d079e0c70319134f3579db345be210b808bb`. All 38 production functions
and the complete production comment ledger are mapped in
`agentsettings_translation_map.json`. The inline Rust test module is excluded
from the ranked source's production scope; focused V tests exercise the port.

## Behavior

The module preserves panel layout identification, differential updates and
backfill; automatic compaction thresholds (including signed integer bounds);
model matching, effort/speed fallbacks and favorite IDs; sidebar clamping;
tool rule compilation and invalid pattern reporting; immutable built-in
terminal denials; multi-path `rm` expansion; lexical path normalization; and
canonical sandbox subtree pruning. All three included prompt assets are kept.

`AgentContent.settings` is the fully merged, typed external settings schema.
It carries every `AgentSettings` field, including all model selections,
profiles, notification settings and editor toggles. The sibling settings crate
is responsible for supplying required defaults, just as before the Rust
`unwrap` calls. The additional raw fields preserve the transformations done
by this source: content-width gating, streaming-tools default, threshold
parsing, terminal-command filtering, and tool/sandbox rule compilation.
`SettingsContent.panels` is the typed projection of the five external panel
sections; absent dock fields remain absent and are preserved by save/restore.

## External boundaries

The GPUI/settings filesystem writer is a typed `SettingsHost`. Its default
returns an explicit dependency error. Injected writers receive the complete
updated content and return an owned completion handle; the host is responsible
for scheduling actual file persistence and the native completion receiver.
Language-model and settings-crate data are typed inputs, not native services.
The sibling `agent_profile` conversion supplies `AgentProfileSettings` values;
their fields, tool maps, server presets and model selections are retained.

The Rust regex crate is represented by the installed PCRE2 8-bit library
(`libpcre2-8`, development headers required). The backend uses UTF, Unicode
properties, explicit case sensitivity and end-only dollar anchoring. It
executes all built-in denial patterns and the tested rule patterns. This is
an external regex adapter, not a claim that every PCRE2 extension and every
Rust-regex Unicode/set-operation dialect is interchangeable. Connecting a
Rust-regex-compatible backend remains an integration responsibility for
configuration patterns that depend on those dialect differences.

## Ownership

Models, settings snapshots, write requests, compiled-rule arrays and returned
aggregates own their strings and collections. Borrowed readers use reference
receivers. `AgentProfileId.as_str()` has an explicit `'a` lifetime. Profile
strings, immutable compiled regex allocations and settings writers retain
real `sync.arc.Arc` owners. A native `RegexCode implements Drop` frees its
PCRE2 allocation exactly once; matching allocates/frees per-call match data.
Cloning a regex retains its native allocation instead of copying a raw pointer.

`invalid_patterns()` materializes owned copies of invalid entries. This safely
retains the Rust iterator's values beyond the settings owner; the current V
compiler does not reject every escaped reference nested inside an array.

The ownership fixtures require selection use-after-move and profile-reference
escape to fail; the positive fixture clones intentional retained values.

## Validation

Unmodified upstream **V 0.5.2**, revision
`23a9611d80cba890032708cc9743e115eca3b13e`, was used with `-ownership -W -gc none`
and GCC. The production gate includes `-no-skip-unused -shared`.
The seven focused behavior groups also passed with AddressSanitizer and
UndefinedBehaviorSanitizer (`detect_leaks=0`), including threshold boundaries,
regex and hardcoded rules, subtree pruning, invalid patterns, layout updates,
settings transforms and an unavailable-writer error. Native editor persistence
and sibling default-schema loading are not claimed as integrated.
