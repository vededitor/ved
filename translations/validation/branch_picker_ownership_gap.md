# Optional borrowed projection limitation

The initial translation exposed Rust's `Entry::as_branch` projection through an
explicit V receiver lifetime:

```v
pub fn (entry &'a Entry) as_branch['a]() ?&'a Branch {
    if entry.kind == .branch { return &entry.branch }
    return none
}
```

The following negative probe against that implementation was **accepted**, with
exit status 0 and no diagnostic, by the unmodified V compiler at
`1c628f974fe710dfee5afe7712f96834e50b2dfe`:

```v
module main
import branchpicker
fn invalid_branch() &branchpicker.Branch {
    entry := branchpicker.Entry{
        branch: branchpicker.Branch{ref_name: 'refs/heads/topic'.to_owned()}
    }
    branch := entry.as_branch() or { panic('missing branch') }
    return branch // This must not escape its local owner.
}
fn main() {}
```

The invocation used `-ownership -gc none -cc gcc -nocache -no-parallel
-no-skip-unused -check`, with the project and standard library in `-path`. This was
an observed compiler limitation, not a successful ownership rejection. The test was
not executed, and this result does not establish that the escaped reference is safe.

The public translation now returns `?Branch` from `Entry.as_branch`, cloning the
branch into independently owned storage while borrowing the Entry receiver. This
preserves the optional branch projection and prevents the dangling-reference path.
It adds a snapshot allocation compared with Rust's borrowing accessor. No production
callback or sorting path depends on the removed borrowed return.

The replacement negative fixture `snapshot_move.v.txt` checks that consuming this
snapshot prevents reuse. The positive fixture returns the snapshot from a function
whose local Entry has dropped and then reads it. The other negative fixtures retain
the unique delegate/task move and live-borrow checks. The historical probe above is
preserved separately and excluded from successful rejection counts.
