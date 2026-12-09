module streamingdiffbench

// Keep fixtures modest because `StreamingDiff` is intentionally stressed here and
// can become very slow on tens of kilobytes of replacement text. These sizes still
// represent realistic `edit_file` old/new text blocks and are large enough to cross
// frame-budget-sized CPU work.
