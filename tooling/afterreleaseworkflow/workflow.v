// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from tooling/xtask/src/tasks/workflows/after_release.rs.
module afterreleaseworkflow

import tooling.deploydocsworkflow as docs
import tooling.workflowsteps as steps
import tooling.workflowvars as vars
import tooling.xtaskworkflows

const tag_name_env = r'${{ github.event.release.tag_name || inputs.tag_name }}'
const tag_name = r'${{ env.TAG_NAME }}'
const docs_channel = r"${{ (github.event.release.prerelease || inputs.prerelease) && 'preview' || 'stable' }}"
const linux_small = 'namespace-profile-2x4-ubuntu-2404'

// The xtask host adds the generated-file preamble when it writes the workflow.
pub fn after_release() xtaskworkflows.Workflow {
	header := 'name: after_release
env:
  TAG_NAME: ${tag_name_env}
  IS_PRERELEASE: \${{ github.event.release.prerelease || inputs.prerelease }}
on:
  release:
    types:
    - published
  workflow_dispatch:
    inputs:
      tag_name:
        description: tag_name
        required: true
        type: string
      prerelease:
        description: prerelease
        required: true
        type: boolean
      body:
        description: body
        type: string
        default: \'\'
permissions:
  contents: read
jobs:
'
	mut yaml := header + rebuild_releases_page() + deploy_docs() + post_to_discord() + publish_winget()
	mut needs := ['rebuild_releases_page', 'post_to_discord', 'publish_winget']
	for arch in [Arch.x86_64, .aarch64] {
		yaml += publish_snap(arch)
		needs << 'publish_snap_${arch}'
	}
	needs << 'create_sentry_release'
	needs << 'deploy_docs'
	yaml += create_sentry_release() + notify_on_failure(&needs)
	yaml += 'defaults:\n  run:\n    shell: ${steps.bash_shell}\n'
	return xtaskworkflows.Workflow{name: 'after_release', yaml: yaml}
}

fn guarded_steps(runner string) string {
	return '    if: ${steps.default_repository_owner_guard}
    runs-on: ${runner}
    steps:
'
}

fn rebuild_releases_page() string {
	return '  rebuild_releases_page:\n' + guarded_steps(linux_small) +
		refresh_cloud_releases() + revalidate_zed_dev()
}

fn refresh_cloud_releases() string {
	return r'    - name: after_release::rebuild_releases_page::refresh_cloud_releases
      run: curl -fX POST "https://cloud.zed.dev/releases/refresh?expect_tag=$TAG_NAME"
'
}

fn revalidate_zed_dev() string {
	return '    - name: after_release::rebuild_releases_page::revalidate_zed_dev
      run: \'curl -fX GET "https://zed.dev/api/revalidate?tag=releases" -H "Authorization: Bearer \$ZED_DEV_REVALIDATE_TOKEN"\'
      env:
        ZED_DEV_REVALIDATE_TOKEN: ${vars.zed_dev_revalidate_token}
'
}

fn deploy_docs() string {
	deps := docs.Dependencies{
		docs_amplitude_api_key: vars.docs_amplitude_api_key
		docs_consent_io_instance: vars.docs_consent_io_instance
		cloudflare_api_token: vars.cloudflare_api_token
		cloudflare_account_id: vars.cloudflare_account_id
	}
	call := docs.deploy_docs_workflow_call(docs_channel, tag_name_env, &deps)
	mut yaml := '  ${call.name}:\n    if: ${call.condition}\n    permissions:\n'
	for key, value in call.permissions {
		yaml += '      ${key}: ${value}\n'
	}
	yaml += '    uses: ${call.uses}\n    secrets:\n'
	for key, value in call.secrets {
		yaml += '      ${key}: ${value}\n'
	}
	yaml += '    with:\n'
	for key, value in call.inputs {
		yaml += '      ${key}: ${value}\n'
	}
	return yaml
}

fn post_to_discord() string {
	return '  post_to_discord:\n    needs:\n    - rebuild_releases_page\n' +
		guarded_steps(linux_small) + get_release_url() + get_content() + discord_webhook_action()
}

fn get_release_url() string {
	return r'    - id: get-release-url
      name: after_release::post_to_discord::get_release_url
      run: |
        if [ "$IS_PRERELEASE" == "true" ]; then
            URL="https://zed.dev/releases/preview"
        else
            URL="https://zed.dev/releases/stable"
        fi

        echo "URL=$URL" >> "$GITHUB_OUTPUT"
'
}

fn get_content() string {
	// v1.4.1
	return '    - id: get-content
      name: after_release::post_to_discord::get_content
      uses: 2428392/gh-truncate-string-action@b3ff790d21cf42af3ca7579146eedb93c8fb0757
      with:
        stringToTruncate: |
          📣 Zed [${tag_name}](<\${{ steps.get-release-url.outputs.URL }}>)  was just released!

          \${{ github.event.release.body || inputs.body }}
        maxLength: 2000
        truncationSymbol: \'...\'
'
}

fn discord_webhook_action() string {
	// v5.3.0
	return '    - name: after_release::post_to_discord::discord_webhook_action
      uses: tsickert/discord-webhook@c840d45a03a323fbc3f7507ac7769dbd91bfb164
      with:
        webhook-url: ${vars.discord_webhook_release_notes}
        content: \${{ steps.get-content.outputs.string }}
'
}

fn publish_winget() string {
	script, output := set_package_name()
	return '  publish_winget:\n    runs-on: self-32vcpu-windows-2022\n    steps:\n' +
		sync_winget_pkgs_fork() + script + winget_releaser(&output)
}

fn sync_winget_pkgs_fork() string {
	return r'    - name: after_release::publish_winget::sync_winget_pkgs_fork
      run: |
        $headers = @{
            "Authorization" = "Bearer $env:WINGET_TOKEN"
            "Accept" = "application/vnd.github+json"
            "X-GitHub-Api-Version" = "2022-11-28"
        }
        $body = @{ branch = "master" } | ConvertTo-Json
        $uri = "https://api.github.com/repos/$env:GITHUB_REPOSITORY_OWNER/winget-pkgs/merge-upstream"
        try {
            Invoke-RestMethod -Uri $uri -Method Post -Headers $headers -Body $body -ContentType "application/json"
            Write-Host "Successfully synced winget-pkgs fork"
        } catch {
            Write-Host "Fork sync response: $_"
            Write-Host "Continuing anyway - fork may already be up to date"
        }
      shell: pwsh
      env:
        WINGET_TOKEN: ' + vars.winget_token + '\n'
}

fn set_package_name() (string, steps.StepOutput) {
	output := steps.StepOutput{step_id: 'set-package-name', output: 'PACKAGE_NAME'}
	return '    - id: ${output.step_id}\n' + r'      name: after_release::publish_winget::set_package_name
      run: |
        if ($env:IS_PRERELEASE -eq "true") {
            $PACKAGE_NAME = "ZedIndustries.Zed.Preview"
        } else {
            $PACKAGE_NAME = "ZedIndustries.Zed"
        }

        echo "PACKAGE_NAME=$PACKAGE_NAME" >> $env:GITHUB_OUTPUT
      shell: pwsh
', output
}

fn winget_releaser(output &steps.StepOutput) string {
	// v2
	return '    - name: after_release::publish_winget::winget_releaser
      uses: vedantmgoyal9/winget-releaser@19e706d4c9121098010096f9c495a70a7518b30f
      with:
        identifier: ${output.str()}
        release-tag: ${tag_name}
        max-versions-to-keep: 5
        token: ${vars.winget_token}
'
}

enum Arch {
	x86_64
	aarch64
}

fn checkout(tagged bool) string {
	step := if tagged {
		steps.checkout_repo().with_ref(&tag_name).into_step()
	} else {
		steps.checkout_repo().into_step()
	}
	mut yaml := '    - name: ${step.name}\n      uses: ${step.uses}\n      with:\n'
	for key, value in step.inputs {
		yaml += '        ${key}: ${value.text}\n'
	}
	return yaml
}

fn publish_snap(arch Arch) string {
	runner := match arch {
		.x86_64 { 'ubuntu-24.04' }
		.aarch64 { 'ubuntu-24.04-arm' }
	}
	return '  publish_snap_${arch}:\n' + guarded_steps(runner) + checkout(true) +
		download_release_tarball(arch) + '    - name: release::publish_snap::setup_snapcraft
      uses: canonical/craft-actions/snapcraft/setup@d2add174925f9bca7b0a826010c8e1ce2a4bbc3d
      with:
        channel: latest/edge
    - name: ./script/snap-build --publish
      run: ./script/snap-build --publish
      env:
        SNAPCRAFT_STORE_CREDENTIALS: ${vars.snapcraft_store_credentials}
    timeout-minutes: 60
'
}

fn download_release_tarball(arch Arch) string {
	return '    - name: after_release::publish_snap::download_release_tarball
      run: gh release download "\$TAG_NAME" --repo="\$GITHUB_REPOSITORY" --pattern="zed-linux-${arch}.tar.gz" --dir=target/release
      env:
        GITHUB_TOKEN: ${vars.github_token}
'
}

fn create_sentry_release() string {
	return '  create_sentry_release:\n' + guarded_steps(linux_small) + checkout(false) +
		'    - name: release::create_sentry_release
      uses: getsentry/action-release@526942b68292201ac6bbb99b9a0747d4abee354c
      with:
        environment: production
      env:
        SENTRY_ORG: zed-dev
        SENTRY_PROJECT: zed
        SENTRY_AUTH_TOKEN: ${vars.sentry_auth_token}
'
}

fn notify_on_failure(needs &[]string) string {
	return '  notify_on_failure:
    needs:
    - ' + needs.join('\n    - ') + '
    if: failure()
    runs-on: ${linux_small}
    steps:
    - name: release::send_slack_message
      run: \'curl -X POST -H \'\'Content-type: application/json\'\' --data "\$(jq -n --arg text "\$SLACK_MESSAGE" \'\'{"text": \$text}\'\')" "\$SLACK_WEBHOOK"\'
      env:
        SLACK_WEBHOOK: ${vars.slack_webhook_workflow_failures}
        SLACK_MESSAGE: \'❌ \${{ github.workflow }} failed: \${{ github.server_url }}/\${{ github.repository }}/actions/runs/\${{ github.run_id }}\'
'
}
