# Workflow variable translation

Rank 863 translates every production function, constant, and logic comment in
`tooling/xtask/src/tasks/workflows/vars.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

`Env`, `Concurrency`, `Step`, `NamedJob`, `Job`, and the workflow configuration
records are typed local replacements for the missing `gh_workflow` crate and
workflow runner/job modules. They preserve the exact environment values,
expression strings, dependencies, input defaults, and required flags. A
`Serializer` callback is the boundary to an external serializer; the selected
serialization implementations produce the same display string before invoking it.

Rust static names are copied into V owned strings at constructor boundaries.
`PathContextCondition['a]` explicitly borrows its source `PathCondition`, so it
cannot outlive the condition. `set_by_step` is mutated before borrowing the
condition; this replaces Rust's single-threaded `RefCell` access without an
unchecked alias. Job and input builders consume values, and reusable getters
borrow receivers and clone returned owning data. No native workflow execution
or secret lookup occurs: these values are workflow expression templates.
