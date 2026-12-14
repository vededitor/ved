// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/client/src/user.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module userstore

import sync.arc
import modules.project.lsplogstore as native

pub struct ChannelId {
pub:
	value u64
}

pub fn (id ChannelId) str() string { return id.value.str() }

pub struct ProjectId {
pub:
	value u64
}

pub fn (id ProjectId) to_proto() u64 { return id.value }

pub struct ParticipantIndex {
pub:
	value u32
}

pub struct User implements IClone {
pub:
	legacy_id  u64
	username   string
	avatar_uri string
	name       ?string
}

pub fn (user &User) cmp(other &User) int {
	return if user.username < other.username {
		-1
	} else if user.username > other.username {
		1
	} else {
		0
	}
}

pub fn (user &User) partial_cmp(other &User) ?int { return user.cmp(other) }

pub fn (user &User) equals(other &User) bool {
	return user.legacy_id == other.legacy_id && user.username == other.username
}

pub struct UserRef implements IClone {
mut:
	owner arc.Arc[User] @[required]
}

pub fn own_user(user User) UserRef { return UserRef{ owner: arc.new(user) } }

pub fn (user &UserRef) clone() UserRef { return UserRef{ owner: user.owner.clone() } }

pub fn (user &'a UserRef) get['a]() &'a User { return user.owner.get() }

pub fn (mut user UserRef) release() { user.owner.drop() }

pub fn (user &UserRef) id() u64 { return user.owner.get().legacy_id }

pub fn (user &UserRef) username() string { return user.owner.get().username.clone() }

pub struct ProtoUser implements IClone {
pub:
	id         u64
	username   string
	avatar_url string
	name       ?string
}

pub fn new_user(message ProtoUser) UserRef {
	name := if value := message.name { ?string(value.clone()) } else { none }
	return own_user(User{ legacy_id: message.id, username: message.username.clone(), avatar_uri: message.avatar_url.clone(), name: name })
}

pub struct PeerId {
pub:
	owner_id u32
	id       u32
}

pub struct Collaborator implements IClone {
pub:
	peer_id         PeerId
	replica_id      u16
	user_id         u64
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub struct ProtoCollaborator {
pub:
	peer_id         ?PeerId
	replica_id      u32
	user_id         u64
	is_host         bool
	committer_name  ?string
	committer_email ?string
}

pub fn collaborator_from_proto(message ProtoCollaborator) !Collaborator {
	peer := message.peer_id or { return error('invalid peer id') }
	return Collaborator{ peer_id: peer, replica_id: u16(message.replica_id), user_id: message.user_id, is_host: message.is_host, committer_name: message.committer_name, committer_email: message.committer_email }
}

pub struct Contact {
pub:
	user   UserRef @[required]
	online bool
	busy   bool
}

pub struct ContactRef implements IClone {
mut:
	owner arc.Arc[Contact] @[required]
}

pub fn own_contact(contact Contact) ContactRef { return ContactRef{ owner: arc.new(contact) } }

pub fn (contact &ContactRef) clone() ContactRef {
	return ContactRef{ owner: contact.owner.clone() }
}

pub fn (contact &'a ContactRef) get['a]() &'a Contact { return contact.owner.get() }

pub fn (contact &ContactRef) id() u64 { return contact.owner.get().user.id() }

pub fn (contact &ContactRef) username() string { return contact.owner.get().user.username() }

pub struct ProtoContact implements IClone {
pub:
	user_id u64
	online  bool
	busy    bool
}

pub struct IncomingRequest implements IClone {
pub:
	requester_id u64
}

pub struct ContactsUpdate implements IClone {
pub:
	contacts                 []ProtoContact
	incoming_requests        []IncomingRequest
	outgoing_requests        []u64
	remove_contacts          []u64
	remove_incoming_requests []u64
	remove_outgoing_requests []u64
}

pub enum ContactRequestStatus {
	no_request
	request_sent
	request_received
	request_accepted
}

pub enum ContactEventKind {
	requested
	accepted
	cancelled
}

pub enum EventKind {
	contact
	show_contacts
	participant_indices_changed
	private_user_info_updated
	plan_updated
	organization_changed
}

pub struct Event {
pub:
	kind         EventKind
	contact_kind ContactEventKind
pub mut:
	users []UserRef
}

pub enum Plan {
	zed_free
	zed_pro
	zed_pro_trial
	zed_business
	zed_vip
	zed_student
}

pub struct Organization implements IClone {
pub:
	id             string
	name           string
	is_personal    bool
	ui_permissions string
}

pub struct OrganizationRef implements IClone {
mut:
	owner arc.Arc[Organization] @[required]
}

pub fn own_organization(value Organization) OrganizationRef {
	return OrganizationRef{ owner: arc.new(value) }
}

pub fn (value &OrganizationRef) clone() OrganizationRef {
	return OrganizationRef{ owner: value.owner.clone() }
}

pub fn (value &'a OrganizationRef) get['a]() &'a Organization { return value.owner.get() }

pub fn (value &OrganizationRef) id() string { return value.owner.get().id.clone() }

pub struct OrganizationConfiguration implements IClone {
pub:
	json string
}

pub struct OrganizationConfigEntry {
pub:
	id    string
	value OrganizationConfiguration
}

pub struct SubscriptionPeriod {
pub:
	started_at i64
	ended_at   i64
}

pub struct UsageLimit {
pub:
	unlimited bool
	limited   i32
}

pub struct RequestUsage {
pub:
	limit  UsageLimit
	amount i32
}

pub struct EditPredictionUsage {
pub:
	value RequestUsage
}

pub struct PlanInfo {
pub:
	plan                   ?Plan
	subscription_period    ?SubscriptionPeriod
	trial_started_at       ?i64
	is_account_too_young   bool
	has_overdue_invoices   bool
	edit_predictions_limit UsageLimit
	edit_predictions_used  i64
}

pub struct AuthUser implements IClone {
pub:
	username   string
	avatar_url string
	name       ?string
	is_staff   bool
	metrics_id string
}

pub struct AuthResponse implements IClone {
pub:
	user                          AuthUser
	feature_flags                 []string
	organizations                 []Organization
	default_organization_id       ?string
	plans_by_organization         map[string]?Plan
	configuration_by_organization map[string]OrganizationConfiguration
	plan                          PlanInfo
}

pub enum ClientStatus {
	authenticated
	reauthenticated
	connected
	signed_out
	connection_lost
	other
}

pub enum CloudMessage {
	user_updated
	notifications_updated
	settings_updated
}

pub enum RequestKind {
	get_users
	fuzzy_search
	contact_request
	remove_contact
	respond_contact
	persist_organization
	authenticated_user
	sign_out
}

pub struct Request implements IClone {
pub:
	kind            RequestKind
	user_ids        []u64
	query           string
	user_id         u64
	accept          bool
	system_id       ?string
	organization_id string
}

pub enum PollState {
	pending
	ready
	closed
}

pub struct RequestPoll {
pub:
	state         PollState
	error_message string
pub mut:
	users     []ProtoUser
	responses []AuthResponse
}

pub struct StatusPoll {
pub:
	state  PollState
	status ClientStatus
}

pub struct UpdateContacts {
pub:
	clear bool
pub mut:
	updates  []ContactsUpdate
	barriers []native.Entity
}

pub struct ContactsPoll {
pub:
	state PollState
pub mut:
	messages []UpdateContacts
}

pub struct Channel {
pub:
	sender   native.Entity @[required]
	receiver native.Entity @[required]
}

pub enum WorkerKind {
	contacts
	current_user
	sign_out
}

pub struct Worker {
pub:
	kind     WorkerKind
	store    native.WeakEntity @[required]
	client   native.WeakEntity @[required]
	receiver native.Entity     @[required]
pub mut:
	subscriptions []native.Entity
	watch_senders []native.Entity
	active        []UserTask
	done          bool
}

pub enum TaskKind {
	ready
	get_users
	get_user
	load_users
	update_contacts
	contact_request
	persist_organization
	authenticated_user
	status_authenticated
	clear_contacts
	sign_out
}

pub struct UserTask {
pub:
	kind       TaskKind
	store      native.WeakEntity @[required]
	client     native.WeakEntity @[required]
	request    Request
	wanted_ids []u64
	user_id    u64
pub mut:
	client_owners []native.Entity
	native_tasks  []native.Entity
	watch_senders []native.Entity
	updates       []ContactsUpdate
	results       []UserRef
	stage         int
	done          bool
	error_message string
}

@[heap]
pub struct UserStore {
pub:
	weak_self          native.WeakEntity @[required]
	client             native.WeakEntity @[required]
	update_contacts_tx native.Entity     @[required]
	current_user_rx    native.Entity     @[required]
pub mut:
	users                         map[u64]UserRef
	participant_indices_          map[u64]ParticipantIndex
	edit_prediction_usage_        ?EditPredictionUsage
	plan_info                     []PlanInfo
	current_user_                 []UserRef
	current_organization_         []OrganizationRef
	organizations_                []OrganizationRef
	plans_by_organization         map[string]Plan
	configuration_by_organization []OrganizationConfigEntry
	contacts_                     []ContactRef
	incoming_contact_requests_    []UserRef
	outgoing_contact_requests_    []UserRef
	pending_contact_requests      map[u64]int
	maintenance_tasks             []native.Entity
}

// Host supplies missing GPUI, client RPC, cloud HTTP, telemetry, channel and
// watch primitives. Workers/tasks own every request and callback across polls.
// Native task handles must cancel on their final release.
pub interface Host {
mut:
	channel() Channel
	watch_channel() Channel
	barrier_channel() Channel
	register_rpc(client &native.Entity, store native.WeakEntity, show_contacts bool) native.Entity
	register_cloud(client &native.Entity, store native.WeakEntity)
	set_sign_out_sender(client &native.Entity, sender native.Entity)
	status_stream(client &native.Entity) native.Entity
	spawn_worker(worker Worker) native.Entity
	spawn_task(task UserTask)
	start_request(client &native.Entity, request Request) native.Entity
	poll_request(task &native.Entity) RequestPoll
	poll_status(receiver &native.Entity) StatusPoll
	poll_contacts(receiver &native.Entity) ContactsPoll
	poll_signal(receiver &native.Entity) PollState
	send_contacts(sender &native.Entity, message UpdateContacts)
	set_current_user(sender &native.Entity, users []UserRef)
	user_id(client &native.Entity) ?u64
	system_id(client &native.Entity) ?string
	disable_staff() bool
	update_flags(staff bool, flags []string)
	authenticated_telemetry(client &native.Entity, metrics_id string, staff bool)
	emit(event Event)
	notify()
	log_error(message &string)
}
