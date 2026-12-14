module main
import modules.application.openlistener

fn main() {
	host := openlistener.disconnected_host()
	request := openlistener.parse(openlistener.RawOpenRequest{urls: ['zed://open']}, &host) or { panic(err) }
	assert request.is_focus_app_only()
	mut clone_request := openlistener.new_open_request()
	clone_url := '?repo=https%3A%2F%2Fgithub.com%2Fvlang%2Fzed.v'.to_owned()
	clone_request.parse_git_clone_url(&clone_url) or { panic(err) }
	assert clone_request.kind.text == 'https://github.com/vlang/zed.v'
	listener, initial_receiver := openlistener.new_listener()
	mut receiver := initial_receiver
	listener.open(openlistener.RawOpenRequest{urls: ['zed://settings']})
	received := receiver.receive()
	assert received.present && received.message.raw.urls[0] == 'zed://settings'
	println('openlistener: URL routing, borrowed form parsing and owned listener queue passed')
}
