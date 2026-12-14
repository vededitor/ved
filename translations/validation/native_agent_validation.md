# Rank 14: native agent validation

Date: **2026-11-29**. **No tests were written, ported, or run for this work.**

## Source and coverage

| Item | Recorded result |
| --- | --- |
| Source repository | `https://github.com/zed-industries/zed` |
| Pinned revision | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Clone depth | 1; shallow status verified |
| Ranking | 14 in the existing `top50.txt` |
| Rust file | `crates/agent/src/agent.rs` |
| Complete source | 438,224 bytes; 11,014 lines |
| Source SHA-256 | `0d4a4e847d0355218b2c6eb0e5e37ae0a39d5cae35f6b24e3bc1d5075e3dc176` |
| Production sections | Lines 1–4,441 and 10,957–11,014 |
| Production-section size | 176,661 bytes; 4,499 lines before removing the separate test declaration/helper |
| Production bodies | 143 |
| Trait declarations | 2 |
| Excluded test helper | `maximum_retry_delay_with_jitter`, lines 87–90 |
| Excluded test modules | External declaration at lines 9–10; inline module at lines 4,442–10,956 |
| Production comments | All 342 preserved in the indexed V ledger |
| V module | `nativeagent` |

The two MCP conversion functions after the inline test module are included.
The external `mod tests;` declaration near the beginning is not treated as the
end of production code. The provenance script checks the pinned source hash and
records all 146 named entries, distinguishing production bodies, trait
declarations, and the excluded helper.

These static source checks completed with exit status **0**:

```sh
python3 scripts/record_native_agent_translation.py \
  /path/to/zed/crates/agent/src/agent.rs
python3 scripts/check_translation.py
```

Every mapped V symbol exists, and every indexed comment matches its source text.
The repository-wide checker passed for all thirteen translated source files,
including the independently published rank-11 outline panel. Declaration and
comment coverage do not establish runtime equivalence with Rust.

## Ownership compiler and whole-module build

The compiler is V **0.5.2**, pinned at
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, using the existing
`scripts/toolchain/v-prealloc-map-rehash.patch`.

- Compiler binary SHA-256: `26551fe81c5ca47b971a8530c63f34ff5b3e1aabfde1aa30ec41f7c33cdd396b`.
- Compiler patch SHA-256: `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
- No additional compiler patch was needed for this translation.

The patch corrects the compiler runtime's preallocated map growth; it does not
disable target ownership checking. The README documents its bootstrap. Build
flags retain `-ownership -enable-globals`; `-nocache -no-parallel` avoid the
previously recorded compiler cache/parallel helper-generation limitations.

The complete native shared library compiled with exit status **0** and no
diagnostics after the final source changes:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -shared -o build/libnativeagent.so nativeagent
```

This compiles all module functions, including ones unused by the example. The
module also passed an ownership-only `-check -shared` pass. No `unsafe` blocks
were added to bypass ownership checks. The ordinary V formatter was used for
source formatting; it is not substituted for the ownership compiler in builds.

## Final combined build and example

The final combined executable, including all twelve modules, compiled and ran
with exit status **0**:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -o build/zed_acp_thread .
./build/zed_acp_thread
```

The final build's input hashes matched the current V files after it completed.
Existing modules emitted non-fatal unused-parameter/function notices. The new
example output was:

```text
Settings catalogue: 15 pages; language pages: 2
Editor core: 3 lines; selections: 1; rendered editor: 1
Native agent: 1 session; 1 model; slash command: explain; session: native-13
```

The existing transcript, conversation, ThreadView, workspace, LSP, Git panel,
AgentPanel, editor element, Git store, and outline panel examples also completed.
This executes the production example; no test runner or test binary was invoked.
Successful compilation and example execution do not establish full equivalence
to the Rust GUI or native asynchronous services.

## Source-review corrections

Review and compilation corrected retained-value moves and callback captures,
along with the following source behavior:

- MCP dispatch reads the live registry, and startup installs the model-registry
  subscription before provider authentication can emit updates.
- Released agents disappear from the weak-handle registry; catalog completions
  resolve through that registry before mutating an agent.
- Jitter conversion rounds the exact binary significand to nanoseconds with
  ties to even, avoiding a second floating-point rounding step.
- Skill parsing requires a populated result; description budgets use UTF-8
  bytes; path handling retains the source's Windows drive-letter rules.
- Rules and skill continuations preserve priority, failure behavior, directory
  expansion order, and trust checks after awaits.
- Titled threads with no messages still persist; visible path order and
  duplicates survive; deferred release retains the final draft.
- Shutdown connects before scheduling serialization, while save workers keep
  their current write separate from the replaceable waiting snapshot.
- MCP/skill preparation captures the server-store identity and path style
  before waiting, and slash-command removal uses Rust whitespace semantics.
- Installing an execution precedes the ACP Running update; a delivery error
  cannot erase an already retained driver/completion.
- ACP receipt settlement remains separate from native acceptance and execution
  completion; its cancellation and delivery failures remain representable.
- Permission response sender closure and pending elicitation cancellation are
  explicit during cancellation and session release.
- Thread-only/subagent model selection preserves settings scope and existing
  speed; subagent partial output uses the current turn's tail, and outcome
  replacement targets the final matching entry count.
- Final-owner release drains queues before callbacks and completes a deferred
  session release without reprocessing the same queued event.

The database connection and ACP receipt delivery wait for typed host results by
default. Optional in-memory adapters are explicit. Native model execution,
filesystem access, persistence, ACP/GPUI integration, and terminal processes are
external contracts documented in [the adapter guide](native_agent_adapters.md).

## Concurrent changes and ranking

The checkout was fast-forwarded from
`e3ec9f24574178f428f8726e7be876b2be5097b6` to the independently published rank-11
commit `e27c7752f85f469818a5a40959b7c8fae7c7fbda` before integration. Its code,
documentation, and existing tests were preserved. Those tests were not run.
The resulting source set is ranks **1–12 and 14**; rank 13 remains outside this
checkout's translation scope.

`top50.txt` is unchanged, retaining its existing 100 ranked entries and source
revision. Its SHA-256 remains
`ee7ed9b68d196440d0c145301b0738acd1043d65781b1075c7260b0a7b6d9a5f`.
