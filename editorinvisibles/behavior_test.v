// vtest vflags: -ownership
module editorinvisibles
fn test_control_and_joiner() {
	assert is_invisible(rune(0))
	assert !is_invisible(rune(9))
	assert is_invisible(rune(0x200d))
	assert !is_invisible(rune(0x3000))
	assert replacement(rune(0x200d))==none
	r:=replacement(rune(0x7f)) or {panic('missing replacement')}
	assert r==rune(0x2421)
}
fn test_grapheme_boundaries() {
	text:='áb'
	assert is_standalone_grapheme(&text,0,3)
	assert !is_standalone_grapheme(&text,0,1)
}
