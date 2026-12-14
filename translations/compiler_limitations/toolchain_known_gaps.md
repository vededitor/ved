# Separately observed upstream ownership limitation

The required port ownership regression suites and this probe have different
purposes. A passing port suite is evidence for the APIs exercised in that suite;
it does not establish that the experimental V ownership checker proves every
possible V program safe.

## Optional borrowed pointer copied through a loop element

The historical compiler recorded below accepted a dangling reference when a local
string was borrowed into an optional pointer field, the containing struct was
placed in an array, and a `for-in` binding copied that struct before returning
the pointer.
The probe uses current lifetime syntax so it can be rerun against the latest V.
It is checked only; the invalid program is never executed.

```v
module main
struct PointerEntry['a] { value ?&'a string }
fn leak() ?&string {
    text := 'local'.to_owned()
    entries := [PointerEntry{value: &text}]
    for entry in entries {
        field := &entry
        if result := field.value { return result }
    }
    return none
}
fn main() {}
```

Expected behavior is rejection because `text` is destroyed on return. The
observed acceptance is recorded in `toolchain_known_gaps_validation.json`, with
the exact source, compiler name, exit status, and diagnostics. It is **not**
counted as a passing ownership test. The gap concerns loan provenance across
cloned iteration bindings; it was found while checking that pointers borrowed
from caller-owned data continue to be accepted.

Reproduce separately from the required regression gates:

```sh
V_COMPILER=/absolute/path/to/latest/v \
    python3 scripts/probe_toolchain_known_gaps.py
```

The probe exits with status 1 when unsafe acceptance is observed. A future
rejection should be reviewed to ensure that it is an ownership diagnostic about
the fixture, rather than an unrelated compiler error.
