module vimincrement
fn test_decimal_wrap_sign_padding() {
	literal_2 := '0009'
	assert increment_decimal_string(&literal_2,1)=='0010'
	literal_3 := '001'
	assert increment_decimal_string(&literal_3,-2)=='-001'
	literal_4 := '-001'
	assert increment_decimal_string(&literal_4,2)=='001'
	literal_5 := '18446744073709551615'
	assert increment_decimal_string(&literal_5,1)=='-18446744073709551615'
	literal_6 := '18446744073709551616'
	assert increment_decimal_string(&literal_6,1)=='18446744073709551615'
	literal_7 := '-00'
	assert increment_decimal_string(&literal_7,0)=='00'
}
fn test_radix_and_toggle_case() {
	literal_10 := '00FF'
	assert increment_hex_string(&literal_10,1)=='0100'
	literal_11 := '00ff'
	assert increment_hex_string(&literal_11,1)=='0100'
	literal_12 := 'fF'
	assert increment_hex_string(&literal_12,1)=='100'
	literal_13 := '0000'
	assert increment_binary_string(&literal_13,-1)=='1'.repeat(64)
	literal_14 := '1111'
	assert increment_binary_string(&literal_14,1)=='10000'
	literal_15 := 'TRUE'
	assert increment_toggle_string(&literal_15)=='FALSE'
	literal_16 := 'Yes'
	assert increment_toggle_string(&literal_16)=='No'
	literal_17 := 'oFf'
	assert increment_toggle_string(&literal_17)=='on'
	literal_18 := 'unknown'
	assert increment_toggle_string(&literal_18)=='unknown'
}
fn test_target_unicode_dates_versions_and_range() {
	cases := [
		Snapshot{text:'0.81.46'}, Snapshot{text:'2025-05-10'}, Snapshot{text:'α界 009'}, Snapshot{text:'first\n12'}, Snapshot{text:'0xff'}, Snapshot{text:'111..2'}, Snapshot{text:'TRUE'}
	]
	columns := [3,6,7,0,3,4,1]
	rows := [0,0,0,1,0,0,0]
	values := ['81','-05','009','12','ff','2','TRUE']
	for i in 0..cases.len {
		p := Point{rows[i],columns[i]}
		got := find_target(&cases[i],p,p,false) or { panic('target missing at ${i}') }
		assert got.text == values[i]
	}
	snapshot := Snapshot{text:'a 12 b 45'}
	got := find_target(&snapshot,Point{0,2},Point{0,3},true) or { panic('missing') }
	assert got.text=='1'
	assert find_target(&snapshot,Point{0,0},Point{0,1},true)==none
}
fn test_numeric_prefix_edges() {
	literal_38 := '0x'
	assert is_numeric_string(&literal_38)
	literal_39 := '--0B101'
	assert !is_numeric_string(&literal_39)
	single_prefix := '-0B101'
	assert is_numeric_string(&single_prefix)
	literal_40 := '-'
	assert !is_numeric_string(&literal_40)
	literal_41 := '1.2'
	assert !is_numeric_string(&literal_41)
	literal_42 := '0b2'
	assert !is_numeric_string(&literal_42)
	literal_43 := '10'
	assert should_use_lowercase(&literal_43)
	literal_44 := 'AB'
	assert !should_use_lowercase(&literal_44)
}
