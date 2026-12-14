// SPDX-License-Identifier: GPL-3.0-or-later
module afterreleaseworkflow

import crypto.sha256

fn test_pinned_workflow() {
	workflow := after_release()
	assert workflow.name == 'after_release'
	// .github/workflows/after_release.yml at 1ee5d079, excluding xtask's two header lines.
	assert sha256.hexhash(workflow.yaml) == '8169261a1a56ed6d8aea7f41ea90928d59aa14288c2110b169deb10e72030972'
}

fn test_dispatch_and_release_channels() {
	yaml := after_release().yaml
	assert yaml.contains('types:\n    - published')
	assert yaml.contains('prerelease:\n        description: prerelease\n        required: true\n        type: boolean')
	assert yaml.contains("default: ''")
	assert yaml.contains('channel: ' + docs_channel)
	assert yaml.contains('checkout_ref: ' + tag_name_env)
	assert yaml.contains('URL="https://zed.dev/releases/preview"')
	assert yaml.contains('URL="https://zed.dev/releases/stable"')
	assert yaml.contains('maxLength: 2000')
	assert yaml.contains('ZedIndustries.Zed.Preview')
	assert yaml.contains(r'identifier: ${{ steps.set-package-name.outputs.PACKAGE_NAME }}')
}

fn test_snap_runners_and_downloads() {
	x86 := publish_snap(.x86_64)
	arm := publish_snap(.aarch64)
	assert x86.contains('runs-on: ubuntu-24.04\n')
	assert x86.contains('zed-linux-x86_64.tar.gz')
	assert arm.contains('runs-on: ubuntu-24.04-arm\n')
	assert arm.contains('zed-linux-aarch64.tar.gz')
	assert arm.contains('ref: ' + tag_name)
	assert !create_sentry_release().contains('ref: ')
}

fn test_dependency_graph() {
	yaml := after_release().yaml
	assert yaml.contains('post_to_discord:\n    needs:\n    - rebuild_releases_page\n')
	failure := yaml.all_after('  notify_on_failure:\n')
	assert failure.contains('if: failure()')
	assert failure.count('    - ') == 8 // Seven dependencies and one Slack step.
	for name in ['rebuild_releases_page', 'post_to_discord', 'publish_winget',
		'publish_snap_x86_64', 'publish_snap_aarch64', 'create_sentry_release', 'deploy_docs'] {
		assert failure.contains('    - ' + name + '\n')
	}
}
