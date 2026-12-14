module uicolor

pub fn variant_docs(kind ColorKind) string {
	return match kind {
		.default_color { 'The default text color. Might be known as "foreground" or "primary" in\nsome theme systems.\n\nFor less emphasis, consider using [`Color::Muted`] or [`Color::Hidden`].' }
		.accent { 'A text color used for accents, such as links or highlights.' }
		.conflict { 'A color used to indicate a conflict, such as a version control merge conflict, or a conflict between a file in the editor and the file system.' }
		.created { 'A color used to indicate a newly created item, such as a new file in\nversion control, or a new file on disk.' }
		.custom { 'It is highly, HIGHLY recommended not to use this! Using this color\nmeans detaching it from any semantic meaning across themes.\n\nA custom color specified by an HSLA value.' }
		.debugger { 'A color used for all debugger UI elements.' }
		.deleted { 'A color used to indicate a deleted item, such as a file removed from version control.' }
		.disabled { 'A color used for disabled UI elements or text, like a disabled button or menu item.' }
		.error { 'A color used to indicate an error condition, or something the user\ncannot do. In very rare cases, it might be used to indicate dangerous or\ndestructive action.' }
		.hidden { 'A color used for elements that represent something that is hidden, like\na hidden file, or an element that should be visually de-emphasized.' }
		.hint { 'A color used for hint or suggestion text, often a blue color. Use this\ncolor to represent helpful, or semantically neutral information.' }
		.ignored { 'A color used for items that are intentionally ignored, such as files ignored by version control.' }
		.info { 'A color used for informational messages or status indicators, often a blue color.' }
		.modified { 'A color used to indicate a modified item, such as an edited file, or a modified entry in version control.' }
		.muted { 'A color used for text or UI elements that should be visually muted or de-emphasized.\n\nFor more emphasis, consider using [`Color::Default`].\n\nFor less emphasis, consider using [`Color::Hidden`].' }
		.placeholder { 'A color used for placeholder text in input fields.' }
		.player { 'A color associated with a specific player number.' }
		.selected { 'A color used to indicate selected text or UI elements.' }
		.success { 'A color used to indicate a successful operation or status.' }
		.version_control_added { 'A version control color used to indicate a newly added file or content in version control.' }
		.version_control_conflict { 'A version control color used to indicate conflicting changes that need resolution.' }
		.version_control_deleted { 'A version control color used to indicate a file or content that has been deleted in version control.' }
		.version_control_ignored { 'A version control color used to indicate files or content that is being ignored by version control.' }
		.version_control_modified { 'A version control color used to indicate modified files or content in version control.' }
		.warning { 'A color used to indicate a warning condition.' }
	}
}
