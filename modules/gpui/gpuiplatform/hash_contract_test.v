// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals
module gpuiplatform

// Expected values come from the pinned crates' published vectors/reference,
// independently of hashes.v. See docs/gpui_platform_hash_vectors.json.
fn check_image_hash_contract(bytes []u8, expected u64) {
	assert image_bytes_hash(&bytes) == expected
}

fn test_image_hash_matches_rustc_hash_vec_length_prefix() {
	check_image_hash_contract([]u8{}, u64(17606491139363777937))
	check_image_hash_contract([u8(0)], u64(34602214091847315))
	check_image_hash_contract([u8(0), 0, 0, 0, 0, 0], u64(2729738797713975972))
	check_image_hash_contract([u8(1)], u64(508460150798316539))
	check_image_hash_contract([u8(2)], u64(18262537776140674963))
	check_image_hash_contract('uwu'.bytes(), u64(9372945370354300429))
	check_image_hash_contract('These are some bytes for testing rustc_hash.'.bytes(),
		u64(3941419995340410626))
}

fn check_clipboard_hash_contract(text string, expected u64) {
	assert clipboard_text_hash(&text) == expected
}

fn test_clipboard_hash_matches_seahash_with_rust_string_terminator() {
	check_clipboard_hash_contract('', u64(7729016964490111755))
	check_clipboard_hash_contract('a', u64(1515705590392830912))
	check_clipboard_hash_contract('abcdefg', u64(3877245609153461018))
	check_clipboard_hash_contract('abcdefgh', u64(9469574078624460913))
	check_clipboard_hash_contract('to be or not to be', u64(9166189538196251707))
	check_clipboard_hash_contract('0123456789abcdef0123456789abcdef',
		u64(11326463067671661109))
	check_clipboard_hash_contract('Привет 🌍', u64(9764468557346414298))
}
