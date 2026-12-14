// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module rpcauth

fn assert_printable(text &string) {
	for ch in *text {
		assert ch.is_alnum() || ch in [`-`, `_`, `=`]
	}
}

fn test_generate_encrypt_and_decrypt_token() {
	for format in [EncryptionFormat.v1, .v0] {
		public, private := keypair()!
		wire := public.into_string()!
		assert_printable(&wire)
		server := parse_public_key(&wire)!
		token := random_token()
		assert token.len == 64
		assert_printable(&token)
		cipher := server.encrypt_string(&token, format)!
		assert_printable(&cipher)
		assert cipher.len == 344 && cipher.ends_with('==')
		assert cipher != server.encrypt_string(&token, format)!
		assert private.decrypt_string(&cipher)! == token
	}
}

fn test_encode_and_decode_base64_public_key() {
	encoded := 'MIGJAoGBAMPvufou8wOuUIF1Wlkbtn0ZMM9nC55QJ06nTZvgMfZv5esFVU9-cQO_JC1P9ZoEcMDJweFERnQuQLqzsrMDLFbkdgL128ZU43WOLiQraxaICFIZsPUeTtWMKp2D5bPWsNxs-lnCma7vCAry6fpXuj5AKQdk7cTZJNucgvZQ0uUfAgMBAAE='
	key := parse_public_key(&encoded)!
	assert key.into_string()! == encoded
	for invalid in [encoded.trim_right('='), encoded.replace('_', '/'), encoded + 'AAAA',
		'AAAA', '', 'AB==', 'A===', 'YWJj\n'] {
		if unexpected := parse_public_key(&invalid) {
			assert false, unexpected.into_string()!
		}
	}
}

fn test_strings_and_errors() {
	public, private := keypair()!
	for format in [EncryptionFormat.v1, .v0] {
		for text in ['', 'hello\x00world', 'λ 🦀'] {
			cipher := public.encrypt_string(&text, format)!
			assert private.decrypt_string(&cipher)! == text
		}
		limit := if format == .v1 { 190 } else { 245 }
		text := 'x'.repeat(limit)
		cipher := public.encrypt_string(&text, format)!
		assert private.decrypt_string(&cipher)! == text
		large := text + 'x'
		if _ := public.encrypt_string(&large, format) { assert false }
	}
	for invalid in ['', 'AA==', '!', 'AAAA', '____'] {
		if _ := private.decrypt_string(&invalid) { assert false }
	}
	bad_utf8 := [u8(0xff)].bytestr()
	cipher := public.encrypt_string(&bad_utf8, .v1)!
	private.decrypt_string(&cipher) or {
		assert err.msg() == 'decrypted content was not valid utf8'
		return
	}
	assert false
}

fn test_tokens_are_always_url_safe() {
	for _ in 0 .. 5 {
		token := random_token()
		assert token.len == 64 && !token.contains('=')
		assert_printable(&token)
		assert decode(&token)!.len == 48
	}
	rng := new_rng()
	_ = rng.next_u32()
	_ = rng.next_u64()
}
