module vimchange

// Original production commentary, retained with the corresponding source map.
// Some motions ignore failure when switching to normal mode
// We are swapping to insert mode anyway. Just set the line end clipping behavior now
// We are swapping to insert mode anyway. Just set the line end clipping behavior now
// From the docs https://vimdoc.sourceforge.net/htmldoc/motion.html
// Special case: "cw" and "cW" are treated like "ce" and "cE" if the cursor is
// on a non-blank.  This is because "cw" is interpreted as change-word, and a
// word does not include the following white space.  {Vi: "cw" when on a blank
// followed by other blanks changes only the first blank; this is probably a
// bug, because "dw" deletes all the blanks}
