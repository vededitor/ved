// SPDX-License-Identifier: GPL-3.0-or-later
module agentskills

// Source commentary retained in source order; qualified Rust references refer
// to the equivalent V types and functions in this module.

// Source line 17.
// First segment of the skills directory path: `.agents`.

// Source line 20.
// Second segment of the skills directory path: `skills`.

// Source line 23.
// User-facing display form of the global skills directory path — i.e.

// Source line 24.
// what a human should see in messages and prompts, with the platform's

// Source line 25.
// native path separator and home-directory shorthand.

// Source line 26.
//

// Source line 27.
// Windows doesn't recognize `~` as the home directory, so the env-var

// Source line 28.
// form is used there instead.

// Source line 35.
// Opaque identifier for the project scope a skill was loaded from.

// Source line 36.
//

// Source line 37.
// `agent_skills` is a leaf crate and intentionally does not depend on

// Source line 38.
// `worktree`. Callers (e.g. the `agent` crate) construct these from

// Source line 39.
// `worktree::WorktreeId::to_usize()` and recover the original ID via

// Source line 40.
// `worktree::WorktreeId::from_usize()` when needed.

// Source line 44.
// Cap on concurrent filesystem operations during skill discovery and loading.

// Source line 45.
// Without this bound, a `.agents/skills` directory containing thousands of

// Source line 46.
// entries would fan out an equally large number of concurrent OS-level I/O

// Source line 47.
// operations, potentially exhausting file descriptors or stalling the app.

// Source line 50.
// Maximum size for a single SKILL.md file (100KB)

// Source line 53.
// Maximum total size for skill descriptions in system prompt (50KB)

// Source line 56.
// The name of the skill definition file

// Source line 93.
// Returns `None` for a warning this version doesn't know about.

// Source line 106.
// Represents a loaded skill with all its metadata and content.

// Source line 112.
// Absolute path to the skill directory

// Source line 114.
// Absolute path to the SKILL.md file

// Source line 116.
// Non-fatal issues found while loading this skill.

// Source line 118.
// When `true`, this skill is hidden from the model's catalog and the

// Source line 119.
// `skill` tool refuses to load it. The user can still invoke it as a

// Source line 120.
// slash command.

// Source line 122.
// For built-in skills whose content is compiled into the binary,

// Source line 123.
// this holds the full SKILL.md body so the skill tool can serve it

// Source line 124.
// without a filesystem read.

// Source line 148.
// Only global skills are sent over the wire.

// Source line 167.
// Indicates where a skill was loaded from.

// Source line 170.
// Compiled into the Zed binary. These are always available and have

// Source line 171.
// the lowest override priority (global and project-local skills can

// Source line 172.
// shadow them).

// Source line 174.
// From ~/.agents/skills/

// Source line 176.
// From {project}/.agents/skills/

// Source line 184.
// Precedence for resolving same-named skills. Higher values shadow

// Source line 185.
// lower ones: `ProjectLocal` > `Global` > `BuiltIn`. Two sources

// Source line 186.
// returning equal precedence (e.g. two project-local skills from

// Source line 187.
// different worktrees) leave the winner up to the caller, which by

// Source line 188.
// convention keeps the first one in iteration order.

// Source line 189.
//

// Source line 190.
// Adding a new `SkillSource` variant should be a one-line change

// Source line 191.
// here — every consumer routes through this method so the hierarchy

// Source line 192.
// stays in sync.

// Source line 201.
// Scope prefix used in the `/<prefix>:<name>` slash-command

// Source line 202.
// syntax that the autocomplete popup inserts. Global skills use

// Source line 203.
// an empty prefix (so the inserted text is `/:<name>`), and

// Source line 204.
// project-local skills use their worktree root name (so the

// Source line 205.
// inserted text is `/<worktree>:<name>`).

// Source line 206.
//

// Source line 207.
// Using an empty prefix for globals rather than a literal

// Source line 208.
// `global` means a worktree literally named `global` is no

// Source line 209.
// longer ambiguous with the global source: the global skill is

// Source line 210.
// invoked as `/:<name>`, and the worktree's skill is invoked as

// Source line 211.
// `/global:<name>`. The two grammars never collide on the

// Source line 212.
// inserted text.

// Source line 213.
// Human-readable label for this source, used in the UI to

// Source line 214.
// distinguish skills from different origins.

// Source line 234.
// Whether this source matches the given scope qualifier from a

// Source line 235.
// `/<scope>:<name>` slash command. The empty scope is reserved

// Source line 236.
// for global skills; non-empty scopes match a project-local

// Source line 237.
// skill whose worktree root name equals the scope.

// Source line 238.
//

// Source line 239.
// Hand-typed `/global:<name>` is NOT treated as an alias for

// Source line 240.
// `/:<name>`. It looks for a project-local skill from a worktree

// Source line 241.
// named `global` and fails if none exists. The popup always

// Source line 242.
// inserts the unambiguous form (`/:<name>` for globals), so this

// Source line 243.
// strictness only affects users typing by memory.

// Source line 254.
// App-wide index of loaded skills, published by NativeAgent and read

// Source line 255.
// by any UI that needs to display the skill list (e.g. Settings UI).

// Source line 258.
// From this machine's `~/.agents/skills`.

// Source line 260.
// From each remote project's machine, keyed by the project's entity id.

// Source line 274.
// Rescan skill agent skill directories when skills are created or modified via UI

// Source line 279.
// Just the frontmatter, used for parsing

// Source line 288.
// Minimal skill info for system prompt.

// Source line 289.
//

// Source line 290.
// `Serialize` is required for handlebars rendering of the system prompt

// Source line 291.
// template (see `ProjectContext` in `prompt_store`). `PartialEq, Eq` lets

// Source line 292.
// the agent compare freshly-built `ProjectContext`s and skip pushing an

// Source line 293.
// unchanged value through the project_context entity (which would

// Source line 294.
// otherwise look like a system-prompt change to the model and invalidate

// Source line 295.
// the API's prompt cache).

// Source line 300.
// Absolute path to the SKILL.md file, so the model can resolve

// Source line 301.
// references relative to the skill's directory when reading bundled

// Source line 302.
// resources.

// Source line 316.
// Error that occurred while loading a skill

// Source line 347.
// Parse the frontmatter of a SKILL.md file into a `Skill` struct.

// Source line 348.
//

// Source line 349.
// The file must have YAML frontmatter between `---` delimiters containing

// Source line 350.
// `name` and `description` fields. The body (everything after the closing

// Source line 351.
// `---`) is intentionally NOT returned — it's read on demand via

// Source line 352.
// `read_skill_body` when the skill is actually being materialized for the

// Source line 353.
// model, so we don't pay N × body-size in memory for N skills.

// Source line 354.
//

// Source line 355.
// `content` only needs to contain bytes up through the closing `---`; any

// Source line 356.
// trailing body bytes are ignored.

// Source line 381.
// Extract the YAML frontmatter and body from a SKILL.md file without

// Source line 382.
// validating the metadata fields.

// Source line 394.
// Parse and validate the YAML frontmatter and body from a SKILL.md file.

// Source line 442.
// Find every candidate closing `---` line: a line consisting EXACTLY of

// Source line 443.
// `---` (followed by `\n`, `\r\n`, or EOF) at column 0, excluding the

// Source line 444.
// opening line itself. The opener occupies bytes 0..(first line ending),

// Source line 445.
// and our scan starts after each `\n`, so the opener is naturally skipped.

// Source line 446.
//

// Source line 447.
// For each candidate we record the byte position right after its line

// Source line 448.
// ending; that's both where the YAML stream slice ends and where the body

// Source line 449.
// begins.

// Source line 474.
// Line is something like `---trailing` or `----`; not a candidate.

// Source line 484.
// Try each candidate in order: slice content up through the candidate's

// Source line 485.
// terminator and ask `serde_yaml_ng` to parse it as a YAML stream. If the

// Source line 486.
// first document deserializes into `SkillMetadata`, that candidate is the

// Source line 487.
// real closer. Otherwise an earlier candidate may have cut the YAML in the

// Source line 488.
// middle of a scalar / quoted string; try the next one.

// Source line 507.
// Maximum length for a valid skill name. Mirrors the upper bound enforced

// Source line 508.
// by [`validate_name`].

// Source line 511.
// Maximum recommended length (in Unicode scalar values) for a skill description. The

// Source line 512.
// create-skill UI enforces this as a hard limit, while the loader emits a

// Source line 513.
// warning and still loads longer descriptions.

// Source line 516.
// Convert an arbitrary human-readable string into a valid skill name, or

// Source line 517.
// return `None` if no valid name can be produced (e.g. the input contains

// Source line 518.
// no ASCII alphanumeric characters at all).

// Source line 519.
//

// Source line 520.
// The transformation:

// Source line 521.
//

// Source line 522.
// 1. Replaces each `&` with the word `and` (with separators on either

// Source line 523.
// side), so titles like "rock & roll" or "AT&T" round-trip something

// Source line 524.
// meaningful (`rock-and-roll`, `at-and-t`) rather than dropping the

// Source line 525.
// `&` and silently mashing the neighbours together.

// Source line 526.
// 2. ASCII-lowercases every ASCII letter.

// Source line 527.
// 3. Replaces each space with `-`. Existing `-` characters are kept.

// Source line 528.
// 4. **Drops** every other non-alphanumeric character entirely (NOT

// Source line 529.
// replaced with a dash). So `foo!bar` slugifies to `foobar`, not

// Source line 530.
// `foo-bar` — only word boundaries the user actually wrote (spaces)

// Source line 531.
// become dashes.

// Source line 532.
// 5. Collapses runs of `-` into a single `-`.

// Source line 533.
// 6. Trims leading and trailing `-`.

// Source line 534.
// 7. Truncates to [`MAX_SKILL_NAME_LEN`] bytes (then re-trims trailing `-`

// Source line 535.
// in case the truncation landed on one).

// Source line 536.
//

// Source line 537.
// The result, if `Some`, always satisfies [`validate_name`].

// Source line 539.
// Substitute `&` with `-and-` BEFORE the per-character pass; the

// Source line 540.
// existing dash-collapsing and edge-trimming logic then handles the

// Source line 541.
// boundary cases (`foo & bar`, `&foo`, `foo&`, `&&`, etc.) for free.

// Source line 544.
// suppress a leading `-`

// Source line 551.
// Drop the character entirely — and importantly, do NOT touch

// Source line 552.
// `last_was_dash`. That way `foo!bar` stays one run of

// Source line 553.
// alphanumerics (`foobar`) rather than getting a fake

// Source line 554.
// separator inserted (`foo-bar`).

// Source line 580.
// Validate a skill name against the rules enforced by both the loader

// Source line 581.
// and the create-skill UI.

// Source line 582.
//

// Source line 583.
// Rules:

// Source line 584.
// * non-empty

// Source line 585.
// * at most [`MAX_SKILL_NAME_LEN`] bytes

// Source line 586.
// * ASCII lowercase letters, digits, and hyphens only

// Source line 587.
// * must not start or end with a hyphen — [`slugify_skill_name`]

// Source line 588.
// already guarantees this for its output, so requiring it in the

// Source line 589.
// validator keeps hand-written `SKILL.md` files consistent with

// Source line 590.
// slugifier output

// Source line 591.
//

// Source line 592.
// Error messages are returned as `&'static str` (interpolated at

// Source line 593.
// compile time via `formatcp!`) so that UI surfaces can store them in

// Source line 594.
// `Option<&'static str>` fields without allocating, and loader callers

// Source line 595.
// can convert them to `anyhow::Error` via `anyhow::Error::msg`.

// Source line 617.
// Validate a skill description against the strict rules enforced by the

// Source line 618.
// create-skill UI and imported/shared skill parsing.

// Source line 652.
// Sort by path so name-conflict resolution in `apply_skill_overrides`

// Source line 653.
// is deterministic — `fs.read_dir` order is filesystem-dependent.

// Source line 669.
// Find every `<skills_root>/<name>/SKILL.md` directly under `directory`.

// Source line 670.
//

// Source line 671.
// Discovery is intentionally one level deep: a skill is the immediate

// Source line 672.
// child directory of the skills root, and `SKILL.md` is the file that

// Source line 673.
// names it. See `crates/agent_skills/README.md` for why we don't recurse.

// Source line 706.
// Read `skill_file_path` from disk and parse its frontmatter. The

// Source line 707.
// SKILL.md body is parsed away by `parse_skill_frontmatter` and not

// Source line 708.
// surfaced here; it's re-read on demand via `read_skill_body` when a

// Source line 709.
// skill is actually being loaded for the model.

// Source line 710.
//

// Source line 711.
// We load the whole file in one go rather than streaming up to the

// Source line 712.
// closing `---`. `MAX_SKILL_FILE_SIZE` is 100KB and the metadata check

// Source line 713.
// below caps the worst case at that, so the peak transient cost is

// Source line 714.
// trivially small (≤ `MAX_SKILL_FILE_SIZE` × `SKILL_IO_CONCURRENCY`).

// Source line 720.
// Short-circuit on oversized files before reading any of their

// Source line 721.
// contents, so a stray multi-GB file named `SKILL.md` can't OOM the

// Source line 722.
// app. If metadata is unavailable, refuse to read.

// Source line 756.
// Read the body of a SKILL.md from disk — everything after the closing

// Source line 757.
// `---`. Called only when a skill is being materialized for the model

// Source line 758.
// (via `SkillTool` or a slash invocation). The body is intentionally

// Source line 759.
// NOT kept in memory between materializations.

// Source line 785.
// Content of the built-in `create-skill` SKILL.md, embedded at compile time.

// Source line 788.
// Returns the set of skills that are compiled into the Zed binary.

// Source line 797.
// Parse a built-in skill from its embedded SKILL.md content. The skill

// Source line 798.
// gets a synthetic `<built-in>` path since it doesn't live on disk.

// Source line 819.
// All built-in skills as `(name, raw_content)` pairs. Used by

// Source line 820.
// `builtin_skill_content` to serve the full SKILL.md without disk I/O.

// Source line 823.
// Look up the full embedded content of a built-in skill by its

// Source line 824.
// synthetic file path. Returns `None` if the path doesn't match any

// Source line 825.
// built-in skill.

// Source line 833.
// Returns the global skills directory: `~/.agents/skills`.

// Source line 834.
//

// Source line 835.
// Other agents (e.g. Claude Code) already write skill files into this

// Source line 836.
// location, so a Zed installation may have skills here even before the

// Source line 837.
// rest of Zed's skills support ships.

// Source line 838.
//

// Source line 839.
// Tests see the real home directory here, so they should resolve this path

// Source line 840.
// against their own `FakeFs` instance rather than the real filesystem.

// Source line 847.
// Watches a skills directory and calls `on_change` once per batch of changes,

// Source line 848.
// until `on_change` returns `false` or the events stop. Returns `true` when it

// Source line 849.
// stopped because `skills_dir` itself was removed.

// Source line 859.
// Linux's inotify backend is non-recursive, so a watch on

// Source line 860.
// `skills_dir` only fires for direct children. Skill discovery

// Source line 861.
// is intentionally one level deep (`<skills_dir>/<skill>/SKILL.md`),

// Source line 862.
// so we only register watches on each immediate child directory

// Source line 863.
// and deliberately do NOT recurse: a stray `node_modules`,

// Source line 864.
// `target`, or `.git` inside a skill folder would otherwise

// Source line 865.
// register watches for tens of thousands of subdirectories.

// Source line 866.
// These per-child adds are cheap no-ops on macOS/Windows where

// Source line 867.
// the OS-level watch is already recursive.

// Source line 880.
// When a new immediate child directory of `skills_dir` is

// Source line 881.
// created, add a single watch for it so changes to its

// Source line 882.
// `SKILL.md` are observed on Linux. We intentionally do not

// Source line 883.
// recurse into the new directory — skill discovery is only

// Source line 884.
// one level deep.

// Source line 908.
// Serialize the SKILL.md file to disk at `<skills_dir>/<name>/SKILL.md`.

// Source line 909.
//

// Source line 910.
// Refuses to overwrite an existing directory at `<skills_dir>/<name>`. The

// Source line 911.
// caller surfaces the resulting error to the user, who picks a different

// Source line 912.
// name.

// Source line 957.
// Without this check, creating the directory fails with a vague "File exists" error.

// Source line 993.
// Project-local skills live at this path relative to a worktree root,

// Source line 994.
// e.g. `<worktree>/.agents/skills/<skill>/SKILL.md`.

// Source line 999.
// Returns `true` if `path` looks like it points into an agent skills

// Source line 1000.
// directory — i.e. it contains `AGENTS_DIR_NAME` immediately followed by

// Source line 1001.
// `SKILLS_DIR_NAME` as two consecutive path components, anywhere in the

// Source line 1002.
// path. Comparison is case-insensitive so it agrees with classifiers

// Source line 1003.
// that canonicalize against `~/.agents/skills` on case-insensitive

// Source line 1004.
// filesystems (macOS/Windows by default).

// Source line 1005.
//

// Source line 1006.
// The path arriving here can be any of:

// Source line 1007.
//

// Source line 1008.
// 1. Bare relative-to-worktree-root: `.agents/skills/...`

// Source line 1009.
// 2. Worktree-name prefixed:         `<worktree>/.agents/skills/...`

// Source line 1010.
// 3. Absolute:                       `/path/to/worktree/.agents/skills/...`

// Source line 1011.
//

// Source line 1012.
// Any-depth matching has a known cost: a `.agents/skills` directory

// Source line 1013.
// nested inside vendored sources (e.g. `vendor/x/.agents/skills/...`)

// Source line 1014.
// would also be flagged. We accept that as the safer-failing direction —

// Source line 1015.
// an extra confirmation prompt for a vendored file is annoying, while

// Source line 1016.
// silently letting the agent overwrite a `.agents/skills` tree the user

// Source line 1017.
// didn't expect to be touched is unsafe.

// Source line 1034.
// The `zed://` scheme used by share links.

// Source line 1036.
// The host (the part after `zed://`) that identifies a skill share link.

// Source line 1038.
// The query parameter that carries the embedded `SKILL.md` payload.

// Source line 1041.
// The `zed://` deep-link prefix for a shared skill. Opening a link with this

// Source line 1042.
// prefix prompts the recipient to review and install the embedded skill.

// Source line 1046.
// Build a shareable `zed://skill?data=…` link that fully embeds the given

// Source line 1047.
// `SKILL.md` file contents.

// Source line 1048.
//

// Source line 1049.
// The contents are base64url-encoded (no padding) so the link is

// Source line 1050.
// self-contained and URL-safe: the recipient doesn't need the skill to be

// Source line 1051.
// hosted anywhere. Recover the contents with [`decode_skill_share_link`].

// Source line 1062.
// Recover the `SKILL.md` contents embedded in a `zed://skill?data=…` link

// Source line 1063.
// produced by [`encode_skill_share_link`].
