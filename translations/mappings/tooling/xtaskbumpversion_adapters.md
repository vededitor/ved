# Version bump workflow (rank 921)

The V builder preserves all four jobs, dispatch input, permissions, dependencies,
runner selection, step ordering, output expressions, and the complete embedded
Bash programs. The workflow remains data: translating it does not run a release,
create branches or tags, or install a GitHub workflow.

`Bindings` supplies sibling runner constants. `StepKind.helper` explicitly
represents the missing `steps` integration: authentication for the current
repository, checkout, cargo-edit installation, PR creation, bot commits and ref
creation. Every argument and permission requested by this Rust source is retained
in the typed step record. Helper action versions and downstream helper defaults
belong to that external adapter. They are not invented by this translation.

The `gh_workflow` builder model is represented by owned `Workflow`, `Job`, and
`Step` values. The Rust borrowed target/job/output inputs remain `&` parameters;
strings copied into owned records are explicitly cloned. An imported consuming helper takes a
workflow by value; its negative control verifies that subsequent access is
rejected by `v -ownership`. The model tests check cross-job references and the
ordering that distinguishes branch creation, committing and tagging.
