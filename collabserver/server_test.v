// vtest vflags: -ownership
module collabserver

import sync.arc

fn noop_release(_ u64) {}
fn test_modes_cloud_url_and_missing_credentials() {
	assert ServiceMode.api.is_api() && !ServiceMode.api.is_collab()
	assert ServiceMode.collab.is_collab() && !ServiceMode.collab.is_api()
	assert ServiceMode.all.is_api() && ServiceMode.all.is_collab()
	config := Config{zed_environment: arc.new('development'.to_owned())}
	assert config.zed_cloud_url() == 'http://localhost:8787'
	mut host := Host(MissingHost{})
	if _ := build_blob_store_client(&config, mut host) { assert false } else { assert err.msg() == 'missing blob_store_access_key' }
	if _ := build_kinesis_client(&config, mut host) { assert false } else { assert err.msg() == 'missing kinesis_access_key' }
	http_err := http(404, 'missing')
	assert http_err.code() == 404 && http_err.msg() == '404: missing'
	response := http_err.into_response(mut host)
	assert response.status == 404 && response.body == 'missing'
	internal := from_json_error('decode failed', 'JsonError(decode failed)')
	assert internal.code() == 500
	assert internal.fmt_debug() == 'JsonError(decode failed)'
}

struct SetupHost { mut: events []string }
fn service(kind string) arc.Arc[Resource] { return arc.new(Resource{id: 1, kind: kind, release: noop_release}) }
fn (mut host SetupHost) connect_database(options &ConnectOptions) !arc.Arc[Resource] {
	assert options.url == 'db' && options.max_connections == 7
	host.events << 'connect'
	return service('db')
}
fn (mut host SetupHost) initialize_notification_kinds(_ &Resource) ! { host.events << 'initialize' }
fn (mut host SetupHost) create_livekit(server &string, key &string, secret &string) !arc.Arc[Resource] {
	assert *server == 'server' && *key == 'key' && *secret == 'secret'
	host.events << 'livekit'
	return service('livekit')
}
fn (mut host SetupHost) build_http_client(agent &string) !arc.Arc[Resource] {
	assert *agent == 'Collab/1.2.3 (unknown)'
	host.events << 'http'
	return service('http')
}
fn (mut host SetupHost) create_s3(config &AwsConfig) !arc.Arc[Resource] {
	assert config.credentials.provider_name == 'env' && config.behavior_version == 'latest'
	host.events << 's3'
	return error('unavailable s3')
}
fn (mut host SetupHost) create_kinesis(config &AwsConfig) !arc.Arc[Resource] {
	assert config.endpoint_url == none && config.region == 'region'
	host.events << 'kinesis'
	return service('kinesis')
}
fn (mut host SetupHost) create_cloud_user_service(client arc.Arc[Resource], url string, key string) !arc.Arc[Resource] {
	assert client.get().kind == 'http' && url == 'https://cloud.zed.dev' && key == 'cloud-key'
	host.events << 'users'
	return service('users')
}
fn (mut host SetupHost) log_error(message &string) { host.events << message.clone() }

fn test_initialization_order_optional_client_failure_and_owned_services() {
	config := Config{database_url: 'db', database_max_connections: 7,
		zed_environment: arc.new('production'.to_owned()), zed_cloud_internal_api_key: 'cloud-key',
		livekit_server: 'server', livekit_key: 'key', livekit_secret: 'secret',
		blob_store_access_key: 'access', blob_store_secret_key: 'secret', blob_store_url: 'url', blob_store_region: 'region',
		kinesis_access_key: 'access', kinesis_secret_key: 'secret', kinesis_region: 'region'}
	mut host := Host(SetupHost{})
	state := new(config, service('executor'), &BuildInfo{version: '1.2.3'}, mut host) or { panic(err) }
	assert state.get().blob_store_client.len == 0
	assert state.get().livekit_client.len == 1 && state.get().kinesis_client.len == 1
	assert state.get().db.get().kind == 'db'
	if mut host is SetupHost {
		assert host.events == ['connect', 'initialize', 'livekit', 'http', 's3', 'unavailable s3', 'kinesis', 'users']
	}
}
