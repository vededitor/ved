module agentoutline

fn test_first_kb_preserves_utf8() {
    input := 'a'.repeat(1023) + 'é'
    result := first_kb(&input)
    assert result.len == 1023
    assert result == 'a'.repeat(1023)
}
