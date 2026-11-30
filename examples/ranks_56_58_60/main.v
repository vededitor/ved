module main

import bufferdiff
import contextmenu
import gpuilist

fn main() {
	$if !ownership ? {
		$compile_error('ranks 56, 58 and 60 require V -ownership')
	}
	println(bufferdiff.example_summary())
	println(contextmenu.example_summary())
	println(gpuilist.example_summary())
}
