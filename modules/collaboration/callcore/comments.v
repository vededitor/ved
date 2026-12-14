module callcore

// Original production comments from crates/call/src/call_impl/mod.rs.
/// spawn a task in the given context.
/// if another task is spawned before that resolves, or if the OneAtATime itself is dropped, the first task will be cancelled and return Ok(None)
/// otherwise you'll see the result of the task.
/// Singleton global maintaining the user's participation in a room across workspaces.
//TODO: report collaboration error
