# Workflow step builders (rank 411)

This module translates every production function and declaration in
`tooling/xtask/src/tasks/workflows/steps.rs` at source revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The translation map records 106
functions/declarations and all 65 original comment tokens.

## Ownership

Fluent builder calls consume their receiver. A builder needed by two independent
workflows must be cloned explicitly. Mutable builder copies clone owned maps
before modification, as required by V's ordinary mutable-alias checks; the
public call still consumes the original Rust-style `self` owner.

String inputs and `StepOutput` arguments borrow their caller's storage. Produced
steps own their names, commands, environment and typed input values. Static
action names, revisions and parameter keys are declared as constants so that
the constructors can borrow them without creating dangling temporary pointers.

`GenerateAppToken['a, Target, Permissions]` retains the source's borrowed app
credentials and typestate. `token_step` accepts only a selected repository target
and selected permission vector. The produced step copies the credential
expressions, so it can outlive the borrowed builder inputs.

## External module adapters

`Step`, `Job`, `Workflow`, `InputValue`, `StepOutput`, `Platform`, and `Level` are
typed data adapters for `gh_workflow` and the sibling runner/variable modules.
Input values retain string, integer and boolean distinctions. Action revisions,
platform-specific scripts, token expressions, dependency ordering, conditions,
permissions, reference operations and PR/commit options follow the pinned source.

The original `named` helpers resolve their caller using a debug backtrace. V
factories supply the same names explicitly. Public `named_*` helpers accept a
caller name; `function_name` accepts resolver frames and performs the original
frame skipping and `workflows::` prefix trimming. A runtime backtrace provider
can supply those frames without changing the naming algorithm.

`OptionalValue[T]` is the typed borrowed-option adapter used by `when_none`.
The other fluent combinators consume their values and execute exactly the
selected closure.

## Validation

The focused suite covers checkout defaults and input types, platform commands,
nextest filters, artifact options, GitHub scripts, token typestate, reference
scripts, bot commits, pull requests, dependency guards, naming, and all fluent
conditional paths. Ownership fixtures check a retained string borrow and reject
reuse after a consuming builder call. The batch gate records the exact compiler
revision, native and sanitizer execution results separately.
