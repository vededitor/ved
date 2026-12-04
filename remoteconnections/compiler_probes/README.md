# Imported generic future destructor limitation

`imported_generic_future_drop.v.txt` is a preserved compiler probe, not a passing ownership fixture. On unmodified V 0.5.2 `929a437`, revision `929a437f0278ec29a60348bfc04f629b09c28b30`, it compiles successfully but fails the unchanged runtime assertion `drops.load() == 2`: the observed value is zero. The second Weak-expiry assertion is not reached. Generated C dispatches to a field-wise fallback for the importing module's generic implementation instead of its declared `Drop` method.

The production integration contract therefore requires concrete owning native future implementation structs. The positive fixture uses such a concrete owner with the same captured Arc and exact expected destruction count. It compiles and runs successfully, including final Weak expiry. `Connected` also makes the connection result a concrete record, avoiding a separate in-module nested-generic destructor dispatch problem with `Future[Arc[T]]`.

These are compatibility adaptations at missing native-service boundaries. No compiler source is modified, no failed assertion is relaxed, and this unsupported generic shape is not counted as a passing negative or positive check.
