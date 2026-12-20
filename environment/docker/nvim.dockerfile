####################
# Version pins: mise.toml at the repo root is the source of truth.
# The ARG defaults below are generated from it by `mise run pins:sync`
# (verified in CI by `pins:check`); `mise run docker:build` also injects
# them explicitly via --build-arg.
####################
# Base image with common dependencies
FROM ubuntu:26.04@sha256:f144425ff09be612d6d9ad965196e9cdc23dae1f42110a8a11a3e9a8198759f7 AS base

ARG DEBIAN_FRONTEND=noninteractive
ARG TZ=Asia/Tokyo
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Ubuntu removes superseded package versions from the archive, so =version
# pins break builds nondeterministically. Keep apt packages unpinned in this
# and the other apt-get RUNs below.
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends \
  # Common tools
  curl unzip wget ca-certificates git build-essential pkg-config \
  # Minimal locale support
  locales \
  && update-ca-certificates \
  # Generate only required locales (ja_JP, en_US) to reduce image size
  && printf 'ja_JP.UTF-8 UTF-8\n' > /etc/locale.gen \
  && printf 'en_US.UTF-8 UTF-8\n' >> /etc/locale.gen \
  && locale-gen \
  && update-locale LANG=ja_JP.UTF-8 \
  # TimeZone settings
  && ln -snf /usr/share/zoneinfo/"$TZ" /etc/localtime \
  && echo "$TZ" > /etc/timezone \
  && apt-get clean -y \
  && rm -rf /var/lib/apt/lists/*

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8
ENV LC_CTYPE=ja_JP.UTF-8

####################
# Stage 1: Build Neovim from source
FROM base AS nvim-builder

ARG NEOVIM_VERSION=0.12.7
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends \
  ninja-build gettext cmake \
  && git clone --depth 1 --branch "v$NEOVIM_VERSION" https://github.com/neovim/neovim /neovim \
  && make -C /neovim -j"$(nproc)" CMAKE_BUILD_TYPE=RelWithDebInfo \
  && make -C /neovim install DESTDIR=/neovim-install \
  && apt-get clean -y \
  && rm -rf /var/lib/apt/lists/*

####################
# Stage 2: Build Node runtime and npm tools
FROM base AS node-builder

ARG NODE_VERSION=26.14.0
ARG NPM_VERSION=12.2.3
ENV NODE_HOME="/opt/node"
ENV PATH="${NODE_HOME}/bin:${PATH}"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
WORKDIR /tmp/node
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends xz-utils \
  && ARCH="$(dpkg --print-architecture)" \
  && case "$ARCH" in \
  amd64) NODE_ARCH="linux-x64" ;; \
  arm64) NODE_ARCH="linux-arm64" ;; \
  *) echo "Unsupported arch: $ARCH" && exit 1 ;; \
  esac \
  && NODE_TARBALL="node-v${NODE_VERSION}-${NODE_ARCH}.tar.xz" \
  && NODE_URL="https://nodejs.org/dist/v${NODE_VERSION}/${NODE_TARBALL}" \
  && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$NODE_URL" -o "$NODE_TARBALL" \
  && SHA_URL="https://nodejs.org/dist/v${NODE_VERSION}/SHASUMS256.txt" \
  && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$SHA_URL" -o SHASUMS256.txt \
  && grep " ${NODE_TARBALL}$" SHASUMS256.txt | sha256sum -c - \
  && tar -xJf "$NODE_TARBALL" \
  && mkdir -p "$NODE_HOME" \
  && mv "node-v${NODE_VERSION}-${NODE_ARCH}"/* "$NODE_HOME"/ \
  && rm -rf "node-v${NODE_VERSION}-${NODE_ARCH}" "$NODE_TARBALL" SHASUMS256.txt \
  && npm install -g npm@"$NPM_VERSION" \
  && apt-get clean -y \
  && rm -rf /var/lib/apt/lists/*

COPY ./environment/tools/node/ /opt/npm-tools/
WORKDIR /opt/npm-tools
RUN --mount=type=cache,target=/root/.npm,sharing=locked \
  npm ci --omit=dev --no-audit --no-fund

####################
# Stage 3: Build Go toolchain and tools
FROM base AS go-builder

ARG GO_VERSION=1.27.5

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN ARCH="$(dpkg --print-architecture)" \
  && case "$ARCH" in \
  amd64) GO_ARCH="linux-amd64" ;; \
  arm64) GO_ARCH="linux-arm64" ;; \
  *) echo "Unsupported arch: $ARCH" && exit 1 ;; \
  esac \
  && GO_TARBALL="go${GO_VERSION}.${GO_ARCH}.tar.gz" \
  && GO_BASE_URL="https://dl.google.com/go" \
  && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "${GO_BASE_URL}/${GO_TARBALL}" -o "$GO_TARBALL" \
  && curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "${GO_BASE_URL}/${GO_TARBALL}.sha256" -o "${GO_TARBALL}.sha256" \
  && GO_HASH_REF="$(tr -d ' \r\n' < "${GO_TARBALL}.sha256")" \
  && GO_HASH_ACTUAL="$(sha256sum "$GO_TARBALL" | awk '{print $1}')" \
  && [ "$GO_HASH_ACTUAL" = "$GO_HASH_REF" ] || (echo "Go tarball checksum mismatch: expected=$GO_HASH_REF actual=$GO_HASH_ACTUAL" >&2; exit 1) \
  && tar -C /usr/local -xzf "$GO_TARBALL" \
  && rm "$GO_TARBALL" "${GO_TARBALL}.sha256"

ENV PATH="/usr/local/go/bin:${PATH}"
COPY ./environment/tools/go/go-tools.txt /tmp/go-tools.txt
# go-tools.txt is generated fully pinned by `mise run pins:sync`; the case
# guard below enforces that at build time since hadolint cannot see through
# "$pkg".
# hadolint ignore=DL3062
RUN --mount=type=cache,target=/root/.cache/go-build,sharing=locked \
    --mount=type=cache,target=/root/go/pkg/mod,sharing=locked \
    while read -r pkg; do \
      case "$pkg" in \
        *@*) ;; \
        *) echo "Unpinned go tool: $pkg" >&2; exit 1 ;; \
      esac; \
      for _ in 1 2 3 4 5; do \
        CGO_ENABLED=0 go install "$pkg" && continue 2; \
        sleep 2; \
      done; \
      echo "go install failed after 5 attempts: $pkg" >&2; \
      exit 1; \
    done < /tmp/go-tools.txt

####################
# Stage 4: Fetch StyLua and tree-sitter CLI binaries only
FROM base AS rust-tools-builder

ARG STYLUA_VERSION=2.6.0
ARG TREE_SITTER_CLI_VERSION=0.27.2
# Neither StyLua nor tree-sitter publishes a checksum file with its releases,
# so the per-asset sha256 is pinned in mise.toml [env] and synced here by
# pins:sync.
ARG STYLUA_SHA256_AMD64=a485f72bbfa22e4642e77a84b5edc2611a5cab7477b34e2e709dd8f78e919895
ARG STYLUA_SHA256_ARM64=8e67539e5fdf7a81cd03cf592b0df18d3bb96ee17a5ea5d9bf67b86387b903b0
ARG TREE_SITTER_CLI_SHA256_AMD64=7ed56d152c52437397b9fcaa43cf341f49933cecc1ca291843f0d347c6e2cb3a
ARG TREE_SITTER_CLI_SHA256_ARM64=34fcc5c4fa7bdd2058a2a45a03b6eb9a49b03a93b6d52ec750f99b1516d98d33
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) SL_ARCH="x86_64"; REF_SHA="$STYLUA_SHA256_AMD64" ;; \
    arm64) SL_ARCH="aarch64"; REF_SHA="$STYLUA_SHA256_ARM64" ;; \
    *) echo "Unsupported arch for stylua: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/JohnnyMorganz/StyLua/releases/download/v${STYLUA_VERSION}"; \
  TMPDIR="/tmp/stylua"; \
  mkdir -p "$TMPDIR"; \
  ZIP_NAME="stylua-linux-${SL_ARCH}.zip"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$ZIP_NAME" -o "$TMPDIR/$ZIP_NAME"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$ZIP_NAME" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "stylua checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  unzip -o "$TMPDIR/$ZIP_NAME" -d "$TMPDIR"; \
  install -m 0755 "$TMPDIR/stylua" /usr/local/bin/stylua; \
  rm -rf "$TMPDIR"
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) TS_ARCH="x64"; REF_SHA="$TREE_SITTER_CLI_SHA256_AMD64" ;; \
    arm64) TS_ARCH="arm64"; REF_SHA="$TREE_SITTER_CLI_SHA256_ARM64" ;; \
    *) echo "Unsupported arch for tree-sitter: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/tree-sitter/tree-sitter/releases/download/v${TREE_SITTER_CLI_VERSION}"; \
  TMPDIR="/tmp/tree-sitter"; \
  mkdir -p "$TMPDIR"; \
  GZ_NAME="tree-sitter-linux-${TS_ARCH}.gz"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$GZ_NAME" -o "$TMPDIR/$GZ_NAME"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$GZ_NAME" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "tree-sitter checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  gzip -dc "$TMPDIR/$GZ_NAME" > "$TMPDIR/tree-sitter"; \
  install -m 0755 "$TMPDIR/tree-sitter" /usr/local/bin/tree-sitter; \
  rm -rf "$TMPDIR"

####################
# Stage 5: Build Python venv with uv
FROM base AS python-builder

ARG UV_VERSION=0.13.13
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
# hadolint ignore=DL3008
RUN set -eux; \
  apt-get update; \
  apt-get install -y --no-install-recommends python3 python3-venv; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) UV_TARGET="x86_64-unknown-linux-gnu" ;; \
    arm64) UV_TARGET="aarch64-unknown-linux-gnu" ;; \
    *) echo "Unsupported arch for uv: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/astral-sh/uv/releases/download/${UV_VERSION}"; \
  TARBALL="uv-${UV_TARGET}.tar.gz"; \
  TMPDIR="/tmp/uv"; \
  mkdir -p "$TMPDIR"; \
  curl --proto '=https' --proto-redir '=https' --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$TARBALL" -o "$TMPDIR/$TARBALL"; \
  curl --proto '=https' --proto-redir '=https' --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$TARBALL.sha256" -o "$TMPDIR/$TARBALL.sha256"; \
  REF_SHA="$(awk '{print $1}' "$TMPDIR/$TARBALL.sha256")"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$TARBALL" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "uv tarball checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  tar -xzf "$TMPDIR/$TARBALL" -C "$TMPDIR"; \
  install -D -m 0755 -t "$HOME/.local/bin" "$TMPDIR/uv-${UV_TARGET}/uv" "$TMPDIR/uv-${UV_TARGET}/uvx"; \
  rm -rf "$TMPDIR"; \
  "$HOME/.local/bin/uv" --version >/dev/null; \
  apt-get clean -y; \
  rm -rf /var/lib/apt/lists/*

COPY ./environment/tools/python/pyproject.toml ./environment/tools/python/uv.lock /opt/python/
WORKDIR /opt/python
ARG ZIZMOR_VERSION=1.33.1
RUN export PATH="$HOME/.local/bin:$PATH" \
  && uv sync --project . --locked \
  && uv pip install --python .venv/bin/python "zizmor==${ZIZMOR_VERSION}"
WORKDIR /

####################
# Stage 6: Fetch hadolint binary only
FROM base AS hadolint-builder

ARG HADOLINT_VERSION=2.15.1
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) HL_ARCH="linux-x86_64" ;; \
    arm64) HL_ARCH="linux-arm64" ;; \
    *) echo "Unsupported arch for hadolint: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/hadolint/hadolint/releases/download/v${HADOLINT_VERSION}"; \
  TMPDIR="/tmp/hadolint"; \
  mkdir -p "$TMPDIR"; \
  BIN_NAME="hadolint-${HL_ARCH}"; \
  BIN_PATH="$TMPDIR/hadolint"; \
  SHA_PATH="$TMPDIR/checksums.sha256"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$BIN_NAME" -o "$BIN_PATH"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/checksums.sha256" -o "$SHA_PATH"; \
  REF_SHA="$(grep -E " \*?${BIN_NAME}\$" "$SHA_PATH" | awk '{print $1}')"; \
  [ -n "$REF_SHA" ] || (echo "hadolint checksum not found for $BIN_NAME in checksums.sha256" >&2; exit 1); \
  ACT_SHA="$(sha256sum "$BIN_PATH" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "hadolint checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  install -m 0755 "$BIN_PATH" /usr/local/bin/hadolint

####################
# Stage 7: Fetch Terraform CLI binary only
FROM base AS terraform-builder

ARG TERRAFORM_VERSION=1.17.3
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) TF_ARCH="linux_amd64" ;; \
    arm64) TF_ARCH="linux_arm64" ;; \
    *) echo "Unsupported arch for terraform: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}"; \
  TMPDIR="/tmp/terraform"; \
  mkdir -p "$TMPDIR"; \
  ZIP_NAME="terraform_${TERRAFORM_VERSION}_${TF_ARCH}.zip"; \
  SUMS_NAME="terraform_${TERRAFORM_VERSION}_SHA256SUMS"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$ZIP_NAME" -o "$TMPDIR/$ZIP_NAME"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$SUMS_NAME" -o "$TMPDIR/$SUMS_NAME"; \
  REF_SHA="$(grep " ${ZIP_NAME}$" "$TMPDIR/$SUMS_NAME" | awk '{print $1}')"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$ZIP_NAME" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "terraform zip checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  unzip -o "$TMPDIR/$ZIP_NAME" -d "$TMPDIR"; \
  install -m 0755 "$TMPDIR/terraform" /usr/local/bin/terraform

####################
# Stage 8: Fetch lua-language-server (LSP for editing this Neovim config itself)
FROM base AS lua-ls-builder

ARG LUA_LS_VERSION=3.19.2
# LuaLS publishes no aggregate checksum file with its releases (there is no
# equivalent of hadolint's checksums.sha256 or terraform's SHA256SUMS), so the
# per-asset sha256 is pinned in mise.toml [env] and synced here by pins:sync.
ARG LUA_LS_SHA256_AMD64=93ad326b10f6c00911dd8c450fa098332dbd8f9f45d1052f5636a2d54479b947
ARG LUA_LS_SHA256_ARM64=17b8e401a874440adeb649e5024c364f2bb9d15156c74a40e56d1ae9a1b2e4f2
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) LS_ARCH="linux-x64"; REF_SHA="$LUA_LS_SHA256_AMD64" ;; \
    arm64) LS_ARCH="linux-arm64"; REF_SHA="$LUA_LS_SHA256_ARM64" ;; \
    *) echo "Unsupported arch for lua-language-server: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/LuaLS/lua-language-server/releases/download/${LUA_LS_VERSION}"; \
  TMPDIR="/tmp/lua-language-server"; \
  mkdir -p "$TMPDIR"; \
  TARBALL="lua-language-server-${LUA_LS_VERSION}-${LS_ARCH}.tar.gz"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$TARBALL" -o "$TMPDIR/$TARBALL"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$TARBALL" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "lua-language-server checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  mkdir -p /opt/lua-language-server; \
  tar -xzf "$TMPDIR/$TARBALL" -C /opt/lua-language-server; \
  rm -rf "$TMPDIR"

####################
# Stage 9: Fetch marksman binary only (Markdown LSP: symbols, links, rename)
FROM base AS marksman-builder

ARG MARKSMAN_VERSION=2026-02-08
# marksman publishes no aggregate checksum file with its releases (there is no
# equivalent of hadolint's checksums.sha256 or terraform's SHA256SUMS), so the
# per-asset sha256 is pinned in mise.toml [env] and synced here by pins:sync.
ARG MARKSMAN_SHA256_AMD64=be5098e8213219269c47fc0d916a66fa31ce0602ec967475c722260aabf26087
ARG MARKSMAN_SHA256_ARM64=db8e124527f7f8048e3e6c91821b9c52ef173d92c01e47d221bf1337afd962fb
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
RUN set -eux; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) MS_ARCH="x64"; REF_SHA="$MARKSMAN_SHA256_AMD64" ;; \
    arm64) MS_ARCH="arm64"; REF_SHA="$MARKSMAN_SHA256_ARM64" ;; \
    *) echo "Unsupported arch for marksman: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/artempyanykh/marksman/releases/download/${MARKSMAN_VERSION}"; \
  TMPDIR="/tmp/marksman"; \
  mkdir -p "$TMPDIR"; \
  BIN_PATH="$TMPDIR/marksman"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/marksman-linux-${MS_ARCH}" -o "$BIN_PATH"; \
  ACT_SHA="$(sha256sum "$BIN_PATH" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "marksman checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  install -m 0755 "$BIN_PATH" /usr/local/bin/marksman; \
  rm -rf "$TMPDIR"

####################
# Stage 10: Fetch ShellCheck binary only
FROM base AS shellcheck-builder

ARG SHELLCHECK_VERSION=0.12.0
ARG SHELLCHECK_SHA256_AMD64=28827970d4166f58329182a0593f506ea54b40e34f18414ff43392baff9dc754
ARG SHELLCHECK_SHA256_ARM64=ce1d8583a588c1065afc6808ee2d80746d463228323281e625300b3c5df35491
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
# hadolint ignore=DL3008
RUN set -eux; \
  apt-get update; \
  apt-get install -y --no-install-recommends xz-utils; \
  ARCH="$(dpkg --print-architecture)"; \
  case "$ARCH" in \
    amd64) SC_ARCH="x86_64"; REF_SHA="$SHELLCHECK_SHA256_AMD64" ;; \
    arm64) SC_ARCH="aarch64"; REF_SHA="$SHELLCHECK_SHA256_ARM64" ;; \
    *) echo "Unsupported arch for shellcheck: $ARCH" >&2; exit 1 ;; \
  esac; \
  BASE_URL="https://github.com/koalaman/shellcheck/releases/download/v${SHELLCHECK_VERSION}"; \
  TMPDIR="/tmp/shellcheck"; \
  mkdir -p "$TMPDIR"; \
  TAR_NAME="shellcheck-v${SHELLCHECK_VERSION}.linux.${SC_ARCH}.tar.xz"; \
  curl --retry 5 --retry-all-errors --retry-delay 2 -fsSL "$BASE_URL/$TAR_NAME" -o "$TMPDIR/$TAR_NAME"; \
  ACT_SHA="$(sha256sum "$TMPDIR/$TAR_NAME" | awk '{print $1}')"; \
  [ "$ACT_SHA" = "$REF_SHA" ] || (echo "shellcheck checksum mismatch: expected=$REF_SHA actual=$ACT_SHA" >&2; exit 1); \
  tar -xJf "$TMPDIR/$TAR_NAME" -C "$TMPDIR"; \
  install -m 0755 "$TMPDIR/shellcheck-v${SHELLCHECK_VERSION}/shellcheck" /usr/local/bin/shellcheck; \
  rm -rf "$TMPDIR" /var/lib/apt/lists/*

####################
# Final stage
FROM base

COPY ./nvim/config/.bash_profile /root/
COPY ./nvim/config/.bashrc /root/

# The number in libicu78 is the soname, not a version pin: marksman is a .NET
# binary that aborts at startup without ICU, and Ubuntu ships no unversioned
# runtime package. Bumping the base image may require a new number here.
# hadolint ignore=DL3008
RUN apt-get update && apt-get install -y --no-install-recommends \
  ripgrep fd-find python3 mysql-client luarocks \
  libicu78 \
  && mkdir -p /root/.local/state/nvim/undo \
  && apt-get autoremove -y \
  && apt-get clean -y \
  && rm -rf /var/lib/apt/lists/*

ENV PYTHONIOENCODING=utf-8

####################
# Bring toolchains and Neovim from builders
COPY --from=go-builder /usr/local/go/ /usr/local/go/
COPY --from=go-builder /root/go/bin/ /root/go/bin/
COPY --from=hadolint-builder /usr/local/bin/hadolint /usr/local/bin/hadolint
COPY --from=terraform-builder /usr/local/bin/terraform /usr/local/bin/terraform
COPY --from=nvim-builder /neovim-install/ /
COPY --from=node-builder /opt/node/ /opt/node/
COPY --from=node-builder /opt/npm-tools/ /opt/npm-tools/
COPY --from=python-builder /opt/python/.venv/ /opt/python/.venv/
COPY --from=python-builder /root/.local/bin/uv /usr/local/bin/uv
COPY --from=python-builder /root/.local/bin/uvx /usr/local/bin/uvx
COPY --from=rust-tools-builder /usr/local/bin/stylua /usr/local/bin/stylua
COPY --from=rust-tools-builder /usr/local/bin/tree-sitter /usr/local/bin/tree-sitter
COPY --from=lua-ls-builder /opt/lua-language-server/ /opt/lua-language-server/
COPY --from=marksman-builder /usr/local/bin/marksman /usr/local/bin/marksman
COPY --from=shellcheck-builder /usr/local/bin/shellcheck /usr/local/bin/shellcheck

ENV PATH="/opt/python/.venv/bin:/opt/node/bin:/opt/npm-tools/node_modules/.bin:/usr/local/go/bin:/root/go/bin:/opt/lua-language-server/bin:${PATH}"
ENV NODE_PATH="/opt/npm-tools/node_modules"

####################
# Copy Neovim configs after build for better caching
COPY ./nvim/config/init.lua ./nvim/config/lazy-lock.json /root/.config/nvim/
COPY ./nvim/config/lua/ /root/.config/nvim/lua/
RUN nvim --headless "+Lazy! restore" +qa
RUN --mount=type=bind,source=nvim,target=/tmp/nvim \
    --mount=type=tmpfs,target=/root/.local/state \
    --mount=type=tmpfs,target=/root/.cache/nvim \
    nvim --headless -c "luafile /tmp/nvim/tests/smoke_test.lua"
COPY ./environment/tools/python/ruff.toml /root/.config/ruff/

WORKDIR /workspace

HEALTHCHECK --interval=10m --timeout=30s --retries=3 \
  CMD ["nvim", "--headless", "-c", "if v:errmsg !=# '' | cquit | endif", "-c", "qall"]
