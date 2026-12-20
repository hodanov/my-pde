#!/usr/bin/env bash
# Regenerate pinned artifacts from mise.toml (single source of truth):
#   - environment/tools/go/go-tools.txt (consumed by the Docker image build)
#   - ARG defaults in environment/docker/nvim.dockerfile
#   - dotfiles/mise/go-tools.toml (global mise config, linked by `mise run dotfiles-link`)
# Run via `mise run pins:sync`; CI verifies sync with `mise run pins:check`.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
MISE_TOML="$ROOT/mise.toml"
GO_TOOLS="$ROOT/environment/tools/go/go-tools.txt"
DOCKERFILE="$ROOT/environment/docker/nvim.dockerfile"
GLOBAL_GO_TOOLS="$ROOT/dotfiles/mise/go-tools.toml"

# Extract the value of a `key = "value"` line. Pass quoted keys as-is
# (e.g. '"go:golang.org/x/tools/gopls"').
pin() {
	local value
	value=$(sed -n "s|^${1} = \"\(.*\)\"$|\1|p" "$MISE_TOML" | head -1)
	if [ -z "$value" ]; then
		echo "sync-pins: pin not found in mise.toml: ${1}" >&2
		exit 1
	fi
	printf '%s' "$value"
}

goimports=$(pin '"go:golang.org/x/tools/cmd/goimports"')
gopls=$(pin '"go:golang.org/x/tools/gopls"')
dlv=$(pin '"go:github.com/go-delve/delve/cmd/dlv"')
golangci_lint=$(pin 'golangci-lint')
langserver=$(pin '"go:github.com/nametake/golangci-lint-langserver"')
terraform_ls=$(pin 'terraform-ls')
tflint=$(pin 'tflint')
shfmt=$(pin 'shfmt')
actionlint=$(pin 'actionlint')

# NOTE: no comments or blank lines — the Dockerfile `go install`s every line.
cat >"$GO_TOOLS" <<EOF
golang.org/x/tools/cmd/goimports@v${goimports}
golang.org/x/tools/gopls@v${gopls}
github.com/go-delve/delve/cmd/dlv@v${dlv}
github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v${golangci_lint}
github.com/nametake/golangci-lint-langserver@v${langserver}
github.com/hashicorp/terraform-ls@v${terraform_ls}
github.com/terraform-linters/tflint@v${tflint}
mvdan.cc/sh/v3/cmd/shfmt@v${shfmt}
github.com/rhysd/actionlint/cmd/actionlint@v${actionlint}
EOF
echo "Generated $GO_TOOLS"

go_version=$(pin 'go')

cat >"$GLOBAL_GO_TOOLS" <<EOF
# Generated from mise.toml by \`mise run pins:sync\`. Do not edit.
[tools]
go = "${go_version}"
golangci-lint = "${golangci_lint}"
"go:golang.org/x/tools/gopls" = "${gopls}"
EOF
echo "Generated $GLOBAL_GO_TOOLS"

node_version=$(pin 'node')
neovim_version=$(pin 'NEOVIM_VERSION')
npm_version=$(pin 'NPM_VERSION')
tree_sitter_cli_version=$(pin 'TREE_SITTER_CLI_VERSION')
uv_version=$(pin 'UV_VERSION')
stylua_version=$(pin 'stylua')
shellcheck_version=$(pin 'shellcheck')
terraform_version=$(pin 'TERRAFORM_VERSION')
hadolint_version=$(pin 'hadolint')
zizmor_version=$(pin 'zizmor')
lua_ls_version=$(pin 'LUA_LS_VERSION')
marksman_version=$(pin 'MARKSMAN_VERSION')
lua_ls_sha256_amd64=$(pin 'LUA_LS_SHA256_AMD64')
lua_ls_sha256_arm64=$(pin 'LUA_LS_SHA256_ARM64')
marksman_sha256_amd64=$(pin 'MARKSMAN_SHA256_AMD64')
marksman_sha256_arm64=$(pin 'MARKSMAN_SHA256_ARM64')
stylua_sha256_amd64=$(pin 'STYLUA_SHA256_AMD64')
stylua_sha256_arm64=$(pin 'STYLUA_SHA256_ARM64')
tree_sitter_cli_sha256_amd64=$(pin 'TREE_SITTER_CLI_SHA256_AMD64')
tree_sitter_cli_sha256_arm64=$(pin 'TREE_SITTER_CLI_SHA256_ARM64')
shellcheck_sha256_amd64=$(pin 'SHELLCHECK_SHA256_AMD64')
shellcheck_sha256_arm64=$(pin 'SHELLCHECK_SHA256_ARM64')

sed -i.bak -E \
	-e "s|^ARG GO_VERSION(=.*)?$|ARG GO_VERSION=${go_version}|" \
	-e "s|^ARG NODE_VERSION(=.*)?$|ARG NODE_VERSION=${node_version}|" \
	-e "s|^ARG NEOVIM_VERSION(=.*)?$|ARG NEOVIM_VERSION=${neovim_version}|" \
	-e "s|^ARG NPM_VERSION(=.*)?$|ARG NPM_VERSION=${npm_version}|" \
	-e "s|^ARG TREE_SITTER_CLI_VERSION(=.*)?$|ARG TREE_SITTER_CLI_VERSION=${tree_sitter_cli_version}|" \
	-e "s|^ARG UV_VERSION(=.*)?$|ARG UV_VERSION=${uv_version}|" \
	-e "s|^ARG STYLUA_VERSION(=.*)?$|ARG STYLUA_VERSION=${stylua_version}|" \
	-e "s|^ARG SHELLCHECK_VERSION(=.*)?$|ARG SHELLCHECK_VERSION=${shellcheck_version}|" \
	-e "s|^ARG TERRAFORM_VERSION(=.*)?$|ARG TERRAFORM_VERSION=${terraform_version}|" \
	-e "s|^ARG HADOLINT_VERSION(=.*)?$|ARG HADOLINT_VERSION=${hadolint_version}|" \
	-e "s|^ARG ZIZMOR_VERSION(=.*)?$|ARG ZIZMOR_VERSION=${zizmor_version}|" \
	-e "s|^ARG LUA_LS_VERSION(=.*)?$|ARG LUA_LS_VERSION=${lua_ls_version}|" \
	-e "s|^ARG MARKSMAN_VERSION(=.*)?$|ARG MARKSMAN_VERSION=${marksman_version}|" \
	-e "s|^ARG LUA_LS_SHA256_AMD64(=.*)?$|ARG LUA_LS_SHA256_AMD64=${lua_ls_sha256_amd64}|" \
	-e "s|^ARG LUA_LS_SHA256_ARM64(=.*)?$|ARG LUA_LS_SHA256_ARM64=${lua_ls_sha256_arm64}|" \
	-e "s|^ARG MARKSMAN_SHA256_AMD64(=.*)?$|ARG MARKSMAN_SHA256_AMD64=${marksman_sha256_amd64}|" \
	-e "s|^ARG MARKSMAN_SHA256_ARM64(=.*)?$|ARG MARKSMAN_SHA256_ARM64=${marksman_sha256_arm64}|" \
	-e "s|^ARG STYLUA_SHA256_AMD64(=.*)?$|ARG STYLUA_SHA256_AMD64=${stylua_sha256_amd64}|" \
	-e "s|^ARG STYLUA_SHA256_ARM64(=.*)?$|ARG STYLUA_SHA256_ARM64=${stylua_sha256_arm64}|" \
	-e "s|^ARG TREE_SITTER_CLI_SHA256_AMD64(=.*)?$|ARG TREE_SITTER_CLI_SHA256_AMD64=${tree_sitter_cli_sha256_amd64}|" \
	-e "s|^ARG TREE_SITTER_CLI_SHA256_ARM64(=.*)?$|ARG TREE_SITTER_CLI_SHA256_ARM64=${tree_sitter_cli_sha256_arm64}|" \
	-e "s|^ARG SHELLCHECK_SHA256_AMD64(=.*)?$|ARG SHELLCHECK_SHA256_AMD64=${shellcheck_sha256_amd64}|" \
	-e "s|^ARG SHELLCHECK_SHA256_ARM64(=.*)?$|ARG SHELLCHECK_SHA256_ARM64=${shellcheck_sha256_arm64}|" \
	"$DOCKERFILE"
rm -f "${DOCKERFILE}.bak"
echo "Synced ARG defaults in $DOCKERFILE"
