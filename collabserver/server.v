// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/collab/src/lib.rs at 1ee5d079.
module collabserver

import sync.arc

pub enum ErrorKind { http database internal }
pub struct Header implements IClone { pub: name string value string }
pub struct ServerError {
pub:
	kind ErrorKind
	status int
	message string
	debug_message string
	headers []Header
}
pub fn from_anyhow(message string, debug_message string) ServerError { return ServerError{kind: .internal, message: message, debug_message: debug_message} }
pub fn from_database(message string, debug_message string) ServerError { return ServerError{kind: .database, message: message, debug_message: debug_message} }
pub fn from_axum(message string, debug_message string) ServerError { return from_anyhow(message, debug_message) }
pub fn from_http_error(message string, debug_message string) ServerError { return from_anyhow(message, debug_message) }
pub fn from_json_error(message string, debug_message string) ServerError { return from_anyhow(message, debug_message) }
pub fn http(status int, message string) ServerError { return ServerError{kind: .http, status: status, message: message} }

pub fn (err &ServerError) msg() string {
	if err.kind == .http { return '${err.status}: ${err.message}' }
	return err.message.clone()
}
pub fn (err &ServerError) code() int { return if err.kind == .http { err.status } else { 500 } }
pub fn (err &ServerError) fmt_debug() string {
	if err.kind == .http { return '(${err.status}, "${err.message}")' }
	return if err.debug_message.len > 0 { err.debug_message.clone() } else { err.message.clone() }
}

pub struct Response { pub: status int headers []Header body string }
pub fn (err ServerError) into_response(mut host Host) Response {
	status := err.code()
	message := if err.kind == .http { 'HTTP error ${status}: ${err.message}' } else { 'HTTP error 500: ${err.fmt_debug()}' }
	host.log_error(&message)
	return Response{status: status, headers: err.headers.clone(), body: err.message.clone()}
}

pub struct Config implements IClone {
pub:
	http_port u16
	database_url string
	database_max_connections u32
	livekit_server ?string
	livekit_key ?string
	livekit_secret ?string
	rust_log ?string
	log_json ?bool
	blob_store_url ?string
	blob_store_region ?string
	blob_store_access_key ?string
	blob_store_secret_key ?string
	blob_store_bucket ?string
	kinesis_region ?string
	kinesis_stream ?string
	kinesis_access_key ?string
	kinesis_secret_key ?string
	zed_environment arc.Arc[string] @[required]
	zed_cloud_internal_api_key string
	zed_client_checksum_seed ?string
}

pub fn (config &Config) zed_cloud_url() string {
	if *config.zed_environment.get() == 'development' { return 'http://localhost:8787' }
	return 'https://cloud.zed.dev'
}

pub enum ServiceMode { api collab all }
pub fn (mode ServiceMode) is_collab() bool { return mode in [.collab, .all] }
pub fn (mode ServiceMode) is_api() bool { return mode in [.api, .all] }

// Every service handle is owned by a real Arc; the final owner releases the
// resource. This models Database/reqwest/AWS/LiveKit/executor native lifetimes.
pub struct Resource implements Drop {
pub:
	id u64
	kind string
	release fn (u64) @[required]
}
pub fn (mut resource Resource) drop() { resource.release(resource.id) }

pub struct BuildInfo { pub: version string revision ?string }
pub struct ConnectOptions { pub: url string max_connections u32 }
pub struct Credentials { pub: access_key string secret_key string provider_name string = 'env' }
pub struct AwsConfig {
pub:
	credentials Credentials
	endpoint_url ?string
	region string
	behavior_version string = 'latest'
}

pub interface Host {
mut:
	connect_database(options &ConnectOptions) !arc.Arc[Resource]
	initialize_notification_kinds(database &Resource) !
	create_livekit(server &string, key &string, secret &string) !arc.Arc[Resource]
	build_http_client(user_agent &string) !arc.Arc[Resource]
	create_s3(config &AwsConfig) !arc.Arc[Resource]
	create_kinesis(config &AwsConfig) !arc.Arc[Resource]
	create_cloud_user_service(client arc.Arc[Resource], url string, api_key string) !arc.Arc[Resource]
	log_error(message &string)
}

pub struct MissingHost {}
pub fn (_ &MissingHost) connect_database(_ &ConnectOptions) !arc.Arc[Resource] { return error('Database adapter is not connected') }
pub fn (_ &MissingHost) initialize_notification_kinds(_ &Resource) ! { return error('Database notification adapter is not connected') }
pub fn (_ &MissingHost) create_livekit(_ &string, _ &string, _ &string) !arc.Arc[Resource] { return error('LiveKit adapter is not connected') }
pub fn (_ &MissingHost) build_http_client(_ &string) !arc.Arc[Resource] { return error('HTTP client adapter is not connected') }
pub fn (_ &MissingHost) create_s3(_ &AwsConfig) !arc.Arc[Resource] { return error('AWS S3 adapter is not connected') }
pub fn (_ &MissingHost) create_kinesis(_ &AwsConfig) !arc.Arc[Resource] { return error('AWS Kinesis adapter is not connected') }
pub fn (_ &MissingHost) create_cloud_user_service(_ arc.Arc[Resource], _ string, _ string) !arc.Arc[Resource] { return error('Cloud user-service adapter is not connected') }
pub fn (_ &MissingHost) log_error(message &string) { eprintln(*message) }

pub struct AppState {
pub:
	db arc.Arc[Resource]
	http_client []arc.Arc[Resource]
	livekit_client []arc.Arc[Resource]
	blob_store_client []arc.Arc[Resource]
	executor arc.Arc[Resource]
	kinesis_client []arc.Arc[Resource]
	user_service arc.Arc[Resource]
	config Config
}

pub fn new(config Config, executor arc.Arc[Resource], build &BuildInfo, mut host Host) !arc.Arc[AppState] {
	options := ConnectOptions{url: config.database_url.clone(), max_connections: config.database_max_connections}
	db := host.connect_database(&options)!
	host.initialize_notification_kinds(db.get())!
	mut livekit := []arc.Arc[Resource]{}
	if server := config.livekit_server {
		if key := config.livekit_key {
			if secret := config.livekit_secret { livekit << host.create_livekit(&server, &key, &secret)! }
		}
	}
	revision := config_revision(build)
	user_agent := 'Collab/${build.version} (${revision})'
	client := host.build_http_client(&user_agent) or { return error('failed to construct HTTP client: ${err.msg()}') }
	mut blob := []arc.Arc[Resource]{}
	if result := build_blob_store_client(&config, mut host) { blob << result }
	else { message := err.msg(); host.log_error(&message) }
	mut kinesis := []arc.Arc[Resource]{}
	if config.kinesis_access_key != none {
		if result := build_kinesis_client(&config, mut host) { kinesis << result }
		else { message := err.msg(); host.log_error(&message) }
	}
	users := host.create_cloud_user_service(client.clone(), config.zed_cloud_url(), config.zed_cloud_internal_api_key.clone())!
	return arc.new(AppState{db: db, http_client: [client], livekit_client: livekit,
		blob_store_client: blob, executor: executor, kinesis_client: kinesis,
		user_service: users, config: config})
}

fn config_revision(build &BuildInfo) string { return build.revision or { 'unknown' } }

pub fn build_blob_store_client(config &Config, mut host Host) !arc.Arc[Resource] {
	access := config.blob_store_access_key or { return error('missing blob_store_access_key') }
	secret := config.blob_store_secret_key or { return error('missing blob_store_secret_key') }
	endpoint := config.blob_store_url or { return error('missing blob_store_url') }
	region := config.blob_store_region or { return error('missing blob_store_region') }
	settings := AwsConfig{credentials: Credentials{access_key: access.clone(), secret_key: secret.clone()}, endpoint_url: endpoint.clone(), region: region.clone()}
	return host.create_s3(&settings)
}
pub fn build_kinesis_client(config &Config, mut host Host) !arc.Arc[Resource] {
	access := config.kinesis_access_key or { return error('missing kinesis_access_key') }
	secret := config.kinesis_secret_key or { return error('missing kinesis_secret_key') }
	region := config.kinesis_region or { return error('missing kinesis_region') }
	settings := AwsConfig{credentials: Credentials{access_key: access.clone(), secret_key: secret.clone()}, region: region.clone()}
	return host.create_kinesis(&settings)
}
