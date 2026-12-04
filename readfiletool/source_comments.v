// SPDX-License-Identifier: GPL-3.0-or-later
module readfiletool

// Production comments; source line numbers refer to pinned Rust.

// Rust line 22:
// Resolves the optional `start_line` / `end_line` inputs from the tool schema

// Rust line 23:
// to a concrete 1-indexed, inclusive `(start, end)` line range:

// Rust line 24:
//

// Rust line 25:
// - `start` defaults to 1 and is clamped to `>= 1` (the model occasionally passes

// Rust line 26:
// `0` despite instructions to be 1-indexed).

// Rust line 27:
// - `end` defaults to `u32.MAX` and is clamped to `>= start`, so callers always

// Rust line 28:
// read at least one line even when the model passes `end < start`.

// Rust line 29:
//

// Rust line 30:
// Callers translate this 1-indexed inclusive range to whichever coordinate

// Rust line 31:
// system their slicing API wants (e.g. 0-indexed exclusive row ranges for

// Rust line 32:
// `Buffer.text_for_range`).

// Rust line 39:
// Maximum number of characters displayed per line before truncating.

// Rust line 40:
// Lines exceeding this limit are truncated with [`LINE_TRUNCATION_MARKER`]

// Rust line 41:
// to prevent minified assets, source maps, or long data rows from overflowing

// Rust line 42:
// the model's context window.

// Rust line 45:
// Marker appended to lines that exceed [`MAX_LINE_LEN`].

// Rust line 49:
// Prefixes each line of `text` with its line number in `cat -n` format:

// Rust line 50:
// the line number is right-aligned in a 6-character field, followed by a

// Rust line 51:
// single tab, followed by the line's original content (including its

// Rust line 52:
// trailing newline if present). Numbering starts at `start_line`.

// Rust line 53:
//

// Rust line 54:
// This format matches what the model expects in the edit tool, where the

// Rust line 55:
// line number prefix is `line number + tab` and everything after the tab is

// Rust line 56:
// the actual file content to match.

// Rust line 91:
// Streams `cat -n`-style line-numbered output directly into `output` from an

// Rust line 92:
// iterator of string slices. Chunks do not need to align to line boundaries:

// Rust line 93:
// a single chunk may contain multiple newlines, span multiple lines, or end

// Rust line 94:
// mid-line. This lets callers consume `Buffer.text_for_range`'s `Chunks`

// Rust line 95:
// iterator without materializing the unnumbered text first.

// Rust line 96:
//

// Rust line 97:
// Lines longer than [`MAX_LINE_LEN`] are capped and suffixed with [`LINE_TRUNCATION_MARKER`].

// Rust line 114:
// Writes to a `String` are infallible, so the `Result` can be ignored.

// Rust line 144:
// Read a file under the global skills directory directly via the filesystem,

// Rust line 145:
// bypassing project/worktree resolution. Used for skill resources that live

// Rust line 146:
// outside any worktree.

// Rust line 147:
//

// Rust line 148:
// Skill resources are expected to be plain text (Markdown, scripts, configs).

// Rust line 149:
// Image rendering, the action log, and the buffer-backed outline path are

// Rust line 150:
// intentionally not exercised here — those are project concerns.

// Rust line 167:
// `split_inclusive` keeps each line's terminator attached, so CRLF stays

// Rust line 168:
// CRLF and the trailing newline of the last returned line is preserved —

// Rust line 169:
// matching `Buffer.text_for_range` in the buffer-backed path.

// Rust line 197:
// Reads the content of the given file in the project.

// Rust line 198:
//

// Rust line 199:
// - Never attempt to read a path that hasn't been previously mentioned.

// Rust line 200:
// - For large files, this tool returns a file outline with symbol names and line numbers instead of the full content.

// Rust line 201:
// This outline IS a successful response - use the line numbers to read specific sections with start_line/end_line.

// Rust line 202:
// Do NOT retry reading the same file without line numbers if you receive an outline.

// Rust line 203:
// - Lines longer than 2000 characters are truncated with `... (line truncated to 2000 chars)`.

// Rust line 204:
// Use `grep` or `terminal` to inspect the full content of very long lines.

// Rust line 205:
// - This tool supports reading image files. Supported formats: PNG, JPEG, WebP, GIF, BMP, TIFF.

// Rust line 206:
// Image files are returned as visual content that you can analyze directly.

// Rust line 207:
//

// Rust line 208:
// The only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.

// Rust line 211:
// The relative path of the file to read.

// Rust line 212:
//

// Rust line 213:
// This path should never be absolute, and the first component of the path should always be a root directory in a project, unless it's a global agent skill under `~/.agents/skills`.

// Rust line 214:
//

// Rust line 215:
// <example>

// Rust line 216:
// If the project has the following root directories:

// Rust line 217:
//

// Rust line 218:
// - /a/b/directory1

// Rust line 219:
// - /c/d/directory2

// Rust line 220:
//

// Rust line 221:
// If you want to access `file.txt` in `directory1`, you should use the path `directory1/file.txt`.

// Rust line 222:
// If you want to access `file.txt` in `directory2`, you should use the path `directory2/file.txt`.

// Rust line 223:
// </example>

// Rust line 224:
//

// Rust line 225:
// <example>

// Rust line 226:
// To read a global agent skill file, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill/SKILL.md`.

// Rust line 227:
// </example>

// Rust line 229:
// Optional line number to start reading on (1-based index)

// Rust line 232:
// Optional line number to end reading on (1-based index, inclusive)

// Rust line 309:
// Fast path: if the model passes a path that resolves under the

// Rust line 310:
// global skills directory, read it directly. Global skills live

// Rust line 311:
// outside any worktree, so the standard project-path machinery

// Rust line 312:
// would refuse them.

// Rust line 355:
// Check settings exclusions synchronously

// Rust line 474:
// Check if specific line ranges are provided

// Rust line 484:
// `end` is 1-indexed inclusive; `Point` rows are 0-indexed.

// Rust line 485:
// Using `end` directly as the (exclusive) end row is the

// Rust line 486:
// standard inclusive→exclusive translation, and since

// Rust line 487:
// `resolve_line_range` guarantees `end >= start`, we always

// Rust line 488:
// read at least one line.

// Rust line 491:
// Stream the numbered output directly from the buffer's

// Rust line 492:
// chunk iterator so the unnumbered range is never

// Rust line 493:
// materialized as its own `String`.

// Rust line 509:
// No line ranges specified, so check file size to see if it's too big.

// Rust line 556:
// For outline responses, omit the path tag so the markdown renderer

// Rust line 557:
// does not invoke tree-sitter syntax highlighting against pseudo-code

// Rust line 558:
// outline text. The outline is not valid source for the file's language,

// Rust line 559:
// so highlighting would be both expensive and incorrect.
