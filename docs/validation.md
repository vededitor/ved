# Validation

The final source was compiled on 2026-11-29 using **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`.

## Ownership compilation

Each of the following commands completed successfully (exit status 0):

```sh
v -ownership -enable-globals -check -shared acpthread
v -ownership -enable-globals -shared -o build/libacpthread.so acpthread
v -ownership -enable-globals -check -shared conversation
v -ownership -enable-globals -nocache -shared -o build/libconversation.so conversation
v -ownership -enable-globals -nocache -o build/zed_acp_thread .
```

These are the commands in `scripts/build.sh`. The successful builds emitted no compiler diagnostics. The shared-library builds cover the modules, including entry points not called by the example executable. Neither translated module contains an `unsafe` block.

The first conversation shared-library attempt exposed a generated-C optional-type mismatch in the pinned compiler's imported-module cache. Rebuilding the conversation library and executable with the supported `-nocache` flag succeeded. Ownership checking remains enabled; no source logic or ownership checks were removed to resolve that compiler issue.

## Example execution

`./build/zed_acp_thread` completed successfully (exit status 0), producing:

```text
## User

Show the translated thread model.

## Assistant

The transcript, streaming text, metadata, plans, permissions and tool-call state are V code.


External GUI, protocol transport, project persistence and terminal backends require adapters.
Conversation view: Loading…; layout: v_flex; queued selection: true
Pending host operations: 7
```

The conversation example retains an editor selection while a connection is pending and produces the loading-state element tree. Its pending host operations are records, not completed network or GUI actions.

## Source coverage

`python3 scripts/check_translation.py` completed successfully and reported:

```text
acpthread: 431 production function mappings present; 4 test helpers excluded.
conversation: 140 production function mappings present; 3 test helpers excluded.
```

The checker requires every source-inventory function to appear exactly once in its translation map, then verifies the corresponding V symbols. This verifies declaration coverage, not behavioral equivalence.

- [ACP translation map](translation_map.json): 431 production functions; [comment record](comment_preservation.json): 301 source comment lines accounted for.
- [Conversation translation map](conversation_translation_map.json): 140 production functions; [comment record](conversation_comment_preservation.json): all 65 production comment lines retained. Two additional comment lines document an excluded visual-test helper.
- [Top 50 ranking](../top50.txt): exactly 50 eligible Rust files, sorted by byte size; a reproducible generator is included.

Both translations use the depth-one upstream checkout at `1ee5d079e0c70319134f3579db345be210b808bb`. Dedicated test files and fixtures were excluded from ranking. Inline test modules count toward physical file size but are excluded from translation. All seven test-only helpers across the two production prefixes are omitted. No upstream test suite was ported or run.

The conversation code also received a manual source review of event ownership, deferred startup, authentication preflight, cancellation, subagent handling, restored scroll position, notification suppression, and completion delivery. Issues found during that review were corrected before the successful final builds.

## Integration limits

Asynchronous host calls, GUI operations, Markdown rendering, protocol transport, project persistence, message-queue/editor internals, and terminal processes require external adapters. The support files declare these boundaries explicitly. The successful builds and example execution do not establish full equivalence to Zed's runtime.
