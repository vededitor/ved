module deletepathtool

pub interface SenderOperation { mut: send(path ProjectPath) ! }
pub interface ReceiverOperation { mut: next_path() ?ProjectPath }
pub struct PathSender implements Owned, Drop { mut: operations []SenderOperation }
pub struct PathReceiver implements Owned, Drop { mut: operations []ReceiverOperation }
pub struct PathChannel implements Owned { mut: senders []PathSender receivers []PathReceiver }

pub fn path_channel(sender SenderOperation, receiver ReceiverOperation) PathChannel {
	return PathChannel{senders: [PathSender{operations: [sender]}], receivers: [PathReceiver{operations: [receiver]}]}
}
fn (mut sender PathSender) drop() { sender.operations = []SenderOperation{} }
fn (mut receiver PathReceiver) drop() { receiver.operations = []ReceiverOperation{} }
pub fn (mut sender PathSender) send(path ProjectPath) ! { sender.operations[0].send(path)! }
pub fn (mut receiver PathReceiver) next_path() ?ProjectPath { return receiver.operations[0].next_path() }

pub struct TraversalWork implements Owned {
	project_path ProjectPath
	snapshot WorktreeSnapshot
mut:
	sender PathSender
}

pub fn execute_traversal(work TraversalWork) ! {
	mut owner := work
	mut traversal := owner.snapshot.traverse_from_path(true, false, false, owner.project_path.path.get())
	for {
		if entry := traversal.next_entry() {
			if !entry.path.get().starts_with(owner.project_path.path.get()) { break }
			owner.sender.send(ProjectPath{worktree_id: owner.project_path.worktree_id, path: entry.path.clone()}) or {
				drop_owned(traversal)
				return err
			}
		} else { break }
	}
	drop_owned(traversal)
}
