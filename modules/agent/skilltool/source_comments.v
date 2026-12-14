module skilltool

// Original production commentary, retained with the corresponding source map.
/// XML-escape a string so a malicious skill author cannot break out of the
/// `<skill_content>` envelope (or the `<available_skills>` catalog) by
/// embedding closing tags or attribute terminators in their skill name,
/// description, body, or filenames.
/// Neutralize attempts to break out of the `<skill_content>` envelope by
/// escaping any literal occurrences of the wrapper's tag in `input`. We
/// replace the leading `<` of `<skill_content` (matching both `<skill_content>`
/// and `<skill_content name="...">`) and `</skill_content` (matching both
/// `</skill_content>` and `</skill_content   >`) with `&lt;`. Other markup
/// (e.g. `<details>`, `<summary>`, `<a href="...">`) passes through verbatim,
/// so legitimate Markdown HTML in skill bodies isn't entity-mangled.
/// Render a skill's body wrapped in the `<skill_content>` envelope.
///
/// Used by both model-driven activation (the `skill` tool) and user-driven
/// activation (slash commands), so the model sees the same shape regardless
/// of who initiated the load. Every interpolated value is XML-escaped so a
/// hostile skill body cannot break out of the wrapper by embedding closing
/// tags.
///
/// `body` is the SKILL.md body (read on demand via
/// `agent_skills::read_skill_body`). It's accepted as a parameter rather
/// than stored on `Skill` so that loading N skills costs O(total
/// frontmatter), not O(total file size).
// `write!`/`writeln!` into a `String` are infallible, so `.unwrap()` here
// matches the local precedent (see `list_directory_tool.rs`).
/// Retrieves the content and resources of a skill by name. Use this when a user's request matches a skill's description.
/// The name of the skill to retrieve
/// Pre-rendered `<skill_content>` envelope. The wire format must match
/// what `render_skill_envelope` produces so model-driven and slash-
/// command activation are indistinguishable in the conversation.
/// Resolves the set of currently-available skills for the project this
/// tool is registered against. Called at tool-invocation time (not at
/// thread-build time), so the model can invoke skills that were added to
/// the project after the thread was created.
// The `Read` kind would map to a magnifying-glass icon in the UI,
// which reads as "search" — misleading for a skill activation.
// `Other` maps to the hammer icon, the generic "this is a tool"
// visual, which fits skill activations better.
// Snapshot the current set of skills for this project. Doing
// this each time the tool runs (rather than at thread-build
// time) ensures the model can invoke skills that were added
// after the thread was created.
//
// Capture the skill (cloned) and its SKILL.md path here so we
// can drop the snapshot borrow before suspending across the
// body read and authorization awaits.
// For built-in skills the body is already in memory (compiled
// into the binary). For user skills, read on demand from disk.
// Built-in skills ship with Zed and are trusted by default,
// so they skip the authorization prompt. User-installed skills
// go through the standard Allow-Once / Always-Allow UX.
