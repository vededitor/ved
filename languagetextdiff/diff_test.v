module languagetextdiff
import sync.arc
fn test_token_boundaries_and_scope() {
	text := '   one\n two...三()'
	options := default_options()
	assert tokenize(&text,&options)==['   ','one','\n ','two','...','三','(',')']
	custom := DiffOptions{language_scope:arc.new(LanguageScope{word_characters:'-'})}
	compound := 'one-two'
	assert tokenize(&compound,&custom)==['one-two']
	chars := 'é界'
	assert tokenize_chars(&chars)==['é','界']
}
fn test_unified_context_offsets_and_empty_ranges() {
	old := 'a\nb\nc\nd\ne\nf\ng\nh\n'
	new := 'a\nB\nc\nd\ne\nf\nG\nh\n'
	assert unified_diff_with_context(&old,&new,10,20,1)=='@@ -11,3 +21,3 @@\n a\n-b\n+B\n c\n@@ -16,3 +26,3 @@\n f\n-g\n+G\n h\n'
	empty := ''
	one := 'new'
	assert unified_diff(&empty,&one)=='@@ -1,0 +1,1 @@\n+new\n'
	assert unified_diff(&old,&old)==''
	crlf := 'a\r\nb\r'
	assert source_lines(&crlf)==['a','b\r']
}
fn test_text_word_refinement_and_cutoff() {
	old := 'hello world\n'
	new := 'hello there\n'
	edits := text_diff(&old,&new)
	assert edits.len==1
	assert edits[0].range==Range{6,11}
	assert *edits[0].replacement.get()=='there'
	coarse := text_diff_with_options(&old,&new,DiffOptions{max_word_diff_len:1})
	assert coarse.len==1 && coarse[0].range==Range{0,12}
	assert *coarse[0].replacement.get()=='hello there\n'
	ranges := word_diff_ranges(&old,&new,default_options())
	assert ranges.old==[Range{6,11}] && ranges.new==[Range{6,11}]
}
fn test_char_views_and_terminal_newline_changes() {
	old := 'a界z'
	new := 'aβz'
	edits := char_diff(&old,&new)
	assert edits.len==1 && edits[0].range==Range{1,4}
	assert *edits[0].replacement()=='β'
	a := 'same'
	b := 'same\n'
	rows := line_diff(&a,&b)
	assert rows.len==1 && rows[0].before==Range{0,1} && rows[0].after==Range{0,1}
}
struct FakePatchEngine {}
fn (_ &FakePatchEngine) parse(text &string) !Patch { if *text=='bad' {return error('invalid')};return Patch{text:text.clone()} }
fn (_ &FakePatchEngine) reverse(patch Patch) Patch {return Patch{text:patch.text.clone(),reversed:!patch.reversed}}
fn (_ &FakePatchEngine) apply(base &string,patch &Patch) !string {if patch.reversed {return base.replace('new','old')};return base.replace('old','new')}
fn test_patch_adapter_parse_context_and_reverse() {
	engine:=FakePatchEngine{}
	old:='old';new:='new';patch:='valid'
	assert apply_diff_patch(&old,&patch,&engine) or {panic(err)}=='new'
	assert apply_reversed_diff_patch(&new,&patch,&engine) or {panic(err)}=='old'
	bad:='bad'
	if _:=apply_diff_patch(&old,&bad,&engine) {assert false} else {assert err.msg()=='Failed to parse patch: invalid'}
}
