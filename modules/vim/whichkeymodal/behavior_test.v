module whichkeymodal

fn test_layout_limits() {
    limits := layout_limits(1200, 800, 24)
    assert limits.max_width == 480
    assert limits.max_height == 320
    assert limits.bottom_offset == 40
}
