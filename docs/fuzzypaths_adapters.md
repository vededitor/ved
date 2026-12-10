# Fuzzy path adapters (rank 977)

This module translates the complete path matching orchestration and reuses the existing translated fuzzymatcher algorithm. Query normalization, character bags, prefix/separator construction, path-set partitions, cancellation checks, truncation, all ordering tie breaks and relative-ancestor distance are implemented. The final tie break follows the sibling RelPath comparator: a slash sorts before every other byte, so `a/b` sorts before `a-b` before the caller reverses results. Ordinary string ordering would be incorrect here.

Candidate paths retain immutable Arc[string] leases instead of storing Rust RelPath borrows across a host executor boundary. Cloning a candidate shares its path allocation; PathMatch owns its position vector and Arc path/prefix. Candidates returned by PathMatchCandidateSet are owned leases and may outlive a temporary set view. CandidateSet is a complete in-memory implementation of that typed dependency contract.

Ui2BackgroundExecutor supplies CPU capacity. The portable runner executes the source's scoped partitions sequentially; native parallel scheduling is an external UI2 attachment and is not claimed by these checks. All candidates, cancellation state and relative-path references remain borrowed for the full call. Path input is expected to be a normalized relative Unix path, as required by the original RelPath boundary. The Windows query and display-prefix adaptations are performed at the same source boundaries.

The source comment says an unshared ancestor returns usize::MAX, but the source function actually returns remaining component counts plus one. The translation preserves the actual function, including one for identical/empty paths. Unknown distances are separately represented by unknown_distance.
