// Zed crates/remote/src/remote_identity.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module remoteidentity

pub enum Kind {
	ssh
	wsl
	docker
	mock
}
// Identifies a remote host for project and workspace matching.
// The sibling transport provides identity-only options. Non-identity
// connection options (passwords, proxy settings, etc.) are not retained.
@[heap]
pub struct ConnectionOptions implements IClone {
pub:
	kind Kind
	host string
	username ?string
	port ?u16
	distro_name string
	user ?string
	container_id string
	remote_user string
	mock_id u64
}
// Borrow the original options with a named lifetime instead of retaining
// Cow fields separately. The owned representation contains only identity fields.
pub struct RemoteConnectionIdentity['a] {
	options &'a ConnectionOptions
}
pub fn from_options['a](options &'a ConnectionOptions) RemoteConnectionIdentity['a] {
	return RemoteConnectionIdentity['a]{options:options}
}
pub struct OwnedIdentity implements IClone {
pub:
	kind Kind
	host string
	username ?string
	port ?u16
	distro_name string
	user ?string
	container_id string
	remote_user string
	mock_id u64
}
pub fn (identity &RemoteConnectionIdentity['a]) into_owned['a]() OwnedIdentity {
	o := identity.options
	match o.kind {
		.ssh {
			mut username := ?string(none)
			if name := o.username { username = name.clone() }
			return OwnedIdentity{kind:.ssh,host:o.host.clone(),username:username,port:o.port}
		}
		.wsl {
			mut user := ?string(none)
			if name := o.user { user = name.clone() }
			return OwnedIdentity{kind:.wsl,distro_name:o.distro_name.clone(),user:user}
		}
		.docker { return OwnedIdentity{kind:.docker,container_id:o.container_id.clone(),remote_user:o.remote_user.clone()} }
		.mock { return OwnedIdentity{kind:.mock,mock_id:o.mock_id} }
	}
}
pub fn (a &OwnedIdentity) equals(b &OwnedIdentity) bool {
	if a.kind != b.kind { return false }
	match a.kind {
		.ssh { return a.host==b.host && a.username==b.username && a.port==b.port }
		.wsl { return a.distro_name==b.distro_name && a.user==b.user }
		.docker { return a.container_id==b.container_id && a.remote_user==b.remote_user }
		.mock { return a.mock_id==b.mock_id }
	}
}
