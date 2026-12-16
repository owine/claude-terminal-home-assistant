# Shell test suite

Unit tests for the app's startup scripts — `claude-terminal/run.sh` and
`claude-terminal/scripts/health-check.sh`.

```bash
tests/run-tests.sh            # every suite
tests/run-tests.sh health     # only suites whose filename matches "health"
```

No dependencies beyond bash and the usual POSIX tools. Runs in CI as the
**Unit tests** job in `test.yml`, alongside the wrapper's JavaScript tests,
and again in each **Test build** job inside the image it just built.

## How it works

The scripts under test are container startup code: they run under
`#!/command/with-contenv bashio`, read app options from the Supervisor API,
and write to `/data`. None of that exists on a developer laptop or a CI runner.

So each suite sources the script under test with `bashio` stubbed, and points
it at a temporary fixture tree:

- **`main` is not executed.** `run.sh`, `health-check.sh`, `setup-ha-mcp.sh`,
  `setup-ha-core-mcp.sh`, `claude-session-picker.sh` and `persist-install` all guard their entrypoint with
  `[ "${BASH_SOURCE[0]}" = "${0}" ]`, so sourcing them defines functions
  without starting the app.
- **Absolute paths reach fixtures through a prefix seam.** `CLAUDE_BIN_PREFIX`
  (health-check.sh) and `LEGACY_AUTH_PREFIX` (run.sh) are empty in production
  and set by a test to a temporary directory standing in for `/`. Paths like
  `/root/.config/anthropic` cannot be relocated any other way.
- **`bashio::config`** reads from values recorded by `set_config`, so a test
  can simulate any app option without a Supervisor.
- **`bashio::log.*` writes to stderr**, because that is what the real bashio
  does (it writes to `$LOG_FD`, never stdout). This is load-bearing, not
  cosmetic: helpers like `get_working_directory` return their result on stdout
  via command substitution, so a log line leaking onto stdout would be spliced
  into the returned path. Stubbing the log functions to stdout would hide that
  class of bug.

## Adding a suite

Create `tests/test-<thing>.sh`; the runner picks it up automatically.

```bash
. "$(dirname -- "${BASH_SOURCE[0]}")/lib.sh"
CURRENT_SUITE="my thing"
. "$REPO_ROOT/claude-terminal/run.sh"
set +e   # run.sh sets errexit at the top level; the driver does not want it

reset_config
set_config some_option "value"
assert_eq "description" "expected" "$(some_function)"

finish_suite
```

Available assertions: `assert_eq`, `assert_contains`, `assert_not_contains`,
`assert_status`. Fixtures: `new_tmpdir` (auto-removed on exit) and `make_stub`
(writes an executable stub with a chosen exit status, stdout and stderr).

## Writing tests that are worth having

Each case here corresponds to a bug that actually shipped or was caught in
review — a broken binary reported as healthy, a credential written into
backups, a token logged in plaintext, a fallback path corrupted by its own
warning. When adding a test, prefer reproducing a concrete failure over
covering a line.

Verify a new test can fail. Reintroduce the bug, watch the suite go red, then
revert. A test that has never failed has not been tested.

## Portability

Suites must run on **bash 3.2** as well as bash 5: macOS still ships 3.2 as
`/bin/bash`, and the container has 5.3. In particular, `declare -A` is
unavailable on 3.2 — and fails quietly in a way that corrupts lookups rather
than erroring, so `lib.sh` stores config values in individual variables
instead.

They must also run on a **stock macOS** with no Homebrew on `PATH`. The one
tool that is genuinely missing there is `timeout`, which `check_claude_cli`
uses to guard its runnability probe; Alpine has it via busybox, macOS has none.
`lib.sh` defines a shim only when no real `timeout` is found, so the suite is
runnable either way and the container still uses the real thing. (`readlink -f`
needs no shim — current macOS supports it, despite the BSD `readlink` of
folklore.)

Worth re-checking with:

```bash
env PATH="/usr/bin:/bin:/usr/sbin:/sbin" tests/run-tests.sh
```

### Production shell semantics — and why a green Mac run is not enough

bashio runs every script with **errexit, errtrace, nounset and pipefail**. The
suites run with them off, so an assertion failure reports instead of aborting.
A case that asserts a helper *survives* production semantics must therefore
opt back in, with `run_under_bashio` from `lib.sh` — not a hand-written
`set -e`, which covers one option of the four.

Portability cuts the other way here. **bash 3.2's errexit is laxer than bash
5's**: `false || ((n++))` aborts a bash 5 script and does not abort 3.2. That
exact line stopped `claude-doctor` at its first failing check in production,
and a test for it passes on a stock Mac against the broken code. CI runs bash 5
and will catch it; to see it locally, run the suite in the app image:

```bash
docker run --rm -v "$PWD:/repo:ro" -w /repo --entrypoint bash \
  local/claude-terminal-prowine tests/run-tests.sh
```

**The image's tools are BusyBox's.** `grep`, `find`, `sed`, `stat` and the rest
in the app are BusyBox 1.37, not GNU, and a GNU-only flag fails there however
it fares on a runner or a Mac: 3.8.1 shipped `grep -r --include`, which
BusyBox rejects with exit 2, behind a `2>/dev/null` that hid it, and its
old-name warning found nothing on any install. That is why the Test build jobs
rerun every suite in the image. Locally, the base image is enough for
everything but `test-tmux-conf.sh` (no tmux there), and needs no build:

```bash
docker run --rm -v "$PWD:/repo:ro" -w /repo --entrypoint bash \
  ghcr.io/home-assistant/base:3.24 tests/run-tests.sh
```

## Test seams in production code

`check_claude_cli` probes absolute install paths that cannot be relocated, so
it honours `CLAUDE_BIN_PREFIX` — empty in production, set by tests to point at
a fixture tree. `migrate_legacy_auth_files` has the same kind of seam,
`LEGACY_AUTH_PREFIX`. Keep them rare: prefer designing functions to take their
inputs as arguments or environment over adding more.
