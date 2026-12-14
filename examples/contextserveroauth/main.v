module main

import modules.agent.contextserveroauth as oauth

fn main() {
	header := 'scope="read write", error=insufficient_scope'
	params := oauth.parse_auth_params(&header)
	assert params['scope'] == 'read write'
	code := 'code +/~'
	assert oauth.form_encode(&code) == 'code+%2B%2F%7E'
	pkce := oauth.generate_pkce_challenge()
	assert pkce.verifier.len == 43 && pkce.challenge.len == 43
	assert !pkce.str().contains(pkce.verifier)
	host := oauth.new_host(0, oauth.NativeApi{})
	provider := oauth.new_provider(oauth.OAuthSession{tokens: oauth.OAuthTokens{access_token: 'example-token'}}, host, []u64{})
	assert provider.access_token().value == 'example-token'
	println('OAuth parsing, PKCE, redaction and owned provider example passed')
}
