// vtest vflags: -ownership
module sshconfighosts
fn test_host_filter() {
	config:='Host server other !excluded wildcard*\n HostName example.net\nHost gh\n HostName GitHub.com\nHost gitlab.com\n'
	assert parse_ssh_config_hosts(&config)==['other','server']
}
