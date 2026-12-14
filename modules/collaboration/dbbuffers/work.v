// SPDX-License-Identifier: GPL-3.0-or-later
module dbbuffers

import modules.collaboration.dbchannels

pub fn (db Database) join_channel_buffer(channel_id i64, user_id i64, connection ConnectionId, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .join, channel_id: channel_id, user_id: user_id, connection: connection })
}

pub fn (db Database) rejoin_channel_buffers(buffers []ChannelVersion, user_id i64, connection ConnectionId, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .rejoin, versions: buffers, user_id: user_id, connection: connection })
}

pub fn (db Database) clear_stale_channel_buffer_collaborators(channel_id i64, server_id i64, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .clear_stale, channel_id: channel_id, server_id: server_id })
}

pub fn (db Database) leave_channel_buffer(channel_id i64, connection ConnectionId, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .leave, channel_id: channel_id, connection: connection })
}

pub fn (db Database) leave_channel_buffers(connection ConnectionId, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .leave_all, connection: connection })
}

pub fn (db Database) get_channel_buffer_collaborators(channel_id i64, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .collaborators, channel_id: channel_id })
}

pub fn (db Database) update_channel_buffer(channel_id i64, user_id i64, operations []Operation, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .update, channel_id: channel_id, user_id: user_id, operations: operations })
}

pub fn (db Database) observe_buffer_version(buffer_id i64, user_id i64, epoch int, version []ClockEntry, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .observe, buffer_id: buffer_id, user_id: user_id, epoch: epoch, version: version })
}

/// Update language server capabilities for a given id.
pub fn (db Database) update_server_capabilities(project_id i64, server_id u64, capabilities string, mut host Host) dbchannels.Task {
	return host.schedule(Work{ database_id: db.id, kind: .capabilities, channel_id: project_id, server_id: i64(server_id), capabilities: capabilities })
}

pub fn (work Work) run(mut host Host) !Outcome {
	tx := host.begin(work.database_id)!
	mut committed := false
	defer { if !committed { host.rollback(&tx) } }
	result := work.run_in_transaction(&tx, mut host)!
	host.commit(&tx)!
	committed = true
	return result
}

fn (work &Work) run_in_transaction(tx &dbchannels.Transaction, mut host Host) !Outcome {
	return match work.kind {
		.join {
			Outcome(join_channel_buffer_in_transaction(work.channel_id, work.user_id, work.connection, tx, mut host)!)
		}
		.rejoin {
			Outcome(rejoin_channel_buffers_in_transaction(&work.versions, work.user_id, work.connection, tx, mut host)!)
		}
		.clear_stale {
			Outcome(clear_stale_channel_buffer_collaborators_in_transaction(work.channel_id, work.server_id, tx, mut host)!)
		}
		.leave {
			Outcome(leave_channel_buffer_internal(work.channel_id, work.connection, tx, mut host)!)
		}
		.leave_all { Outcome(leave_channel_buffers_in_transaction(work.connection, tx, mut host)!) }
		.collaborators {
			Outcome(get_channel_buffer_collaborators_internal(work.channel_id, tx, mut host)!)
		}
		.update {
			Outcome(update_channel_buffer_in_transaction(work.channel_id, work.user_id, &work.operations, tx, mut host)!)
		}
		.observe {
			observe_buffer_version_in_transaction(work.buffer_id, work.user_id, work.epoch, &work.version, tx, mut host)!
			Outcome(Empty{})
		}
		.capabilities {
			host.query(tx, Query{
				sql:        'UPDATE language_servers SET capabilities = $1 WHERE project_id = $2 AND id = $3'
				parameters: [
					SqlValue(work.capabilities.clone()),
					SqlValue(work.channel_id),
					SqlValue(work.server_id),
				]
			})!
			Outcome(Empty{})
		}
	}
}
