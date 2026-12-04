# Dev-container JSON translation (rank 163)

Source: `crates/dev_container/src/devcontainer_json.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All 27 production function bodies
and 15 production comment entries are mapped in
`devcontainerjson_translation_map.json`; inline Rust test code is excluded.

## Behavior

The module implements quoted Docker mount parsing and formatting, bind/volume
inference, Docker-compatible boolean spellings, consistency defaults, JSONC
comments and trailing commas, all configuration fields, strict typed validation,
untagged mount/feature/port values, app-port normalization, build precedence,
environment-name validation, workspace requirements, lifecycle string/list/map
normalization, and ordered completion of lifecycle commands. Missing values
remain distinct from explicitly supplied false or empty collections. Custom
mount/string-or-array deserializers reject an explicitly supplied null as the
source does. Lifecycle map arrays filter non-string items; direct lifecycle
arrays reject them. Nonzero process exits are logged and execution continues;
runner/transport failures abort with the command name.

`MountDefinition.str` is the source Display implementation. Native logging uses
V log. Struct and enum JSON attributes retain the source's camelCase names.
`ZedCustomizationsWrapper.deserialize` consumes the whole JSON value before
selecting Zed customizations, preserving unrelated trailing-comma objects.

## Ownership and external boundary

Configuration objects, JSON values, collections, command arguments and returned
build descriptions are owners. JSON-to-configuration deserialization consumes
its JSON argument. Text parsing and getters borrow; retaining an independent
copy uses explicit clone operations. `CommandRunner` retains a real
`sync.arc.Arc[RunnerNative]`; calls borrow its state and the command. Its default
callback returns an explicit unconnected-service error. A native backend must
supply `fn (&string, &Command) !CommandOutput`, completing the source's awaited
command before returning. No native process is launched by the placeholder.

The dependent `util.redact` environment predicate is implemented with its exact
nonempty/no-equals/no-Unicode-control contract. Parsing does not perform Docker
execution or native editor integration. `plain` JSON parsing is strict after
comment/trailing-comma normalization; unrelated JSON5 syntax is not accepted.

The current V ownership checker requires explicit clones when returning two
branch-populated maps. Quote-balance validation is performed before constructing
mount owners, which avoids an invalid cleanup on an early error path in the
current compiler. This preserves the source's accepted values and errors.

## Validation

Validated using unmodified V 0.5.2, source revision
`23a9611d80cba890032708cc9743e115eca3b13e`, with `-ownership -W -gc none
-no-parallel -cc gcc`. The production gate also uses `-no-skip-unused -shared`.
Five focused behavior groups exercise mount roundtrips/errors, JSONC and typed
normalization, build/validation branches, lifecycle adapters and process-error
semantics and Rust-compatible lossy UTF-8 logging. `ownership_fixtures/value_move.v.txt` rejects reuse after the real
JSON-consuming API; `positive.v.txt` retains an explicit independent JSON copy.
Native container execution remains dependent on the supplied runner adapter.
