// Zed crates/recent_projects/src/ssh_config.rs.
module sshconfighosts
const filtered_git_provider_hostnames = ['dev.azure.com','bitbucket.org','chromium.googlesource.com','codeberg.org','gitea.com','gitee.com','github.com','gist.github.com','gitlab.com','sourcehut.org','git.sr.ht']
struct HostBlock {
	aliases []string
	hostname ?string
}
pub fn is_git_provider_domain(host &string) bool {return host.to_lower() in filtered_git_provider_hostnames}
fn (block &HostBlock) non_git_provider_hosts() []string {
	mut out:=[]string{}
	for i in 0 .. block.aliases.len {
		is_git:=if name:=block.hostname {is_git_provider_domain(&name)} else {is_git_provider_domain(&block.aliases[i])}
		if !is_git {out << block.aliases[i].clone()}
	}
	return out
}
pub fn parse_ssh_config_hosts(config &string) []string {
	blocks:=parse_host_blocks(config)
	mut set:=map[string]bool{}
	for i in 0 .. blocks.len {for alias in blocks[i].non_git_provider_hosts() {set[alias]=true}}
	mut out:=set.keys()
	out.sort()
	return out
}
fn parse_host_blocks(config &string) []HostBlock {
	mut blocks:=[]HostBlock{}
	mut aliases:=map[string]bool{}
	mut hostname:=?string(none)
	mut needs_continuation:=false
	for raw in config.split_into_lines() {
		line:=raw.trim_left(' \t\r\n')
		if needs_continuation {
			needs_continuation=line.trim_space().ends_with('\\')
			parse_hosts(&line,mut aliases)
			continue
		}
		fields:=line.fields()
		if fields.len==0 {continue}
		keyword:=fields[0].to_lower()
		value:=line[fields[0].len..].trim_left(' \t')
		if keyword=='host' {
			if aliases.len>0 {
				mut names:=aliases.keys()
				names.sort()
				blocks << HostBlock{aliases:names,hostname:hostname}
				aliases.clear()
				hostname=none
			}
			parse_hosts(&value,mut aliases)
			needs_continuation=line.trim_space().ends_with('\\')
		} else if keyword=='hostname' {
			parts:=value.fields()
			hostname=none
			if parts.len>0 {hostname=parts[0].clone()}
		}
	}
	if aliases.len>0 {
		mut names:=aliases.keys()
		names.sort()
		blocks << HostBlock{aliases:names,hostname:hostname}
	}
	return blocks
}
fn parse_hosts(line &string,mut hosts map[string]bool) {
	for raw in line.fields() {
		field:=raw.trim_right('\\')
		if field=='' || field.starts_with('!') || field.contains('*') || field=='\\' {continue}
		hosts[field]=true
	}
}
