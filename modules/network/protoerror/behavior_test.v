// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module protoerror

fn test_code_precedence_and_clone() {
	e := ErrorCode.forbidden.anyhow().context('while renaming')
	assert e.error_code() == .forbidden
	assert e.to_proto().code == 5
	assert e.to_proto().message == 'Forbidden'
	assert e.cloned().msg() == 'Forbidden'
}

fn test_untyped_cause_order_and_text() {
	for kinds in [[]IoKind{}, [IoKind.other], [IoKind.other, IoKind.already_exists]] {
		e := untyped('file already exists', kinds.clone())
		assert e.to_proto().error_code() == .internal
	}
	e := untyped('file exists', [.already_exists]).context('creating')
	assert e.error_code() == .internal
	assert e.to_proto().error_code() == .already_exists
	assert e.to_proto().message == 'creating: file exists'
	assert e.cloned().to_proto().error_code() == .internal
}

fn test_wire_roundtrip() {
	wire := ProtoError{code: 18, message: 'slow down', tags: ['a=x=y', 'a=z', 'empty=', 'bad', 'bad=v']}
	name := 'Save'
	e := from_proto(&wire, &name)
	assert e.msg() == 'RPC request Save failed: slow down a=x=y a=z empty= bad bad=v'
	assert e.to_proto() == wire
	a := 'a'
	empty := 'empty'
	bad := 'bad'
	assert e.error_tag(&a)? == 'x'
	assert e.error_tag(&empty)? == ''
	assert e.error_tag(&bad) == none
	assert e.cloned().msg() == e.msg()
}

fn test_builders_and_raw_text() {
	rpc := ErrorCode.not_a_root_channel.with_tag('scope', 'project').message('blocked').with_tag('id', '4')
	assert *rpc.raw_message() == 'blocked'
	assert rpc.source() == none
	assert rpc.fmt() == 'blocked scope=project id=4'
	assert rpc.error_code() == .not_a_root_channel
	assert rpc.anyhow().to_proto().tags == ['scope=project', 'id=4']
}

fn test_wire_defaults_and_lines() {
	for code in [-1, 6, 14, 15, 21] {
		assert ProtoError{code: code}.error_code() == .internal
	}
	assert untyped('\n\na\r\nb\n\nc\n', []).to_proto().message == 'a b  c'
	assert untyped('a\rb\r', []).to_proto().message == 'a\rb\r'
	assert ErrorCode.internal.message('a\nb').to_proto().message == 'a\nb'
}

fn test_schema_codes_and_default_names() {
	names := ['Internal', 'NoSuchChannel', 'Disconnected', 'SignedOut', 'UpgradeRequired',
		'Forbidden', '', 'NeedsCla', 'NotARootChannel', 'BadPublicNesting', 'CircularNesting',
		'WrongMoveTarget', 'UnsharedItem', 'NoSuchProject', '', '', 'DevServerProjectPathDoesNotExist',
		'RemoteUpgradeRequired', 'RateLimitExceeded', 'CommitFailed', 'AlreadyExists']
	for number, name in names {
		if name == '' { continue }
		code := ProtoError{code: number}.error_code()
		wire := code.anyhow().to_proto()
		assert wire.code == number
		assert wire.message == name
	}
}
