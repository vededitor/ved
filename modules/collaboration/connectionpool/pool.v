// SPDX-License-Identifier: GPL-3.0-or-later
module connectionpool

import modules.collaboration.dbchannels

pub type ChannelId = i64
pub type UserId = i64
pub type ConnectionId = u64
pub type ChannelRole = dbchannels.Role

pub struct ZedVersion implements IClone {
pub:
 major u64
 minor u64
 patch u64
 prerelease string
 build string
}

// v0.204.1 was the first version after the auto-update bug.
// Reject older clients in the hope that they will upgrade.
pub fn (version &ZedVersion) can_collaborate() bool {
 if version.major != 0 { return true }
 if version.minor != 204 { return version.minor > 204 }
 if version.patch != 1 { return version.patch > 1 }
 return version.prerelease == ''
}

pub fn (version &ZedVersion) str() string {
 mut text := '${version.major}.${version.minor}.${version.patch}'
 if version.prerelease != '' { text += '-' + version.prerelease }
 if version.build != '' { text += '+' + version.build }
 return text
}

pub struct Connection implements IClone {
pub:
 user_id UserId
 admin bool
 zed_version ZedVersion
}

pub struct ChannelPool {
mut:
 by_user map[UserId]map[ChannelId]ChannelRole
 by_channel map[ChannelId][]UserId
}

pub fn (mut pool ChannelPool) clear() {
 pool.by_user.clear()
 pool.by_channel.clear()
}

pub fn (mut pool ChannelPool) subscribe(user UserId, channel ChannelId, role ChannelRole) {
 mut channels := pool.by_user[user].clone()
 channels[channel] = role
 pool.by_user[user] = channels
 mut users := pool.by_channel[channel].clone()
 if user !in users { users << user }
 pool.by_channel[channel] = users
}

pub fn (mut pool ChannelPool) unsubscribe(user UserId, channel ChannelId) {
 if user in pool.by_user {
  mut channels := pool.by_user[user].clone()
  channels.delete(channel)
  if channels.len == 0 { pool.by_user.delete(user) } else { pool.by_user[user] = channels }
 }
 if channel in pool.by_channel {
  mut users := pool.by_channel[channel].clone()
  index := users.index(user)
  if index >= 0 { users.delete(index) }
  if users.len == 0 { pool.by_channel.delete(channel) } else { pool.by_channel[channel] = users }
 }
}

pub fn (mut pool ChannelPool) remove_user(user UserId) {
 if user !in pool.by_user { return }
 channels := pool.by_user[user].keys()
 for channel in channels { pool.unsubscribe(user, channel) }
}

pub struct ChannelUser {
pub:
 user_id UserId
 role ChannelRole
}
pub struct ChannelConnection {
pub:
 connection_id ConnectionId
 role ChannelRole
}

pub fn (pool &ChannelPool) users_to_notify(channel ChannelId) []ChannelUser {
 mut result := []ChannelUser{}
 for user in pool.by_channel[channel] {
  if user in pool.by_user && channel in pool.by_user[user] {
   result << ChannelUser{user_id: user, role: pool.by_user[user][channel]}
  }
 }
 return result
}

pub struct ConnectionPool {
mut:
 connections map[ConnectionId]Connection
 connected_users map[UserId][]ConnectionId
 channels ChannelPool
}

pub fn (mut pool ConnectionPool) reset() {
 pool.connections.clear()
 pool.connected_users.clear()
 pool.channels.clear()
}

pub fn (pool &ConnectionPool) connection(id ConnectionId) ?Connection {
 if id !in pool.connections { return none }
 return pool.connections[id].clone()
}
pub fn (mut pool ConnectionPool) add_connection(id ConnectionId, user UserId, admin bool, version ZedVersion) {
 pool.connections[id] = Connection{user_id: user, admin: admin, zed_version: version}
 mut ids := pool.connected_users[user].clone()
 if id !in ids { ids << id }
 pool.connected_users[user] = ids
}
pub fn (mut pool ConnectionPool) remove_connection(id ConnectionId) ! {
 connection := pool.connection(id) or { return error('no such connection') }
 user := connection.user_id
 mut ids := pool.connected_users[user].clone()
 index := ids.index(id)
 if index >= 0 { ids.delete(index) }
 if ids.len == 0 {
  pool.connected_users.delete(user)
  pool.channels.remove_user(user)
 } else {
  pool.connected_users[user] = ids
 }
 pool.connections.delete(id)
}
pub fn (pool &ConnectionPool) connections() []Connection {
 mut ids := pool.connections.keys()
 ids.sort()
 mut values := []Connection{}
 for id in ids { values << pool.connections[id].clone() }
 return values
}
pub fn (pool &ConnectionPool) user_connection_ids(user UserId) []ConnectionId {
 return pool.connected_users[user].clone()
}
pub fn (pool &ConnectionPool) channel_user_ids(channel ChannelId) []ChannelUser {
 return pool.channels.users_to_notify(channel)
}
pub fn (pool &ConnectionPool) channel_connection_ids(channel ChannelId) []ChannelConnection {
 mut values := []ChannelConnection{}
 for user in pool.channel_user_ids(channel) {
  for id in pool.user_connection_ids(user.user_id) {
   values << ChannelConnection{connection_id: id, role: user.role}
  }
 }
 return values
}
pub fn (mut pool ConnectionPool) subscribe_to_channel(user UserId, channel ChannelId, role ChannelRole) {
 pool.channels.subscribe(user, channel, role)
}
pub fn (mut pool ConnectionPool) unsubscribe_from_channel(user UserId, channel ChannelId) {
 pool.channels.unsubscribe(user, channel)
}
pub fn (pool &ConnectionPool) is_user_online(user UserId) bool {
 return pool.connected_users[user].len > 0
}
pub fn (pool &ConnectionPool) check_invariants() {
 for id, connection in pool.connections {
  assert id in pool.connected_users[connection.user_id]
 }
 for user, ids in pool.connected_users {
  for id in ids {
   assert id in pool.connections
   assert pool.connections[id].user_id == user
  }
 }
}
