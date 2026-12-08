module extensionworkflowrollout

const repositories_script = 'const repos = await github.paginate(github.rest.repos.listForOrg, {\n    org: \'zed-extensions\',\n    type: \'public\',\n    per_page: 100,\n});\n\nlet filteredRepos = repos\n    .filter(repo => !repo.archived)\n    .map(repo => repo.name);\n\nconst filterInput = process.env.FILTER_REPOS.trim();\nif (filterInput.length > 0) {\n    const allowedNames = filterInput.split(\',\').map(s => s.trim()).filter(s => s.length > 0);\n    filteredRepos = filteredRepos.filter(name => allowedNames.includes(name));\n    console.log(`Filter applied. Matched \${filteredRepos.length} repos from \${allowedNames.length} requested.`);\n}\n\nconsole.log(`Found \${filteredRepos.length} extension repos`);\nreturn filteredRepos;\n'

const previous_tag_script = 'PREV_COMMIT=\$(git rev-parse "extension-workflows^{commit}" 2>/dev/null || echo "")\nif [ -z "\$PREV_COMMIT" ]; then\n    echo "::error::No previous rollout tag \'extension-workflows\' found. Cannot determine file changes."\n    exit 1\nfi\necho "Found previous rollout at commit: \$PREV_COMMIT"\necho "prev_commit=\$PREV_COMMIT" >> "\$GITHUB_OUTPUT"\n'

const removed_files_script = 'for workflow_type in "ci" "shared"; do\n    if [ "\$workflow_type" = "ci" ]; then\n        WORKFLOW_DIR="extensions/workflows"\n    else\n        WORKFLOW_DIR="extensions/workflows/shared"\n    fi\n\n    REMOVED=\$(git diff --name-status -M "\$PREV_COMMIT" HEAD -- "\$WORKFLOW_DIR" | \\\n        awk \'/^D/ { print \$2 } /^R/ { print \$2 }\' | \\\n        xargs -I{} basename {} 2>/dev/null | \\\n        tr \'\\n\' \' \' || echo "")\n    REMOVED=\$(echo "\$REMOVED" | xargs)\n\n    echo "Removed files for \$workflow_type: \$REMOVED"\n    echo "removed_\${workflow_type}=\$REMOVED" >> "\$GITHUB_OUTPUT"\ndone\n'

const generate_script = 'cargo xtask workflows "\$COMMIT_SHA"\n'

const sync_script = 'mkdir -p extension/.github/workflows\n\nif [ "\$MATRIX_REPO" = "workflows" ]; then\n    REMOVED_FILES="\$REMOVED_CI"\nelse\n    REMOVED_FILES="\$REMOVED_SHARED"\nfi\n\ncd extension/.github/workflows\n\nif [ -n "\$REMOVED_FILES" ]; then\n    for file in \$REMOVED_FILES; do\n        if [ -f "\$file" ]; then\n            rm -f "\$file"\n        fi\n    done\nfi\n\ncd - > /dev/null\n\nif [ "\$MATRIX_REPO" = "workflows" ]; then\n    cp workflow-files/*.yml extension/.github/workflows/\nelse\n    cp workflow-files/shared/*.yml extension/.github/workflows/\nfi\n'

const short_sha_script = 'echo "sha_short=\$(echo "\$GITHUB_SHA" | cut -c1-7)" >> "\$GITHUB_OUTPUT"\n'

const pr_body_template = 'This PR updates the CI workflow files from the main Zed repository\nbased on the commit zed-industries/zed@\${{ github.sha }}\n\n{context_input}\n'

const auto_merge_script = 'if [ -n "\$PR_NUMBER" ]; then\n    gh pr merge "\$PR_NUMBER" --auto --squash\nfi\n'
