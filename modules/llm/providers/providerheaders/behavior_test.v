module providerheaders

fn test_header_validation() {
    name := 'X-Trace-Id'
    invalid_name := 'bad name'
    value := 'one\t two'
    invalid_value := 'bad\nvalue'
    assert valid_header_name(&name)
    assert !valid_header_name(&invalid_name)
    assert valid_header_value(&value)
    assert !valid_header_value(&invalid_value)
}
