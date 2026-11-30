# Rank 44 ownership lowering on the pinned V compiler

The implementation and checks use unmodified V revision
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4` with
`-ownership -enable-globals -nocache -no-parallel`. See
[the toolchain record](ranks_44_46_48_toolchain.json) and the corresponding
[ownership documentation](https://github.com/vlang/v/blob/bcc7f9b287e07a8f2dbaaeed4b01c659445840a4/doc/ownership.md).
The following findings were observed while checking real resource lifetimes.
They remain compiler limitations; the translation lowers source operations
to supported code shapes instead of changing the compiler or disabling
ownership checks.

## Imported-module method cleanup

An isolated imported module method cloned an `Arc` into a local, returned its
strong count and left the extra owner retained after return. An ordinary
function with the identical body released its local clone. The executed
reproduction is preserved in
`buffersearch/ownership_repros/module_method.v.txt` and
`buffersearch/ownership_repros/module_method_caller.v.txt`.

| Point in the reproduction | Count observed |
| --- | ---: |
| Before either call | 1 |
| Inside the method after cloning | 2 |
| After the method returned | 2 |
| Inside the subsequent ordinary function | 3 |
| After that function returned | 2 |

The method should have returned the count to one. The later ordinary function
correctly released its own clone, leaving the earlier leaked one visible.
Inspection of generated C and compiler source identified a qualification
mismatch between the checker's ownership metadata name and the C generator's
cleanup lookup for dotted method names. See the
[independent rank-46 analysis](vim_motion_compiler_limitations.md).

Moving only the method body into a helper did not fully resolve BufferSearchBar
lifetime tests: some callers also lost cleanup for owning values returned by
the method. All bar operations therefore expose **ordinary functions with an
explicit borrowed or mutable bar parameter**. There are no unsupported bar
method aliases. This preserves the Rust receiver's ownership boundary while
changing V call syntax. Necessary `IClone`/`Drop` wrappers for native owners
forward to ordinary functions and are covered by actual resource-count and
scope-exit tests.

## Optional owning fields

Extracting an owning optional field with an `if value := holder.owner`
binding could copy ownership bits without retaining the shared owner and then
drop the alias. Explicitly cloning `value` inside the branch did not repair
the unretained alias. A native-handle reproduction is retained in
`buffersearch/ownership_repros/optional_owner.v.txt`; a comparison of storage
and accessor shapes is in `owner_snapshot_shapes.v.txt`.

| Storage and accessor | Before read | During read | After read | After clear |
| --- | ---: | ---: | ---: | ---: |
| Correct lifetime | 2 | 3 | 2 | 1 |
| Optional storage, optional accessor | 2 | 2 | 1 | 0 |
| Optional storage, array accessor | 2 | 2 | 2 | 1 |
| Array storage, array accessor | 2 | 3 | 2 | 1 |

The middle variant ended with plausible counts while still failing to retain
the temporary owner during use. The final implementation therefore uses
zero-or-one arrays for both owning storage and snapshot results. Consumers
assign a snapshot to a local and transfer its value through `pop()` before
mutating the original bar. This retains the source's `Option` cardinality and
explicitly represents an owning container.

The same optional extraction issue affected owned history strings: cleanup of
an aliased optional string produced a double-free diagnostic. Borrowed helper
functions read those wire fields and return independent string snapshots. The
public source `query` and `replacement` APIs return owned strings. The module
does not expose an invented escaping raw-reference getter.

## Owning values in map lookups

The initial sanitizer run found a heap use-after-free in the cached-match
path. An optional map binding, `if value := bar.searchable_items_with_matches[id]`,
freed the cached match array through its aliased temporary. A later snapshot
clone read that freed array. This was a concrete AddressSanitizer failure in
the first behavior test, not a hypothetical possibility.

The supported read checks key membership and explicitly clones the indexed
value:

```v
fn cached_matches(bar &BufferSearchBar, item_id u64) []MatchSet {
    if item_id in bar.searchable_items_with_matches {
        return [bar.searchable_items_with_matches[item_id].clone()]
    }
    return []MatchSet{}
}
```

After that change, the full focused behavior suite completed under GCC
AddressSanitizer with compilation and runtime exit codes zero and an empty
sanitizer log. No owning-map optional binding remains in the module.

## Verified public contracts

The tests require actual scope-exit release of the final native owner exactly
once, weak-handle expiry, cancellation after the pending bar leaves scope,
and the strong request lease needed to start a future. They also check the
failed-weak-upgrade completion path. The compile gates reject reuse after
moving the bar, native owner or receiver, and moving the bar while a direct
borrow remains live; a positive borrowing/cloning control compiles.

These checks establish the exercised contracts, not universal correctness of
every ownership shape in the compiler. Native callers must consume or assign
returned owning batches and follow the request/effect lifetime contracts in
[the adapter guide](buffer_search_adapters.md). The retained `.v.txt` fixtures
document historical failing shapes and are not part of the passing build.
