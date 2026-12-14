module applycodeactiontool

fn test_checked_action_index() ! {
    index := checked_index(3, 3)!
    assert index == 2
}

fn test_zero_action_index_rejected() {
    checked_index(0, 3) or { return }
    assert false
}
