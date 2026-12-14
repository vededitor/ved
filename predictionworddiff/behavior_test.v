// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module predictionworddiff

fn test_tokenize_code_and_unicode() {
	for input, expected in {
		'hello world': ['hello', ' ', 'world']
		'  multiple   spaces  ': ['  ', 'multiple', '   ', 'spaces', '  ']
		'self.name': ['self', '.', 'name']
		'foo(bar, baz)': ['foo', '(', 'bar', ',', ' ', 'baz', ')']
		'hello_world': ['hello_world']
		'fn();': ['fn', '(', ')', ';']
		'foo_bar123 + baz': ['foo_bar123', ' ', '+', ' ', 'baz']
		'print("hello")': ['print', '(', '"', 'hello', '"', ')']
		'α_中²\t\u2003\n🐍!!': ['α_中²', '\t\u2003\n', '🐍', '!', '!']
	} {
		assert tokenize(&input) == expected
	}
}

fn test_unified_headers_context_and_flush_boundaries() {
	patch := 'diff --git a/x b/x\r\n--- a/x\r\n+++ b/x\r\n@@ -1,3 +1,3 @@\n context\n-old text\n+new text\n more\n\n-gone\n@@ next\n+added'
	assert unified_to_word_diff(&patch) == 'diff --git a/x b/x\n--- a/x\n+++ b/x\n@@ -1,3 +1,3 @@\n context\n[-old-]{+new+} text\n more\n\n[-gone-]\n@@ next\n{+added+}\n'
}

fn test_repeated_tokens_and_multiline_changes() {
	for patch, expected in {
		'': ''
		'-\n+\n': ''
		'-a\n+a\n+': 'a{+\n+}\n'
		'-a\n-\n+b\n+': '[-a-]{+b+}\n'
		'-alpha\n-beta\n+alpha\n+gamma': 'alpha\n[-beta-]{+gamma+}\n'
		'-a b a\n+a a b': 'a {+a +}b[- a-]\n'
		'-x=x+x;\n+x+x=x;': 'x{++x+}=[-x+-]x;\n'
		'-let x = f(1);\n+let y = g(2);': 'let [-x-]{+y+} = [-f-]{+g+}([-1-]{+2+});\n'
	} {
		assert unified_to_word_diff(&patch) == expected
	}
}

fn test_operation_coordinates_and_large_common_runs() {
	old := []string{len: 50000, init: 'x'.to_owned()}
	mut new := old.clone()
	new[23000] = 'y'.to_owned()
	assert diff_tokens(&old, &new) == [
		DiffOp{.equal, 0, 23000, 0, 23000},
		DiffOp{.replace, 23000, 23001, 23000, 23001},
		DiffOp{.equal, 23001, 50000, 23001, 50000},
	]
}
