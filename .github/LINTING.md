# Linting Guide

This repository uses comprehensive linting to maintain code quality and consistency.

## Automated CI Linting

All linting runs automatically on every pull request, and on pushes to `main` that touch linted paths, via `.github/workflows/lint.yml`:

- **hadolint** - Dockerfile best practices (via action)
- **shellcheck** - Shell script analysis (pre-installed on runners)
- **yamllint** - YAML file validation (pre-installed on runners)
- **arbitre** - GitHub Actions workflow validation (via the `jdx/arbitre` action), with the `correctness` profile: the stricter default profile fails this repo. It runs shellcheck on `run:` scripts, and the CI step fails if shellcheck is missing; a local run without it on `PATH` skips those checks
- **ESLint** - Wrapper JS (`server.js`, `public/sw.js`) via `setup-node` + `npm run lint`
- **Ruff** - Python (`tools/`) via the `astral-sh/ruff-action` (version pinned, Renovate-managed)

`.github/workflows/zizmor.yml` runs **zizmor** (GitHub Actions security lint) on every pull request and push to `main`, and fails on any finding at medium severity or above. It is a copy of the fleet's canonical workflow; see owine/renovate-config's README (zizmor) for how to ignore a finding.

**Note:** shellcheck and yamllint use the pre-installed versions on GitHub Actions runners, reducing external dependencies and improving CI speed.

## Local Development

### Prerequisites

Install the linters via Homebrew:
```bash
brew install hadolint shellcheck yamllint ruff node
```

### Running Linters

Run each from the repo root:
```bash
# Dockerfile
hadolint -c .hadolint.yaml claude-terminal/Dockerfile

# Shell scripts
# Note: CI runs this with `--severity=error` (see .github/workflows/lint.yml),
# so CI only fails on errors while a bare local run also surfaces warnings.
shellcheck --external-sources claude-terminal/run.sh claude-terminal/scripts/*.sh \
  claude-terminal/scripts/persist-install tests/*.sh test-wrapper-integration.sh

# YAML files
yamllint -c .yamllint.yml claude-terminal/config.yaml \
  .trivy.yaml .trivyignore.yaml .github/workflows/

# GitHub Actions
uvx arbitre@3.2.0 --profile correctness   # same version and profile as lint.yml; needs shellcheck on PATH to check run: scripts

# GitHub Actions security (zizmor). <version> is the CLI the pinned zizmor-action
# runs: the first line of the zizmor step's CI log names it
GH_TOKEN=$(gh auth token) uvx zizmor@<version> --min-severity medium .

# Wrapper JS (ESLint)
(cd claude-terminal/wrapper && npm ci && npm run lint)

# Python (Ruff)
ruff check
```

## Configuration Files

- `.hadolint.yaml` - Dockerfile linting rules
- `.shellcheckrc` - Shell script linting rules (handles bashio shebang)
- `.yamllint.yml` - YAML formatting rules (120 char lines, 2-space indent)
- `claude-terminal/wrapper/eslint.config.js` - ESLint flat config (Node + browser/service-worker)
- `ruff.toml` - Ruff config for repo Python (`tools/`)
- `.github/zizmor.yml` - zizmor file-level ignores (only where an inline `# zizmor: ignore[...]` can't go)

## Severity Levels

**CI will fail on:**
- Dockerfile warnings and errors (hadolint `failure-threshold: warning`, so
  DL3018 and the other warning-level rules are enforced; info is reported only)
- Shell script errors (not warnings)
- YAML errors (not warnings)
- GitHub Actions errors

**For the other linters, warnings are reported but don't fail CI** to balance
code quality with pragmatic development.

## Common Issues

### hadolint DL3018 (enforced)

```dockerfile
RUN apk add --no-cache nodejs=24.18.1-r0
```

Every `apk add` in the Dockerfile pins an exact version, and Renovate's
dockerfile manager keeps those pins current (datasource `apk`). An unpinned
package is reported by hadolint as DL3018.

### shellcheck SC1008 (Ignored)

```bash
#!/command/with-contenv bashio
```

This shebang is specific to Home Assistant apps and is treated as bash by our configuration.

### yamllint line-length

Keep lines under 120 characters where practical. Long URLs and specific configuration values are acceptable.

## Best Practices

1. **Run linters locally** before committing
2. **Fix errors** immediately (CI will fail)
3. **Consider warnings** but don't obsess over them
4. **Update configs** if linter rules conflict with project needs

## Integration with Development Workflow

The linting workflow is designed to:
- Catch common mistakes early
- Enforce consistent code style
- Validate configuration files
- Prevent deployment of broken code

Linters are **advisory tools**, not strict gatekeepers. The goal is maintainable, high-quality code—not perfect linter scores.
