module profileractions

fn test_action_duration() {
    timing := ActionTiming{name: 'example', start: 100, end: 200100}
    assert timing.duration() == 200000
}
