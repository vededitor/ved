# Rank 46 method cleanup lowering

Validation uses unmodified V commit
`bcc7f9b287e07a8f2dbaaeed4b01c659445840a4` with
`-ownership -enable-globals -nocache -no-parallel`. No compiler modification or
ownership-check suppression is used.

## Observed cleanup omission

An isolated imported module defined two functions with identical bodies: a
method cloned an `Arc`, read its strong count and returned; an ordinary
function did the same. The caller kept the original owner alive throughout.

| Observation | Expected count | Observed count |
| --- | ---: | ---: |
| Before either call | 1 | 1 |
| Inside the method after cloning | 2 | 2 |
| After the method returned | 1 | 2 |
| Inside the subsequent free function | 2 | 3 |
| After that free function returned | 1 | 2 |

The ordinary function released its own clone, while the preceding method's
clone remained retained. This reproducer was executed under ownership mode;
the result is not inferred solely from generated code. The source is retained
in `vimmotion/ownership_repros/module_method.v.txt` and
`vimmotion/ownership_repros/module_method_caller.v.txt`. These historical
fixtures are not built as part of the translated module.

The compiler sources explain the discrepancy:

- `vlib/v/types/checker.v`, `TypeChecker.qualify_fn_name`, prefixes non-main
  module names when recording ownership data.
- `vlib/v/gen/c/fn.v`, `qualify_name_in_module`, returns names that already
  contain a dot unchanged. Method names already contain their receiver type.
- C emission uses the second helper for function-exit, return, scope and loop
  cleanup lookups, so it misses the checker's qualified method records.

For example, the checker records `vimmotion.Motion.move_point`, while the C
cleanup lookup uses `Motion.move_point`.

## Translation shape

Every one of the 43 remaining production methods retains its signature and forwards to
an ordinary module implementation function. Read receivers remain borrowed,
mutable receivers remain exclusive, and incoming owned arguments move into
the implementation. Only the implementation contains local owners or the
translated control flow. For example:

```v
pub fn (motion &Motion) default_kind() MotionKind {
    return motion_default_kind_impl(motion)
}

fn motion_default_kind_impl(motion &Motion) MotionKind {
    // The complete translated method body is here.
}
```

The function map lists the public method and its implementation helper
together. The recorder also inventories the adapters' method implementations.
This keeps the full translated behavior and its ownership lowering traceable.

The original adapter method `DisplaySnapshot.classifier_at` returned an owning
`WordClassifier`. Its final public form is `classifier_at(&snapshot, point)`:
an ordinary function with an explicit borrowed receiver parameter. Calling a
method that returns an owner can also lose the caller's cleanup metadata, so
that accessor is flattened completely. The other motion methods return scalar
coordinates, enums, or optional scalar results; none returns an owning value.

## Required regression

`test_forwarded_motion_scope_cleanup_on_success_and_failure` holds three
test-only Arc owners returned by an ordinary factory function, invokes the same forwarding shape through actual
recursive `Motion.move_point` calls, and requires a temporary clone count of
four inside the implementation. Both a successful find and a failed find
return the count to three. Leaving the owning test scope must release the
underlying Drop probe exactly once. No Arc field or artificial native owner is
added to the production motion types.

The focused behavior suite and public ownership compile gates run after this
lowering. The compiler limitation remains documented; the translation does
not rely on the affected cleanup path.
