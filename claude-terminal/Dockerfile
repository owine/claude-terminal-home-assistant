# Home Assistant base image — multi-arch minimal Alpine; buildx selects the arch per build.
# For local testing, override with --build-arg BUILD_FROM=ghcr.io/home-assistant/base:3.24
ARG BUILD_FROM=ghcr.io/home-assistant/base:3.24@sha256:5021aac8a4b7f2a1397e23a9749dfe9f736463ffa471df6b200216c68d530fe6
FROM ${BUILD_FROM}

# io.hass.type: the base image sets "base", and the builder action stamps only
# io.hass.version and io.hass.arch, so without this the published image says it
# is a base image. The Supervisor sets "app" itself only when it builds one.
LABEL \
  io.hass.type="app" \
  org.opencontainers.image.title="Claude Terminal Prowine" \
  org.opencontainers.image.description="Enhanced terminal interface for Claude Code CLI" \
  org.opencontainers.image.source="https://github.com/owine/claude-terminal-home-assistant" \
  org.opencontainers.image.licenses="MIT"

# Upgrade base packages for security patches, then install dependencies in one layer
# Node.js and npm kept for wrapper service dependency
#
# APK_REFRESH makes a release rebuild this layer. The publish build reuses
# cached layers (GitHub Actions cache and the registry's :latest), and the pins
# below name direct packages only: with no pin changed, the cached layer is
# reused and transitive packages never pick up Alpine's security fixes. 2.11.0
# shipped libexpat 2.8.5 (CVE-2026-77214) that way while 2.9.0 was in the repo.
# publish.yml passes a value unique to the run, so every release reinstalls
# from the current index; test builds pass nothing and keep their cache.
# Docker already treats a changed ARG as a cache miss at the next RUN; the
# echo names it there too, and logs which refresh a build used.
ARG APK_REFRESH=""
RUN echo "apk refresh: ${APK_REFRESH:-none}" \
    && apk upgrade --no-cache \
    && apk add --no-cache \
    bash=5.3.9-r1 \
    curl=8.23.0-r0 \
    git=2.54.1-r0 \
    jq=1.8.2-r0 \
    nano=9.4-r0 \
    nodejs=24.24.0-r0 \
    npm=11.12.1-r0 \
    py3-aiohttp=3.13.5-r0 \
    py3-beautifulsoup4=4.15.0-r0 \
    py3-pip=26.1.2-r1 \
    py3-requests=2.33.1-r0 \
    py3-yaml=6.0.3-r2 \
    python3=3.14.11-r0 \
    tmux=3.7c-r0 \
    tree=2.3.2-r0 \
    ttyd=1.7.7-r0 \
    vim=9.2.1611-r0 \
    wget=1.25.0-r3 \
    yq-go=4.53.3-r2 \
    && rm -f /usr/bin/tempio

# The rm above drops tempio, the base image's config-templating binary: nothing
# in this app or the base image's s6/bashio scripts runs it, and its Go build
# carried 24 suppressed CVEs in .trivyignore.yaml. Its bytes stay in the base
# layer, but it is gone from the filesystem the app and Trivy see (Trivy
# applies the whiteout). The smoke test asserts it stays gone.

# Install Claude Code CLI with version pinning and integrity checking
# Downloads specific version with SHA256 verification from manifest
# renovate: datasource=custom.claude-code
ARG CLAUDE_VERSION=2.1.352
# Pipes without pipefail: a failed stage leaves EXPECTED_SHA empty, which the
# [ -z ] guard rejects; an empty ACTUAL_SHA then fails the != comparison.
# hadolint ignore=DL4006
RUN set -eux; \
    # Detect platform for Alpine Linux (musl-based)
    case "$(uname -m)" in \
        x86_64)  PLATFORM="linux-x64-musl" ;; \
        aarch64) PLATFORM="linux-arm64-musl" ;; \
        *)       echo "Unsupported architecture: $(uname -m)" && exit 1 ;; \
    esac; \
    \
    # Base URL for Claude Code distribution
    BASE_URL="https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases"; \
    \
    # Download and parse manifest for SHA256 checksum
    echo "Fetching Claude Code v${CLAUDE_VERSION} manifest..."; \
    MANIFEST=$(curl -fsSL "${BASE_URL}/${CLAUDE_VERSION}/manifest.json"); \
    EXPECTED_SHA=$(echo "$MANIFEST" | jq -r ".platforms.\"${PLATFORM}\".checksum"); \
    \
    # Validate checksum format
    if [ -z "$EXPECTED_SHA" ] || [ "$EXPECTED_SHA" = "null" ]; then \
        echo "ERROR: No checksum found for platform ${PLATFORM} in manifest"; \
        exit 1; \
    fi; \
    \
    # Download Claude Code binary
    echo "Downloading Claude Code v${CLAUDE_VERSION} for ${PLATFORM}..."; \
    curl -fsSL "${BASE_URL}/${CLAUDE_VERSION}/${PLATFORM}/claude" -o /tmp/claude; \
    \
    # Verify SHA256 checksum
    echo "Verifying binary integrity..."; \
    ACTUAL_SHA=$(sha256sum /tmp/claude | cut -d' ' -f1); \
    if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then \
        echo "ERROR: SHA256 mismatch!"; \
        echo "Expected: $EXPECTED_SHA"; \
        echo "Got:      $ACTUAL_SHA"; \
        rm -f /tmp/claude; \
        exit 1; \
    fi; \
    \
    # Install verified binary to /root/.local/bin (native binary location)
    echo "Installing Claude Code v${CLAUDE_VERSION}..."; \
    mkdir -p /root/.local/bin; \
    mv /tmp/claude /root/.local/bin/claude; \
    chmod +x /root/.local/bin/claude; \
    \
    # Verify installation (PATH will include /root/.local/bin at runtime)
    /root/.local/bin/claude --version

# Install uv for running ha-mcp (Python package manager/runner) with SHA256 verification
# ha-mcp must build on Alpine's python3 (pinned above). Its uv sync step forbids
# uv-managed Pythons, so it fails if python3 stops satisfying requires-python.
# renovate: datasource=github-releases depName=astral-sh/uv
ARG UV_VERSION=0.14.0
# Pipes without pipefail: a failed stage leaves EXPECTED_SHA empty, which the
# [ -z ] guard rejects; an empty ACTUAL_SHA then fails the != comparison.
# hadolint ignore=DL4006
RUN set -eux; \
    # Detect platform for Alpine Linux (musl-based)
    case "$(uname -m)" in \
        x86_64)  PLATFORM="x86_64-unknown-linux-musl" ;; \
        aarch64) PLATFORM="aarch64-unknown-linux-musl" ;; \
        *)       echo "Unsupported architecture: $(uname -m)" && exit 1 ;; \
    esac; \
    \
    # Base URL for uv releases
    BASE_URL="https://github.com/astral-sh/uv/releases/download/${UV_VERSION}"; \
    TARBALL="uv-${PLATFORM}.tar.gz"; \
    \
    # Download checksum file for this specific platform
    echo "Fetching uv v${UV_VERSION} checksum for ${PLATFORM}..."; \
    curl -fsSL "${BASE_URL}/${TARBALL}.sha256" -o /tmp/uv.sha256; \
    \
    # Extract expected checksum (format: "checksum  filename")
    EXPECTED_SHA=$(cat /tmp/uv.sha256 | awk '{print $1}'); \
    \
    # Validate checksum format
    if [ -z "$EXPECTED_SHA" ] || [ "$EXPECTED_SHA" = "null" ]; then \
        echo "ERROR: No checksum found for ${TARBALL}"; \
        exit 1; \
    fi; \
    \
    # Download uv tarball
    echo "Downloading uv v${UV_VERSION} for ${PLATFORM}..."; \
    curl -fsSL "${BASE_URL}/${TARBALL}" -o /tmp/uv.tar.gz; \
    \
    # Verify SHA256 checksum
    echo "Verifying binary integrity..."; \
    ACTUAL_SHA=$(sha256sum /tmp/uv.tar.gz | awk '{print $1}'); \
    if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then \
        echo "ERROR: SHA256 mismatch!"; \
        echo "Expected: $EXPECTED_SHA"; \
        echo "Got:      $ACTUAL_SHA"; \
        rm -f /tmp/uv*; \
        exit 1; \
    fi; \
    \
    # Install verified binary
    echo "Installing uv v${UV_VERSION}..."; \
    mkdir -p /root/.local/bin; \
    tar -xzf /tmp/uv.tar.gz -C /tmp; \
    mv /tmp/uv-${PLATFORM}/uv /root/.local/bin/uv; \
    mv /tmp/uv-${PLATFORM}/uvx /root/.local/bin/uvx; \
    chmod +x /root/.local/bin/uv /root/.local/bin/uvx; \
    ln -sf /root/.local/bin/uv /usr/local/bin/uv; \
    ln -sf /root/.local/bin/uvx /usr/local/bin/uvx; \
    rm -rf /tmp/uv*; \
    \
    # The tarball has no license files, so take them from the same release tag
    mkdir -p /usr/share/licenses/uv; \
    for f in LICENSE-APACHE LICENSE-MIT; do \
        curl -fsSL --proto '=https' --tlsv1.2 -o "/usr/share/licenses/uv/$f" \
            "https://raw.githubusercontent.com/astral-sh/uv/${UV_VERSION}/$f"; \
    done; \
    \
    # Verify installation
    /usr/local/bin/uv --version

# Install Home Assistant CLI (ha command)
# Download appropriate binary based on build architecture
#
# NOTE: this is the one download here that is NOT checksum-verified, and that is
# an upstream limitation rather than an oversight: home-assistant/cli publishes
# only the two raw binaries (ha_amd64, ha_aarch64) as release assets, with no
# checksums file to verify against. Pinning a checksum locally instead would
# break the build on every Renovate version bump, since Renovate updates the
# version but cannot compute the new digest.
#
# What is enforced: TLS 1.2+ over HTTPS only (--proto '=https' rejects a plaintext
# redirect), an exact pinned release tag, and - as with gh and uv - actually
# running the binary, so a truncated or corrupt download fails the build here
# rather than at runtime inside a user's app.
# renovate: datasource=github-releases depName=home-assistant/cli
ARG HA_CLI_VERSION=6.2.0
ARG TARGETARCH
RUN set -eux; \
    case "${TARGETARCH}" in \
        amd64)   HA_ARCH="amd64" ;; \
        arm64)   HA_ARCH="aarch64" ;; \
        *)       echo "Unsupported architecture: ${TARGETARCH}" && exit 1 ;; \
    esac; \
    \
    echo "Installing Home Assistant CLI ${HA_CLI_VERSION} for ${HA_ARCH}..."; \
    curl -fsSL --proto '=https' --tlsv1.2 -o /usr/bin/ha \
        "https://github.com/home-assistant/cli/releases/download/${HA_CLI_VERSION}/ha_${HA_ARCH}"; \
    chmod +x /usr/bin/ha; \
    \
    # The release is a bare binary, so take its license from the same tag
    mkdir -p /usr/share/licenses/home-assistant-cli; \
    curl -fsSL --proto '=https' --tlsv1.2 -o /usr/share/licenses/home-assistant-cli/LICENSE \
        "https://raw.githubusercontent.com/home-assistant/cli/${HA_CLI_VERSION}/LICENSE"; \
    \
    # Verify installation. `ha` has no --version flag (it is a Supervisor API
    # client, and every subcommand needs one); --help exits 0 offline and is
    # enough to prove the binary downloaded intact and executes.
    ha --help > /dev/null; \
    echo "Home Assistant CLI ${HA_CLI_VERSION} installed successfully"

# Install GitHub CLI (gh command) with SHA256 verification
# Download appropriate binary based on build architecture
# renovate: datasource=github-releases depName=cli/cli
ARG GH_CLI_VERSION=2.108.0
# Pipes without pipefail: a failed stage leaves EXPECTED_SHA empty, which the
# [ -z ] guard rejects; an empty ACTUAL_SHA then fails the != comparison.
# hadolint ignore=DL4006
RUN set -eux; \
    # Determine architecture
    case "${TARGETARCH}" in \
        amd64)   GH_ARCH="amd64" ;; \
        arm64)   GH_ARCH="arm64" ;; \
        *)       echo "Unsupported architecture for gh: ${TARGETARCH}" && exit 1 ;; \
    esac; \
    \
    # Base URL for GitHub CLI releases
    BASE_URL="https://github.com/cli/cli/releases/download/v${GH_CLI_VERSION}"; \
    TARBALL="gh_${GH_CLI_VERSION}_linux_${GH_ARCH}.tar.gz"; \
    \
    # Download checksums file
    echo "Fetching GitHub CLI v${GH_CLI_VERSION} checksums..."; \
    curl -fsSL "${BASE_URL}/gh_${GH_CLI_VERSION}_checksums.txt" -o /tmp/gh_checksums.txt; \
    \
    # Extract expected checksum for our platform
    EXPECTED_SHA=$(grep "${TARBALL}" /tmp/gh_checksums.txt | awk '{print $1}'); \
    \
    # Validate checksum format
    if [ -z "$EXPECTED_SHA" ] || [ "$EXPECTED_SHA" = "null" ]; then \
        echo "ERROR: No checksum found for ${TARBALL}"; \
        exit 1; \
    fi; \
    \
    # Download binary tarball
    echo "Downloading GitHub CLI v${GH_CLI_VERSION} for ${GH_ARCH}..."; \
    curl -fsSL "${BASE_URL}/${TARBALL}" -o /tmp/gh.tar.gz; \
    \
    # Verify SHA256 checksum
    echo "Verifying binary integrity..."; \
    ACTUAL_SHA=$(sha256sum /tmp/gh.tar.gz | awk '{print $1}'); \
    if [ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]; then \
        echo "ERROR: SHA256 mismatch!"; \
        echo "Expected: $EXPECTED_SHA"; \
        echo "Got:      $ACTUAL_SHA"; \
        rm -f /tmp/gh*; \
        exit 1; \
    fi; \
    \
    # Install verified binary
    echo "Installing GitHub CLI v${GH_CLI_VERSION}..."; \
    tar -xzf /tmp/gh.tar.gz -C /tmp; \
    mv /tmp/gh_${GH_CLI_VERSION}_linux_${GH_ARCH}/bin/gh /usr/bin/gh; \
    chmod +x /usr/bin/gh; \
    mkdir -p /usr/share/licenses/github-cli; \
    mv /tmp/gh_${GH_CLI_VERSION}_linux_${GH_ARCH}/LICENSE /usr/share/licenses/github-cli/LICENSE; \
    rm -rf /tmp/gh*; \
    \
    # Verify installation
    gh --version

# Pre-install ha-mcp (Home Assistant MCP Server) from locked dependencies
# Uses uv.lock for deterministic builds with pinned transitive dependencies
# The index-strategy in pyproject.toml allows uv to find packages across both
# the HA musllinux wheel index (UV_EXTRA_INDEX_URL) and PyPI
COPY ha-mcp/pyproject.toml ha-mcp/uv.lock /opt/ha-mcp/
# ha-mcp >= 7.6.0 bundles the HA agent skills in the PyPI package at
# ha_mcp/resources/skills-vendor/skills/, so no separate vendoring step is needed.
RUN cd /opt/ha-mcp \
    && UV_PYTHON_DOWNLOADS=never UV_PYTHON_PREFERENCE=only-system \
       uv sync --locked --no-dev --no-editable \
    && echo "ha-mcp installed at /opt/ha-mcp/.venv/bin/ha-mcp"

# /config is Home Assistant's config share, mounted over this at runtime
WORKDIR /config

# Copy and install wrapper service (UI, terminal proxy, image uploads, clipboard delivery)
# Images built in GitHub Actions with controlled environment
COPY wrapper/package*.json /opt/wrapper/
RUN cd /opt/wrapper \
    && npm ci --omit=dev --ignore-scripts \
    && npm cache clean --force

COPY wrapper/ /opt/wrapper/
RUN chmod +x /opt/wrapper/server.js

# Copy startup script and modular scripts
COPY run.sh /run.sh
COPY scripts/ /opt/scripts/
COPY .claude/ /opt/.claude/
# This app's license and the notices for everything else in the image. LICENSE
# is a copy of the repository's: the build context cannot reach the root one.
COPY LICENSE THIRD_PARTY_NOTICES.md /usr/share/licenses/claude-terminal-prowine/
# The skill links to this guide as a file beside its SKILL.md
COPY PERSISTENT_PACKAGES.md /opt/.claude/skills/persistent-package-manager/
RUN chmod +x /run.sh \
    && chmod +x /opt/scripts/*.sh

# The app version, shown in the panel header and in /health. The HA builder
# passes it as BUILD_VERSION; local and CI test builds leave it empty and the
# header shows nothing. Baked in rather than asked of the Supervisor at boot
# (bashio::addon.version): bashio aborts run.sh on a failed Supervisor call,
# and a version label is no reason to risk startup. Declared last so it
# invalidates no earlier layer.
ARG BUILD_VERSION=""
ENV ADDON_VERSION="${BUILD_VERSION}"

# Use exec form for better signal handling
CMD ["/run.sh"]