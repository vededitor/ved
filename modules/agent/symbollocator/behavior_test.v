module symbollocator

fn test_utf8_symbol_offset() {
    chars := 'π foo foo'.runes()
    needle := 'foo'
    offset := find_in_char_iter(&chars, &needle) or { panic('missing symbol') }
    assert offset == 3
}
