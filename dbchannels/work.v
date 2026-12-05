// SPDX-License-Identifier: GPL-3.0-or-later
module dbchannels

// Public async entry points move their inputs into an executor-owned Work.
pub fn (db Database) create_channel(name string, parent_id ?i64, admin i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .create, name: name, parent_id: parent_id, user_id: admin })
}

pub fn (db Database) join_channel(channel_id i64, user_id i64, connection u64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .join, channel_id: channel_id, user_id: user_id, connection_id: connection })
}

pub fn (db Database) set_channel_visibility(channel_id i64, visibility Visibility, admin i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .visibility, channel_id: channel_id, visibility: visibility, user_id: admin })
}

pub fn (db Database) delete_channel(channel_id i64, user_id i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .delete, channel_id: channel_id, user_id: user_id })
}

pub fn (db Database) invite_channel_member(channel_id i64, invitee i64, inviter i64, role Role, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .invite, channel_id: channel_id, user_id: inviter, other_user_id: invitee, role: role })
}

pub fn (db Database) rename_channel(channel_id i64, admin i64, name string, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .rename, channel_id: channel_id, user_id: admin, name: name })
}

pub fn (db Database) respond_to_channel_invite(channel_id i64, user_id i64, accept bool, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .respond, channel_id: channel_id, user_id: user_id, accept: accept })
}

pub fn (db Database) remove_channel_member(channel_id i64, member_id i64, admin i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .remove, channel_id: channel_id, user_id: admin, other_user_id: member_id })
}

pub fn (db Database) get_channels_for_user(user_id i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .get_channels, user_id: user_id })
}

pub fn (db Database) set_channel_member_role(channel_id i64, admin i64, user_id i64, role Role, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .set_role, channel_id: channel_id, user_id: admin, other_user_id: user_id, role: role })
}

pub fn (db Database) get_channel(channel_id i64, user_id i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .get_channel, channel_id: channel_id, user_id: user_id })
}

pub fn (db Database) move_channel(channel_id i64, new_parent i64, admin i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .move, channel_id: channel_id, parent_id: new_parent, user_id: admin })
}

pub fn (db Database) reorder_channel(channel_id i64, direction Direction, user_id i64, mut host Host) Task {
	return host.schedule(Work{ database: db, kind: .reorder, channel_id: channel_id, direction: direction, user_id: user_id })
}

pub fn (work Work) run(mut host Host) !Outcome {
	if work.kind == .create { _ := sanitize_channel_name(&work.name)! }
	tx := host.begin(work.database.id)!
	mut committed := false
	defer { if !committed { host.rollback(&tx) } }
	result := work.run_in_transaction(&tx, mut host)!
	host.commit(&tx)!
	committed = true
	return result
}

fn (work &Work) run_in_transaction(tx &Transaction, mut host Host) !Outcome {
	return match work.kind {
		.create {
			Outcome(create_channel_in_transaction(&work.name, work.parent_id, work.user_id, tx, mut host)!)
		}
		.join {
			Outcome(join_channel_in_transaction(work.channel_id, work.user_id, work.connection_id, tx, mut host)!)
		}
		.visibility {
			Outcome(set_channel_visibility_in_transaction(work.channel_id, work.visibility, work.user_id, tx, mut host)!)
		}
		.delete {
			Outcome(delete_channel_in_transaction(work.channel_id, work.user_id, tx, mut host)!)
		}
		.invite {
			Outcome(invite_channel_member_in_transaction(work.channel_id, work.other_user_id, work.user_id, work.role, tx, mut host)!)
		}
		.rename {
			Outcome(rename_channel_in_transaction(work.channel_id, work.user_id, &work.name, tx, mut host)!)
		}
		.respond {
			Outcome(respond_to_channel_invite_in_transaction(work.channel_id, work.user_id, work.accept, tx, mut host)!)
		}
		.remove {
			Outcome(remove_channel_member_in_transaction(work.channel_id, work.other_user_id, work.user_id, tx, mut host)!)
		}
		.get_channels { Outcome(get_user_channels(work.user_id, none, true, tx, mut host)!) }
		.set_role {
			updated := set_channel_member_role_in_transaction(work.channel_id, work.user_id, work.other_user_id, work.role, tx, mut host)!
			match updated {
				MembershipUpdated { Outcome(updated) }
				Channel { Outcome(updated) }
			}
		}
		.get_channel {
			channel := get_channel_internal(work.channel_id, tx, mut host)!
			check_user_is_channel_participant(&channel, work.user_id, tx, mut host)!
			Outcome(channel)
		}
		.move {
			Outcome(move_channel_in_transaction(work.channel_id, work.parent_id or { return error('missing parent') }, work.user_id, tx, mut host)!)
		}
		.reorder {
			Outcome(reorder_channel_in_transaction(work.channel_id, work.direction, work.user_id, tx, mut host)!)
		}
	}
}
