# Rules-to-skills migration

This is the GPL-3.0-or-later production translation of rank 375, `crates/prompt_store/src/rules_to_skills_migration.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 19 production functions and their exact original comments are mapped; the trailing inline Rust tests are outside the ranked production scope.

## Preserved behavior

Non-default user rules become global skills with model invocation disabled. Default user rules and customized built-in prompts become AGENTS.md sections, with customized built-ins first. Untitled rules, failed loads, invalid slugs and unchanged built-ins are skipped. Unicode whitespace trimming matches Rust. The pure sibling slugifier also preserves ampersand expansion, ASCII-only filtering, dash collapsing and the 64-byte limit.

Existing complete skill contents and parsed instruction bodies prevent duplicate skills. Name collisions choose the first free directory from the base slug through suffix 1000; differing existing skills are never overwritten. AGENTS.md migration preserves existing trimmed content, skips already-present sections, and reports only indices actually appended. A write failure reports no appended names.

The result KVP is written before the done KVP. Their errors are logged independently, preserving the source's behavior even when the first persistence write fails. Done detection tests key presence. Startup uses both the persistent flag and one process-wide atomic CAS guard; explicit reruns bypass those guards. The process guard stays claimed after failed startup attempts, as in Rust.

## Ownership and native boundaries

`sync.arc.Arc` holds the filesystem, key-value store and migration services. Spawned V tasks receive those owners by move. The source's GPUI task returns are represented by `thread !MigrationResult`, including detached error logging. Native callbacks must therefore be safe to call from those threads. Task results, metadata, rule vectors, strings and deduplication maps retain V ownership tracking. Path/text/byte parameters are immutable borrows.

`FsServices`, `KvpServices`, `PromptStoreServices`, `load_prompt_store` and `parse_skill_body` are explicit placeholders for missing sibling modules and native APIs. Connect `parse_skill_body` to the complete agent-skills YAML frontmatter parser: a failed parse contributes only complete-file deduplication, matching the source's invalid-file path. The default effectful callbacks report unavailable services. These placeholders do not provide live filesystem/database integration by themselves.

## Validation

The latest unmodified V compiler is required:

```sh
v -ownership -enable-globals -no-parallel -cc gcc -gc none -no-skip-unused -shared rulesskillsmigration
v -ownership -enable-globals -no-parallel -cc gcc -gc none test rulesskillsmigration
```

The focused suite covers formatting, Unicode trimming, slugification, idempotency, native write failures, body/file deduplication, collision suffixes, full migration ordering, persistence ordering/failure behavior, startup guards and a real spawned forced rerun. Ownership controls cover moved results, immutable borrowing, explicit clones and shared Arc identity. All production declarations, 8 behavior test functions, the negative ownership fixture and the positive control passed with unmodified V 0.5.2 d2f35cf, source revision `d2f35cf92381fa807eb2fb89546d975ba4397d34`. Source/function/comment audit also passed.
