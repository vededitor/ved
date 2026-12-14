module main

import modules.application.openlistener
import modules.terminal.hyperlinks
import modules.agent.contextserveroauth as oauth

fn main() {
	host := openlistener.disconnected_host()
	request := openlistener.parse(openlistener.RawOpenRequest{
		urls: ['zed://open']
	}, &host) or { panic(err) }
	assert request.is_focus_app_only()
	println('Open listener: owned URL request and borrowed routing context')
	println(hyperlinks.example_summary())
	header := 'scope="read write", error=insufficient_scope'.to_owned()
	params := oauth.parse_auth_params(&header)
	assert params['scope'] == 'read write'
	assert header.len > 0
	pkce := oauth.generate_pkce_challenge()
	assert pkce.verifier.len == 43 && pkce.challenge.len == 43
	assert !pkce.str().contains(pkce.verifier)
	provider := oauth.new_provider(oauth.OAuthSession{
		tokens: oauth.OAuthTokens{access_token: 'example-token'}
	}, oauth.new_host(0, oauth.NativeApi{}), []u64{})
	assert provider.access_token().value == 'example-token'
	println('OAuth: borrowed header parsing, owned PKCE and retained token provider')
}
