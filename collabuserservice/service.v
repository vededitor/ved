// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/collab/src/services/user_service.rs.
module collabuserservice

import json2
import sync.arc

pub struct UserId implements Copy { pub: value i32 }

pub struct User implements IClone {
pub:
	id UserId
	username string
	avatar_url string
	github_login string
	name ?string
	admin bool
	connected_once bool
}

pub struct InternalUser implements IClone {
pub:
	legacy_user_id i32
	username string
	avatar_url string
	github_login string
	name ?string
	admin bool
	connected_once bool
}

pub enum MemberKind { member invitee }
pub enum MemberRole { admin member talker guest banned }
pub enum ProtoMemberKind { member invitee }
pub enum ProtoMemberRole { admin member talker guest banned }
pub struct InternalChannelMember implements Copy {
pub:
	legacy_user_id i32
	kind MemberKind
	role MemberRole
}
pub struct ChannelMember implements Copy {
pub:
	user_id u64
	kind ProtoMemberKind
	role ProtoMemberRole
}
// The database adapter supplies the result of Channel::root_id().
pub struct Channel implements Copy { pub: root_id UserId }
pub struct UserLookup { pub: user ?User }
pub struct ChannelSearch { pub: members []ChannelMember users []User }

pub interface UserService {
	get_users_by_ids(ids []UserId) ![]User
	get_user_by_github_login(github_login &string) !UserLookup
	fuzzy_search_users(query &string, limit u32) ![]User
	search_channel_members(channel &Channel, query &string, limit u32) !ChannelSearch
}

pub struct HttpLease implements Drop {
pub:
	id u64
	release fn (u64) = noop_release
}
fn noop_release(_ u64) {}
fn (mut lease HttpLease) drop() { lease.release(lease.id) }
pub struct HttpClient implements IClone {
pub:
	owner arc.Arc[HttpLease]
	build fn (&HttpLease, Request) !Request = missing_build
	execute fn (&HttpLease, Request) !Response = missing_execute
}
pub struct Request {
pub:
	method string = 'POST'
	url string
	body string
pub mut:
	headers map[string]string
}
pub struct Response {
pub:
	status u16
	status_text string
	body string
	body_error ?string
}

pub struct CloudUserService implements Owned {
	http_client HttpClient
	zed_cloud_url string
	internal_api_key string
}

pub fn new(http_client HttpClient, zed_cloud_url string, internal_api_key string) CloudUserService {
	return CloudUserService{http_client: http_client, zed_cloud_url: zed_cloud_url, internal_api_key: internal_api_key}
}

fn (service &CloudUserService) send_request[T](request Request) !T {
	mut builder := request
	builder.headers['Content-Type'] = 'application/json'
	builder.headers['Authorization'] = 'Bearer ${service.internal_api_key}'
	built := service.http_client.build(service.http_client.owner.get(), builder) or {
		return error('failed to build request: ${err.msg()}')
	}
	response := service.http_client.execute(service.http_client.owner.get(), built) or {
		return error('failed to send request to Cloud: ${err.msg()}')
	}
	// reqwest::error_for_status rejects client/server errors, but accepts 3xx.
	if response.status >= 400 && response.status <= 599 {
		status := if response.status_text.len > 0 { response.status_text.clone() } else { response.status.str() }
		return error('request to Cloud failed with status ${status}')
	}
	if failure := response.body_error { return error('failed to parse response body: ${failure}') }
	return json2.decode[T](response.body) or { return error('failed to parse response body: ${err.msg()}') }
}

struct LookupIdsBody { legacy_user_ids []i32 }
struct LookupIdsResponse { users []InternalUser }
struct LookupLoginBody { github_login string }
struct LookupLoginResponse { user ?InternalUser }
struct SearchUsersBody { query string limit u32 }
struct SearchUsersResponse { users []InternalUser }
struct SearchMembersBody { channel_id i32 query string limit u32 }
struct SearchMembersResponse { channel_members []InternalChannelMember users []InternalUser }

pub fn (service &CloudUserService) get_users_by_ids(ids []UserId) ![]User {
	mut legacy_ids := []i32{cap: ids.len}
	for id in ids { legacy_ids << id.value }
	response := service.send_request[LookupIdsResponse](Request{
		url: '${service.zed_cloud_url}/internal/users/look_up_by_legacy_id'
		body: json2.encode(LookupIdsBody{legacy_user_ids: legacy_ids})
	})!
	mut users := []User{cap: response.users.len}
	for user in response.users { users << user_from(user.clone()) }
	return users
}

pub fn (service &CloudUserService) get_user_by_github_login(github_login &string) !UserLookup {
	response := service.send_request[LookupLoginResponse](Request{
		url: '${service.zed_cloud_url}/internal/users/look_up_by_github_login'
		body: json2.encode(LookupLoginBody{github_login: github_login.clone()})
	})!
	if user := response.user { return UserLookup{user: user_from(user.clone())} }
	return UserLookup{}
}

pub fn (service &CloudUserService) fuzzy_search_users(query &string, limit u32) ![]User {
	response := service.send_request[SearchUsersResponse](Request{
		url: '${service.zed_cloud_url}/internal/users/fuzzy_search'
		body: json2.encode(SearchUsersBody{query: query.clone(), limit: limit})
	})!
	mut users := []User{cap: response.users.len}
	for user in response.users { users << user_from(user.clone()) }
	return users
}

pub fn (service &CloudUserService) search_channel_members(channel &Channel, query &string, limit u32) !ChannelSearch {
	response := service.send_request[SearchMembersResponse](Request{
		url: '${service.zed_cloud_url}/internal/channel_members/fuzzy_search'
		body: json2.encode(SearchMembersBody{channel_id: channel.root_id.value, query: query.clone(), limit: limit})
	})!
	mut members := []ChannelMember{cap: response.channel_members.len}
	for member in response.channel_members { members << channel_member_to_proto(member) }
	mut users := []User{cap: response.users.len}
	for user in response.users { users << user_from(user.clone()) }
	return ChannelSearch{members: members, users: users}
}

pub fn channel_member_to_proto(member InternalChannelMember) ChannelMember {
	kind := match member.kind { .member { ProtoMemberKind.member } .invitee { ProtoMemberKind.invitee } }
	role := match member.role {
		.admin { ProtoMemberRole.admin }
		.member { ProtoMemberRole.member }
		.talker { ProtoMemberRole.talker }
		.guest { ProtoMemberRole.guest }
		.banned { ProtoMemberRole.banned }
	}
	return ChannelMember{user_id: u64(member.legacy_user_id), kind: kind, role: role}
}

pub fn user_from(user InternalUser) User {
	return User{id: UserId{user.legacy_user_id}, username: user.username.clone(), avatar_url: user.avatar_url.clone(), github_login: user.github_login.clone(), name: if value := user.name { value.clone() } else { none }, admin: user.admin, connected_once: user.connected_once}
}

fn missing_build(_ &HttpLease, _ Request) !Request { return error('reqwest request builder adapter is not installed') }
fn missing_execute(_ &HttpLease, _ Request) !Response { return error('reqwest HTTP execution adapter is not installed') }
