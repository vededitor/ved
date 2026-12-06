module vimdelete

// Original production commentary, retained with the corresponding source map.
// When deleting line-wise, we always want to delete a newline.
// If there is one after the current line, it goes; otherwise we
// pick the one before.
// Fixup cursor position after the deletion
// Emulates behavior in vim where if we expanded backwards to include a newline
// the cursor gets set back to the start of the line
// Emulates behavior in vim where after deletion the cursor should try to move
// to the same column it was before deletion if the line is not empty or only
// contains whitespace
// If expanded range contains only newlines and
// the object is around or sentence, expand to include a newline
// at the end or start
// Does post-processing for the trailing newline and EOF
// when not cancelled.
// EOF check should be done before including a trailing newline.
// Fixup cursor position after the deletion
