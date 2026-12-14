// Zed tooling/crates_io_client/src/types.rs.
module cratesioclient

// New wire DTOs replace the initial raw-JSON placeholder types in the
// interface module. Date/time, URL and semver strings retain wire spelling.
pub type UserId = i32
pub type TeamId = i32
pub type VersionId = i32
pub type GitHubAccountId = i32
pub fn new_crate_name(name string) CrateName {return CrateName{value:name}}
pub fn (name &'a CrateName) as_str['a]() &'a string {return &name.value}
pub fn (name &CrateName) str() string {return name.value.clone()}
pub struct SiteMetadataWire {
pub:
	deployed_sha string
	commit string
	cdn_base string
	read_only bool
	banner_message ?string
}
// Filters for listing crates. Among keyword, user_id, and team_id,
// crates.io uses only the first filter set, in that order.
pub struct CrateListQueryWire {
pub:
	// Results are sorted by relevance with a search and alphabetically
	// otherwise. Only the first 1000 results of a search can be listed.
	search ?string
	// Also matches crates in subcategories.
	category ?string
	keyword ?string
	user_id ?UserId
	team_id ?TeamId
	// Excludes crates whose versions are all yanked.
	exclude_yanked bool
}
pub struct CrateWire {
pub:
	name string
	description ?string
	homepage ?string
	documentation ?string
	repository ?string
	created_at string
	updated_at string
	downloads u64
	// Downloads in the last 90 days.
	recent_downloads ?u64
	// The version shown on the crate's page. None for crates without a
	// published version.
	default_version ?string
	num_versions u32
	// Whether all versions are yanked.
	yanked bool
	trustpub_only bool
	// Keyword and category IDs, only included when requesting a single crate.
	keywords ?[]string
	categories ?[]string
}
pub struct Version {
pub:
	id VersionId
	crate_name string @[json: 'crate']
	num string
	created_at string
	updated_at string
	downloads u64
	yanked bool
	yank_message ?string
	license ?string
	rust_version ?string
	edition ?string
	// Size of the compressed crate file in bytes.
	crate_size u64
	// Hex-encoded SHA256 of the compressed crate file.
	checksum string
	// None for versions published before crates.io recorded publishers.
	published_by ?User
}
pub struct User {pub: id UserId login string name ?string}
pub struct Team {
pub:
	id TeamId
	// For example github:zed-industries:crates-io.
	login string
	name ?string
}
pub type OwnerWire = User | Team
// Identifies an owner to add or remove.
pub enum LoginKind {
	// A crates.io user, or a GitHub user when removing owners. crates.io
	// rejects names that match different accounts.
	username
	crates_io_user
	github_user
	github_team
}
pub struct OwnerLoginWire {pub: kind LoginKind username string organization string team string}
pub fn (login &OwnerLoginWire) str() string {
	return match login.kind {
		.username {login.username.clone()}
		.crates_io_user {'crates.io:${login.username}'}
		.github_user {'github:${login.username}'}
		.github_team {'github:${login.organization}:${login.team}'}
	}
}
// The outcome of adding one owner, as crates.io describes it.
pub enum AdditionKind {
	// The user becomes an owner once they accept the invitation.
	user_invited
	user_already_invited
	// Teams become owners immediately.
	team_added
	// A message this client does not recognize.
	other
}
pub struct OwnerAdditionWire {pub: kind AdditionKind value string}
pub struct CrateDetailsWire {pub: krate CrateWire versions []Version}
// Crate settings to change. Settings left as None keep their value.
pub struct CrateUpdateWire {
pub:
	// Whether the crate can only be published through Trusted Publishing.
	trustpub_only ?bool
}
pub struct GitHubConfigWire {
pub:
	id i32
	crate_name string @[json: 'crate']
	repository_owner string
	// Lets crates.io recognize the repository after its owner is renamed.
	repository_owner_id GitHubAccountId
	repository_name string
	workflow_filename string
	environment ?string
	created_at string
}
pub struct NewGitHubConfigWire {
pub:
	crate_name string @[json: 'crate']
	repository_owner string
	repository_name string
	workflow_filename string
	environment ?string
}
// The client codec must encode OwnerLoginWire as its string and OwnerWire
// with the lower-case kind discriminator; absent update fields are omitted.
