// SPDX-License-Identifier: GPL-3.0-or-later
// Doc strings taken from the pinned Rust JsonSchema derive input.
module editfiletool

pub fn input_schema() Schema {
	return Schema{
		name:             'EditFileToolInput'
		description:      "This is a tool for applying edits to an existing file.\n\nBefore using this tool, use the `read_file` tool to understand the file's contents and context.\nTo create a new file or overwrite an existing one with completely new contents, use the `write_file` tool instead.\n\nThe only supported path outside the project is `~/.agents/skills` or a descendant, for global agent skills.\n\n`read_file` prefixes each line of its output with a line number right-aligned in a\n6-character field followed by a single tab, then the line's actual content. When you\nderive `old_text` or `new_text` from that output, strip this prefix and keep only what\ncomes after the tab, preserving the original indentation (tabs and spaces) exactly.\nNever include any part of the line number prefix in `old_text` or `new_text`."
		fields:           [
			FieldSchema{ name: 'path', type_name: 'string', required: true, description: "The full path of the file to edit in the project.\n\nWARNING: When specifying which file path need changing, you MUST start each path with one of the project's root directories, unless it's a global agent skill under `~/.agents/skills`.\n\nThe following examples assume we have two root directories in the project:\n- /a/b/backend\n- /c/d/frontend\n\n<example>\n`backend/src/main.rs`\n\nNotice how the file path starts with `backend`. Without that, the path would be ambiguous and the call would fail!\n</example>\n\n<example>\n`frontend/db.js`\n</example>\n\n<example>\nTo edit a global agent skill file, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill/SKILL.md`.\n</example>" },
			FieldSchema{ name: 'edits', type_name: 'array', required: true, item_reference: 'Edit', description: 'List of edit operations to apply sequentially.\nEach edit finds `old_text` in the file and replaces it with `new_text`.' },
		]
		edit_description: 'A single edit operation that replaces old text with new text\nProperly escape all text fields as valid JSON strings.\nRemember to escape special characters like newlines (`\\n`) and quotes (`"`) in JSON strings.'
		edit_fields:      [
			FieldSchema{ name: 'old_text', type_name: 'string', required: true, description: 'The exact text to find in the file. This will be matched using fuzzy matching\nto handle minor differences in whitespace or formatting.\n\nBe minimal with replacements:\n- For unique lines, include only those lines\n- For non-unique lines, include enough context to identify them' },
			FieldSchema{ name: 'new_text', type_name: 'string', required: true, description: 'The text to replace it with' },
		]
	}
}
