# Terminal-tool evaluation helpers

Port of rank 720, `crates/agent/src/tools/evals/terminal_tool.rs`, from the revision and blob recorded in `terminaltooleval_translation.json`.

The module translates all 12 production functions, including assertion construction, Git pager/editor guards, evaluation setup, model selection, prompt and conversation assembly, streaming tool-use extraction, rate-limit retry, scoring and output formatting. Production comments are retained. Rust test-only sections are excluded from the production map; the V behavior tests exercise the translated implementation.

Assertions use a shared `sync.arc.Arc` callable allocation and borrow their terminal input. Completion requests are owned values, retry attempts receive independent request copies, and the selected model remains retained for the stream. Stream cleanup runs on both success and error. The retry helper is specialized to its sole source call site, terminal-tool input.

`Host` supplies missing GPUI setup, provider authentication, registry, prompt rendering, model streams, timing and task execution. Blocking adapters preserve the source's await order; the host executor may provide concurrent authentication. Evaluation parses and scores generated commands without executing them.

Six behavior groups, an ownership rejection fixture and a positive control passed normal and ASAN/UBSAN execution with `-ownership`. See `top800_after700_batch1_terminaltooleval_validation.json` for the audited source ranges, 16 production comment tokens, exact compiler revision and hashes. Sanitizer leak detection was disabled.
