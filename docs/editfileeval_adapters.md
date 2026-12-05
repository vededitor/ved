# Edit-file evaluation harness

This module translates all 20 production function and trait entries and all 7
production comment tokens from rank 255,
`crates/agent/src/tools/evals/edit_file.rs`, at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Standalone Rust test functions are
excluded individually, preserving the production section and source separators.

## Behavior kept in V

Setup preserves initialization order, fake filesystem population, project
creation, environment overrides, default Claude model names, concurrent provider
authentication and per-model authentication. Authentication results from the
initial join are deliberately ignored as in Rust. Required provider/model
lookups and setup failures retain the original panic behavior.

The evaluator marks the final conversation message cacheable, builds the full
system-template context, conditionally prepends the system prompt, retries
completion, constructs the native thread/context registry/edit tool, runs the
tool, constructs a sample and applies the selected assertion. Tool execution
errors remain distinct from non-success tool output. The test and project are
dropped before the final executor drain. Scores below 80 fail; scores at or
above 80 pass.

Streaming extraction accepts the first complete edit_file call, preserves the
last stop reason and matching parse diagnostics, and uses the source's whole
text-chunk accumulation rule: a chunk is added if the previous accumulated
length is below 2000. Parse failures preserve context. Retry permits at most
20 attempts, consults the imported completion-error classifier, waits for its
delay and does not wait after the last failure.

Exact-diff assertions ignore invalid patches and compare text after removing
blank lines. Judge assertions render diff_judge.hbs, retain model effort,
stream the entire response, extract the first regex score, return zero for an
unparseable numeric capture, and preserve missing-score and render/regex error
messages. The line helpers reproduce Rust CRLF and final-terminator behavior.

## Imported native boundaries

`Host` is a required typed interface for missing GPUI, filesystem, client,
model-provider, template, language, project and tool APIs. It has no production
default-success implementation. Its methods correspond to imported primitives;
the source's control flow, matching, retries, stream accumulation, request
construction and assertion decisions remain in this module.

Path joining/strip-prefix, diff patching, regex matching, pretty/debug
formatting, model selection parsing and contextual error creation are native
contracts because their implementations are imported in the Rust source.
Requests and tool schemas are fully typed; edit inputs use the existing
`editfiletool` implementation. A native adapter must retain original error
causes through `api.Failure`, including classification used for retries.

Every `begin_*` consumes its captures and returns an actual native future via
`api.Job`. The adapter registers readiness wakeups; releasing its last owner
cancels pending work and releases captured arguments. Streams retain their
native identity through `api.Handle`. Providers, models, projects, fake
filesystems, callbacks, registries and event streams use real Arc-backed native
owners, never display strings as identity. The thread passed to the edit tool
is an actual Weak owner.

Rust Arc assertion closures use `arc.Arc[AssertionData]`; explicit cloning
retains their allocation. Rust owned inputs move into V tasks. Borrowed sample
data is cloned into the continuation, avoiding a self-referential task while
keeping an owned snapshot through completion/cancellation. Models expose an
apostrophe-lifetime-bound native lease. Local model iteration explicitly
retires unselected owners before returning, and run_eval explicitly retires
the setup result after transferring its cloned owners to the evaluation.

## Validation

The full declarations compile with current unmodified V under `-ownership`,
`-no-skip-unused` and `-gc none`. Behavior tests exercise setup ordering and
overrides, streaming/parse/error behavior, retry exhaustion, assertions,
request cache/system handling, tool errors, score classification and native
future cancellation. The C allocation fixture asserts balanced native owners
between cases. Ownership fixtures cover moved inputs/models, escaped borrowed
leases and successful imported ownership/clone operations. Live model/service
execution still requires the missing native adapters described above.
