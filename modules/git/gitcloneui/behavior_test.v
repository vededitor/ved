module gitcloneui

fn test_repo_name_from_url() {
 assert repo_name(&'https://example.com/org/repo.git') == 'repo'
 assert repo_name(&'https://example.com/org/repo') == 'repo'
}
