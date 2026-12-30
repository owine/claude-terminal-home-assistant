# Claude Terminal Prowine

An enhanced terminal interface for Anthropic's Claude Code CLI in Home Assistant.

> **Unofficial project.** Not made, endorsed or supported by Anthropic, Home Assistant or the Open Home Foundation. Claude and Claude Code are trademarks of Anthropic PBC; Home Assistant is a trademark of the Open Home Foundation. Claude Code is proprietary software under Anthropic's own terms, not this project's MIT License. See [Third-Party Notices](https://github.com/owine/claude-terminal-home-assistant/blob/main/claude-terminal/THIRD_PARTY_NOTICES.md).

## About

Claude Terminal Prowine is a personal fork by [@owine](https://github.com/owine), built on the original **Claude Terminal** by Tom Cassady ([@heytcass](https://github.com/heytcass)) and the enhanced **claude-code-ha** fork by Javier Santos ([@esjavadex](https://github.com/esjavadex)). It provides a web-based terminal with Claude Code CLI pre-installed plus persistent package management capabilities. Access Claude's powerful AI capabilities directly from your Home Assistant dashboard with the added benefit of installing and persisting custom packages across restarts. For full credits, see the [repository README](https://github.com/owine/claude-terminal-home-assistant#credits).

## Installation

You need a paid Claude plan that includes Claude Code (Pro, Max, Ultra, Team or
Enterprise) or a Claude Console account with API credits; the free Claude plan
doesn't include Claude Code. See [Claude Code's quickstart](https://code.claude.com/docs/en/quickstart#before-you-begin).

1. Add this repository to your Home Assistant app store:
   - Go to Settings → Apps → App Store
   - Click the menu (⋮) and select Repositories
   - Add: `https://github.com/owine/claude-terminal-home-assistant`
2. Install the Claude Terminal Prowine app
3. Start the app
4. Click "OPEN WEB UI" to access the terminal
5. On first use, follow the login prompts and sign in with your Claude plan or Claude Console account

## Configuration

The app offers several configuration options:

### Auto Launch Claude
- **Default**: `true`
- When enabled, Claude starts automatically when you open the terminal
- When disabled, shows an interactive session picker menu with options for:
  - New interactive session
  - Continue most recent conversation
  - Resume from conversation list
  - Custom Claude commands
  - Authentication helper
  - GitHub CLI login
  - Drop to bash shell (with `menu` alias to return)

### Dangerously Skip Permissions
- **Default**: `false`
- When enabled, Claude runs with `--dangerously-skip-permissions` flag
- **⚠️ WARNING**: This gives Claude unrestricted file system access
- Use only if you understand the security implications
- Useful for advanced users who need full file access

### YOLO Mode (Session Picker Option 9)

YOLO Mode is a **per-session confirmation gate** for `--dangerously-skip-permissions`. It only appears when you have already enabled `dangerously_skip_permissions: true` in the app configuration (that setting is what exports `ALLOW_YOLO_MODE=1`, which makes option 9 visible in the session picker). It is **not** a way to get unrestricted access while keeping the global setting off.

Its purpose is to let you decide **per session** when the dangerous flag is applied, rather than having every session launch with it automatically. With the global setting enabled, you launch individual sessions with `--dangerously-skip-permissions` on demand after a typed confirmation.

**Requirements:**
- `dangerously_skip_permissions: true` must be set in the app configuration
- Without it, option 9 does not appear and YOLO Mode is unavailable

**When to Use:**
- You have enabled the global dangerous-permissions setting but want each unrestricted session to be an explicit, confirmed choice
- You want to test automation scripts without permission prompts for a single session
- You understand the security implications and accept the risks

**How It Works:**
1. Select option 9 from the session picker menu (only shown when `dangerously_skip_permissions: true`)
2. Read the warning screen explaining the risks
3. Type "YOLO" (case-sensitive) to confirm
4. Choose your session type (New/Continue/Resume)
5. Claude launches with `--dangerously-skip-permissions`
6. Returns to menu when Claude session ends

**Security Notes:**
- `IS_SANDBOX=1` is set automatically during YOLO sessions
- Must type "YOLO" exactly - any other input cancels
- Invalid sub-menu choices safely return to menu

**YOLO Mode (Option 9) vs. Auto-Launch with the Global Flag:**

Both require `dangerously_skip_permissions: true`. The difference is how the flag is applied:

| Aspect | YOLO Mode (Option 9) | Auto-applied to every session |
|--------|---------------------|---------------------|
| Availability | Requires `dangerously_skip_permissions: true` | Requires `dangerously_skip_permissions: true` |
| Applied per session | Only after a typed "YOLO" confirmation | Automatically to every session |
| Requires confirmation | Yes ("YOLO" typing) | No |
| Use case | Explicit, confirmed unrestricted sessions | Always unrestricted |

### Persistent Packages
- Configure APK and pip packages to auto-install on startup
- Packages are stored in `/data/packages` and survive restarts

### Init Commands

`init_commands` is a list of shell commands run on every start of the app,
after persistent packages and the Docker CLI are installed and before the
terminal opens. Use it to start something that should be running whether or
not anyone has the terminal open.

```yaml
init_commands:
  - nohup /config/my-bridge/start.sh > /config/my-bridge/bridge.log 2>&1 &
  - git -C /share/projects/notes pull --ff-only
```

- Commands run as **root**, one at a time, in `bash`, from `/config`.
- Each command gets **120 seconds**. After that its shell is stopped and a
  warning is logged, so a mistake can't hold the terminal back. Programs the
  shell started may keep running: in `npm ci && npm run build`, a stuck build
  outlives the timeout.
- A service must put itself in the background with `nohup ... &` **and**
  redirect its own output, as above (`> file.log 2>&1`). Without the redirect
  its output is lost: it goes to a temporary file that is deleted once the
  command returns, while the service keeps writing to it.
- Output goes to the app log (the last 200 lines per command). A command that
  fails logs a warning, and startup carries on.
- The command text and its output are logged, so keep secrets out of both:
  put them in a file under `/config` and have the command source it.
- Only the app configuration is used. Nothing under `/config` is run
  automatically, because other apps can write there.

### Docker Access

The app can optionally provide access to the host Docker socket, letting you manage containers directly from the terminal — including the Home Assistant core container, other app containers, and any Docker workloads running on the host.

**What you can do with Docker access:**
- Run `docker ps`, `docker logs`, `docker exec` against any container on the host
- Start, stop, and restart containers
- Pull images and run new containers
- Use `docker compose` for multi-container workflows
- Build images (requires `enable_docker_buildx: true`)

**⚠️ Security Warning:** Docker socket access grants effectively **root-level access to the host machine**. Anyone with terminal access can escape any container boundary, read any file, or run arbitrary code as root. Only enable this if you fully understand and accept the implications. This risk compounds further if `dangerously_skip_permissions` is also enabled — together they give Claude unrestricted access to the host.

#### Two required steps

Enabling Docker access requires **both** of the following — either alone is not enough:

1. **Set `enable_docker: true`** in the app configuration
2. **Disable Protection Mode** in the app's **Info** tab in the Home Assistant UI

Protection Mode is a per-app HA Supervisor toggle (on by default). While it is on, the host Docker socket is never mounted into the container, regardless of the `enable_docker` setting. You must turn it off explicitly.

#### Optional: Buildx support

Set `enable_docker_buildx: true` to also install `docker buildx`, enabling multi-platform image builds. This has no effect unless `enable_docker: true` is also set.

#### Package installation note

When `enable_docker: true`, the app installs `docker-cli` and `docker-cli-compose` (and `docker-cli-buildx` if enabled) at every start, through `persist-install`'s apk cache, so they survive restarts — `docker compose` and `docker buildx` included. They are not added to your recorded package list, so turning the option off stops installing them. The version installed floats to whatever Alpine's package repos currently provide — consistent with how all `persist-install` packages behave (not version-pinned, not Renovate-tracked).

#### Troubleshooting Docker access

- **`docker: command not found`** — `enable_docker` is off, or package installation failed on the last startup. Check the app log for `persist-install` errors and restart the app.
- **`Cannot connect to the Docker daemon` / socket not found** — Protection Mode is still ON. The Docker socket is not mounted into the container until you disable Protection Mode in the app's **Info** tab.

**Example Configuration**:
```yaml
auto_launch_claude: false
dangerously_skip_permissions: true
persistent_apk_packages:
  - python3
  - git
persistent_pip_packages:
  - requests
```

Your OAuth credentials are stored in the app's private `/data` volume (Claude Code's own config directory, `/data/home/.claude/`) and persist across app updates and restarts, so you won't need to log in again. `/data` is not visible from your Home Assistant `/config` share. Very old versions kept credentials in `/config/claude-config`. They are carried over once, on the first start after upgrading, and never over a login you already have; after that the directory can be deleted.

### Shared Folder Access

The terminal mounts `/share`, the folder Home Assistant and other apps use to
exchange files, read-write. It is a natural place to keep projects that are not
Home Assistant configuration, and a convenient handoff point for files produced
by other apps. Point `working_directory` at a path under `/share` if that is
where you usually work.

### App Config Access

In addition to your Home Assistant config at `/config`, the terminal mounts every
installed app's configuration directory under `/addon_configs/<repo>_<slug>/`
(the `all_app_configs` mapping, kept at the path it has always had). This lets Claude read
and edit other apps' configs from one place — for example inspecting another
app's YAML while wiring up an integration.

⚠️ **Security note:** This mapping is **always on** and **read-write** to *all*
app configs — it cannot be toggled off via an option, because Home Assistant
applies volume mounts statically at container creation. It widens the terminal's
reach and compounds with `dangerously_skip_permissions` (YOLO mode) and Docker
socket access.

**Why read-write?** The mount is read-write so Claude can actually *edit* other
apps' configs — the primary use case for this feature (fixing YAML, wiring up
integrations). A read-only mount would only allow inspection, which the Home
Assistant config UI already provides, so it would add reach without adding
capability. If you only need to read other configs, treat the mount as read-only
by convention and avoid asking Claude to modify those paths.

**Residual risk even with YOLO disabled:** Outside YOLO mode, Claude Code prompts
for permission before reading or writing paths outside its working directory, so
*interactive* access to `/addon_configs` stays gated by those prompts. But the
mount itself is always present and writable at the filesystem level — so anything
running in the container (or any compromise of the terminal app) can read and
modify every app's configuration regardless of those prompts. If that blast
radius is not acceptable for your setup, this app is not a good fit; the
mapping cannot be disabled without forking the app.

### Options

| Option | Default | Description |
|--------|---------|-------------|
| `auto_launch_claude` | `true` | Automatically start Claude when opening the terminal |
| `dangerously_skip_permissions` | `false` | Run Claude with unrestricted file access ⚠️ |
| `secrets_yaml_access` | `none` | What Claude may do with `/config/secrets.yaml`: `none` (neither read nor edit), `read_only`, or `full`. See Protected Files below |
| `storage_access` | `none` | The same for `/config/.storage` (login tokens, integration credentials, state Home Assistant rewrites while running) |
| `database_access` | `none` | The same for the SQLite databases at the top of `/config`: `*.db` and their `-wal`/`-shm` files, such as the recorder's `home-assistant_v2.db` and ZHA's `zigbee.db` |
| `enable_ha_mcp` | `true` | Run the bundled ha-mcp server and connect Claude to it as `ha-mcp` (shown as "Bundled ha-mcp server") |
| `enable_ha_core_mcp` | `false` | Connect Claude to Home Assistant's own MCP server as `ha-core`, and through it to MCP servers other apps announced (shown as "Home Assistant Core's MCP server"). See Home Assistant's Own MCP Server below |
| `working_directory` | `""` | Directory the terminal session starts in. Empty means `/config`, which is where it already started. A path that does not exist logs a warning and falls back to `/config` |
| `claude_code_oauth_token` | `""` | Token from `claude setup-token`, for logging in without the browser OAuth flow. Masked in the UI and never logged. See Authentication below |
| `proxy_token` | `""` | A secret your reverse proxy sends in the `X-Claude-Terminal-Token` header. With it set, every connection but Home Assistant ingress must carry it, whether port 7680 is published or not. Masked in the UI and never logged. See Locking the Port to Your Reverse Proxy below |
| `login_notification` | `true` | Post Claude's login link as a Home Assistant notification while a browser login is waiting, and dismiss it once the login succeeds. See Authentication below |
| `tmux_mouse_mode` | `true` | Mouse reporting: the wheel scrolls and a drag selects. Set `false` to disable it entirely (the wheel then sends arrow keys to full-screen apps). Flip it live with **Prefix + m**. **Changed in 2.7.3** — this defaulted to `false` before, so if you never set it, the mouse became active on upgrade |
| `persist_npm_cache` | `false` | Keep the npm cache in persistent `/data` storage. Default (`false`) puts it in ephemeral `/tmp` so it stays out of HA backups; set `true` only if you want the cache to survive restarts |
| `image_retention_days` | `30` | Pasted and dropped images older than this many days are deleted at startup. Only the app's own uploads (`pasted-*` in `/data/images`) are touched. `0` keeps them forever, and so does a value over 36500 (100 years), with a warning in the log. `/data` is included in every Home Assistant backup, so this also bounds backup growth. Caches and the Claude binary are always left out of backups; after a restore the app reinstalls the Claude version bundled with the image, and Claude updates itself again from there |
| `upload_max_mb` | `25` | Largest file, in megabytes, uploaded into `/config`, from 1 to at most 1024: from the Files sidebar, and from the terminal (📎, paste, drop) for everything but small images, which go to `/data/images` with their own 10 MB limit. See Uploads under Files Sidebar, and Uploading Files from the Terminal |
| `upload_retention_days` | `30` | Files in the sidebar's upload inbox, `/config/uploads`, last modified more than this many days ago are deleted at startup: every file at the inbox's top level, whatever its name and whoever put it there. Folders and symlinks in it are never removed. Only an inbox the app made is swept: it marks one with a hidden file, `.ctp-inbox`, and a `/config/uploads` without that marker (a folder of yours that was there first) is left alone, with a line in the log. From 0 to at most 36500 (100 years); `0` keeps them forever. A folder you chose with **Upload here** is never swept. See Uploads under Files Sidebar |
| `persistent_apk_packages` | `[]` | APK packages to install on every startup |
| `persistent_pip_packages` | `[]` | Python packages to install on every startup |
| `init_commands` | `[]` | Shell commands run as root on every start, 120 seconds each. See Init Commands above |
| `enable_docker` | `false` | Install the Docker CLI and enable host Docker socket access (requires Protection Mode disabled) ⚠️ |
| `enable_docker_buildx` | `false` | Also install `docker buildx` for image builds (only meaningful with `enable_docker`) |

### Protected Files

Three options limit what Claude can do with Home Assistant's most sensitive
files, each on its own: `secrets_yaml_access`, `storage_access` and
`database_access`. Each takes `none` (the default: Claude can neither read nor
edit), `read_only` (it can read, but not change), or `full` (no limit).

They are written at every start as Claude Code *managed settings*
(`/etc/claude-code/managed-settings.json`), the one place no other settings
file can override:

- They hold in every permission mode, including with
  `dangerously_skip_permissions` on
- A blocked read stops `cat` of the file in a shell command too. A script that
  opens the file itself is not caught, so treat this as a guard against
  accidents, not a sandbox
- Only commands that name a protected path are checked: a search over all of
  `/config` (for instance `rg -uu token /config`) still reads into `.storage`
- Set an option to `full` to give Claude that access, for instance to have it
  add an entry to `secrets.yaml`. With all three at `full` the managed
  settings file is removed


By default Claude prompts you to log in through your browser the first time you
use it. That flow requires copying a long URL out of the terminal, which the
browser clipboard does not always carry intact.

Two things help with that:

- **Home Assistant notification**: while Claude is waiting for a login, the
  app posts the link as a "Claude Code login" notification, which also
  reaches the Companion app. Open it, sign in, then paste the code the browser
  shows into the terminal. That includes running `/login` to renew a login
  or switch account while you are still logged in. While nothing needs it,
  the app checks for a login screen less often, so the first notification
  can take up to 30 seconds to arrive. The notification goes away by itself
  once the new login is saved, or once the login screen is gone (a cancelled login, or a Console
  login, which does not leave the credentials it watches for). It watches the
  saved credentials for any change, so a routine token refresh during a
  `/login` can also take it away early; the link is still in the banner
  below and in the terminal. Notifications
  live in Home Assistant's memory, so if HA restarts mid-login the same link
  is not posted again; use the banner below instead. Turn it off with
  `login_notification: false`.
- **The "Login link ready" banner** in the app's web UI, with Open and Copy
  buttons for the same link, whenever the terminal is open in a browser.

The code still has to be pasted into the terminal either way: Claude receives
it through a callback inside the container, which your browser cannot reach.
Notifications are visible to every Home Assistant user, not only admins, but
the link alone cannot log anyone in without that terminal.

To skip the browser login entirely, set `claude_code_oauth_token` (no
notification is posted then):

1. On a machine where you are already logged in to Claude Code, run
   `claude setup-token`
2. Paste the resulting token into the `claude_code_oauth_token` app option
3. Restart the app

The token is passed to Claude through the environment only — it is never
written into the container's profile scripts or into `/data`, and it is masked
in the Home Assistant UI and absent from the app log.

Note: token authentication cannot establish Remote Control sessions. If you
need those, use the interactive browser login instead.

## Usage

Claude launches automatically when you open the terminal (if `auto_launch_claude: true`). When set to `false`, you'll see an interactive session picker menu.

### Session Picker Menu

When the menu is enabled (`auto_launch_claude: false`), you'll see a numbered menu. Options 1-8 are always shown; option 9 appears **only** when `dangerously_skip_permissions: true` is set in the app configuration:

1. **New interactive session** - Start a fresh Claude conversation
2. **Continue most recent** - Resume your last conversation (`-c` flag)
3. **Resume from list** - Choose from past conversations (`-r` flag)
4. **Custom command** - Enter manual Claude flags and arguments
5. **Authentication helper** - Debug and fix credential issues
6. **GitHub CLI login** - Authenticate `gh` for repository access
7. **Drop to bash** - Exit to shell (type `menu` to return)
8. **Clear & restart** - Reset tmux scrollback and restart menu
9. **YOLO Mode** - Launch with `--dangerously-skip-permissions` (requires "YOLO" confirmation; shown only when `dangerously_skip_permissions: true`)

**Tips:**
- If you drop to bash shell, type `menu` to return to the session picker
- Pressing Ctrl+C in the menu shows a reminder to use option 7 to exit
- When Claude exits, you automatically return to the menu

### Manual Claude Commands

```bash
# Start Claude (running claude with no arguments starts an interactive session)
claude

# Continue most recent conversation
claude -c

# Resume from conversation list
claude -r

# Ask a single question
claude "your prompt"

# Analyze a file
claude process myfile.py

# Get help
claude --help
```

### Common Commands

- `menu` - Return to session picker from bash shell
- `persist-install` - Install packages that survive reboots (see Persistent Packages section)
- `claude-doctor` - Diagnose environment problems: memory and disk in `/data`, CPU
  AVX support, directory permissions, Node.js, and whether the Claude binary is
  both present and actually runnable

The terminal starts directly in your `/config` directory, giving you immediate access to all your Home Assistant configuration files. This makes it easy to get help with your configuration, create automations, and troubleshoot issues. Set `working_directory` if you would rather start somewhere else — for example `/addon_configs/<repo>_<slug>` or a project directory under `/share`. Claude Code asks once to trust a directory the first time you use it, then remembers.

### Running More Than One Claude

The terminal is one tmux session, and it can hold several windows, each with its own Claude or shell: a second Claude while the first works through a long task, or a shell beside a Claude you don't want to interrupt. Every window keeps running when you switch away or close the panel.

**The window bar.** The header shows a tab for each window, with its number and what it runs: a Claude by its conversation's name once Claude has given it one (the topic it shows as the terminal title, usually the name `/resume` lists), otherwise `claude`, `picker` or the running command, or the name you gave the window with `Ctrl+B ,`. The tooltip adds its memory use. A green dot marks a busy window you aren't looking at: a Claude that is working, or still running a command in the background, or a shell running a command. When the tabs don't fit (on a phone), one button, `🪟 2/3`, opens the same list.
- **+** (**New window** in the list) opens a window that starts like the first one: Claude, or the session picker with `auto_launch_claude` off. With less than about 1 GB of memory free, it asks first
- **✕** closes a window after asking. It shows on the current tab, on the others with a mouse on hover, and on each row of the list. A busy window gets a warning, with **Cancel** selected so Enter doesn't close it by habit. A Claude's conversation is saved, and `claude -r` resumes it. The last window can't be closed this way
- Windows opened or switched with the tmux keys show up in the bar within a few seconds

**Every browser shows the same windows.** Each phone, tablet, computer and tab attaches to that one session, through Home Assistant or the direct port alike. A window opened on one appears on all of them, and switching windows on one switches them all. That is what lets you start something on one device and carry on from another, but it also means two devices can't show different windows at the same time.

**The session picker** lists the other windows under its menu, a Claude by its conversation's name once it has one, and `w) Switch to another window` goes to one by its number. That needs no Ctrl+B, so it works from a phone. Before starting Claude, the picker checks free memory: below about 1 GB, it asks first.

**tmux keys.** tmux's prefix is **Ctrl+B**: press it, let go, then press the key. The header's key buttons have no Ctrl+B, so this needs a keyboard.

| Keys | What it does |
| --- | --- |
| `Ctrl+B c` | New window: a bash shell in your working directory (`/config` unless you set `working_directory`). Type `menu` in it for the session picker, or `claude` to start Claude |
| `Ctrl+B 1` … `9` | Go to that window (they are numbered from 1) |
| `Ctrl+B n` / `Ctrl+B p` | Next / previous window |
| `Ctrl+B w` | List all windows with what each is running; pick one with the arrows and Enter |
| `Ctrl+B ,` | Rename the window (shown in the status bar and the session picker) |
| `Ctrl+B &` | Close the window, after asking |
| `Ctrl+B R` | Restart what runs in the current pane, stopping it first: a stuck Claude or session picker, say |

- The status bar at the bottom lists the windows; `*` marks the current one and `-` the one before
- Typing `exit` at a window's shell closes that window (in a split window, that pane). Leaving the session picker for a shell (its option 7) is not an exit: that shell is the window's command now
- Closing the last window ends the tmux session, and with it whatever ran there. The terminal reconnects to a fresh session within seconds, started as at app start (Claude, or the session picker)
- Use lower case: `Ctrl+B C` (capital, for example with Caps Lock on) opens tmux's customize screen instead. Press `q` to leave it
- `Ctrl+B d` detaches only the browser you pressed it in, which then reconnects to the same session by itself
- With mouse mode on (`tmux_mouse_mode`, the default), clicking a window's name in the status bar switches to it

**What two Claudes cost.** Each Claude takes several hundred MB of memory, which matters on a 2–4 GB Raspberry Pi or Home Assistant Green; `claude-doctor` shows what is free. Two Claudes share `/config`, so they can overwrite each other's changes, and one can restart Home Assistant under the other. They also share your plan's usage limits. The bundled ha-mcp server is one shared process, so a second Claude adds nothing there.

## Features

### Core Features
- **Web Terminal**: Access a full terminal environment via your browser
- **Install as App (PWA)**: Add to your phone's home screen for instant access without browser chrome
- **Session Picker**: Interactive menu for starting, continuing, or resuming Claude sessions
- **Menu Alias**: Type `menu` from bash to return to session picker
- **Auto-Launching**: Claude starts automatically when you open the terminal (configurable)
- **Claude AI**: Access Claude's AI capabilities for programming, troubleshooting and more
- **File Uploads from the Terminal**: Paste (Ctrl+V), drop or pick (📎) any file, and its path is typed at the prompt for Claude
- **Files Sidebar**: Browse, preview and download files in `/config` (folders as a zip), see recently changed files, browse Claude Code's scratchpad, and run Home Assistant's configuration check
- **Terminal Text Size**: **Aa** in the header sets the terminal's text size, kept per browser, without zooming the rest of Home Assistant
- **Window Bar**: tabs in the header for the terminal's windows, to switch, open and close them without tmux keys (see [Running More Than One Claude](#running-more-than-one-claude))
- **Direct Config Access**: Terminal starts in `/config` for immediate access to all Home Assistant files
- **Simple Setup**: Uses OAuth for easy authentication
- **Home Assistant Integration**: Access directly from your dashboard
- **Home Assistant MCP Server**: Built-in integration with [ha-mcp](https://github.com/homeassistant-ai/ha-mcp) for natural language control
- **tmux Session Persistence**: Terminal sessions persist across browser refreshes
- **Persistent Package Management**: Install packages that survive reboots with `persist-install`

## Home Assistant MCP Integration

This app includes the [homeassistant-ai/ha-mcp](https://github.com/homeassistant-ai/ha-mcp) MCP server, enabling Claude to directly interact with your Home Assistant instance using natural language. Home Assistant's own MCP server is a second, opt-in route, described under Home Assistant's Own MCP Server below.

### What You Can Do

- **Control Devices**: "Turn off the living room lights", "Set the thermostat to 72°F"
- **Query States**: "What's the temperature in the bedroom?", "Is the front door locked?"
- **Manage Automations**: "Create an automation that turns on the porch light at sunset"
- **Work with Scripts**: "Run my movie mode script", "Create a script for my morning routine"
- **View History**: "Show me the energy usage for the last week"
- **Debug Issues**: "Why isn't my motion sensor automation triggering?"
- **Manage Dashboards**: "Add a weather card to my dashboard"

### How It Works

The MCP (Model Context Protocol) server automatically connects to your Home Assistant using the Supervisor API. No manual configuration or token setup is required - it just works!

ha-mcp needs Home Assistant 2026.12.1 or newer, and the app asks for 2026.12.2, which fixes a security issue in 2026.12.1. The app declares that minimum, so Home Assistant holds back an update of this app until Core is new enough.

The app runs ha-mcp as one background server, shared by every Claude session, listening only inside the app (`127.0.0.1:7682`). Its output appears in the app log with an `[ha-mcp]` prefix, and the app restarts it if it stops. Two of its lines at every start are expected here: `Disabled tools: ha_config_set_yaml` (ha-mcp leaves YAML editing off by default) and a warning that it `Could not announce this server to Home Assistant` (ha-mcp offers itself to Home Assistant's MCP integration only when it runs as its own app). Claude knows it as `ha-mcp`, so its tools are named `mcp__ha-mcp__<tool>`. Up to version 3.7 the name was `home-assistant`: the app moves that registration to the new name by itself, and warns at start about any Claude file that still names `mcp__home-assistant`: settings, `CLAUDE.md`, skills, agents, commands and rules, in `/data/home/.claude` and in `/config` (with its `.claude` folder), and Claude's auto-memory. Rules, hooks and the tool lists of agents and skills no longer match the old names, and instructions point Claude at tools that are gone, until you rename them. If Claude shows the `ha-mcp` server as failed (for example, a session started while the app was still booting), run `/mcp` in Claude and reconnect it.

ha-mcp's own settings page is turned off: in this app it would edit this app's configuration, not ha-mcp's. Except for `legacy_component_fallback`, which this app turns on (see below), ha-mcp runs with the defaults of its own Home Assistant app (best-practice checks and automatic backups of what it changes on; read-only mode off). Its state lives in `/data/ha-mcp`, and its backups in `/data/ha_mcp_backups`; both are part of the app's Home Assistant backups.

If you also installed ha-mcp's optional `ha_mcp_tools` component in Home Assistant (through the Marketplace, formerly HACS), keep it on the same version as the bundled ha-mcp, which each release of this app lists under **Bundled versions**. While the two differ, tools that have a fallback work as if the component were not installed, with fewer features, and the app log shows a `legacy_component_fallback` warning. (The same warning around a restart of Home Assistant can just mean that ha-mcp could not reach it.) Tools that only the component provides, such as its file tools, can fail until the versions match.

The integration provides dozens of tools for:
- Entity search and control
- Automation and script management
- Dashboard configuration
- History and statistics
- Device registry access
- And much more

### Disabling the Integration

If you don't want the Home Assistant MCP integration, you can disable it in the app configuration:

```yaml
enable_ha_mcp: false
```

### Using Your Own ha-mcp

If you already run ha-mcp somewhere else — the ha-mcp app, or your own install — you can point Claude at it instead of the bundled one. Turn the bundled one off:

```yaml
enable_ha_mcp: false
```

Save and restart the app: on start it removes its own `ha-mcp` registration. Then register yours in the terminal:

```bash
claude mcp add-json --scope user home-assistant '{"type":"http","url":"http://<hostname>:9583/<secret path>"}'
```

The ha-mcp app prints its full MCP Server URL in its log. Use the hostname shown on its **Info** tab (for example `b37de126-ha-mcp`): this app reaches it over Home Assistant's internal network. For a separate install, use an address this app can reach. Keep the URL private — its secret path is what lets a client in. `--scope user` makes every session load it, whatever folder it starts in, and the registration is kept in `/data/home` across restarts and updates.

The app only ever removes registrations it created itself. Once yours is registered in the user scope, as `home-assistant` (the name ha-mcp's own docs use) or `ha-mcp`, the app keeps it even with `enable_ha_mcp` on: it does not start the bundled server, and logs a warning saying why. Setting `enable_ha_mcp: false` is the clean way, and silences that warning.

### Home Assistant's Own MCP Server

Home Assistant has a built-in MCP server, and since Home Assistant 2026.10 other apps can announce their own MCP servers to it. Turn on `enable_ha_core_mcp` (labelled "Home Assistant Core's MCP server" on the Configuration tab) and the app registers Home Assistant's server with Claude as `ha-core`, so Claude gets every tool set Home Assistant serves there:

- Home Assistant's own: **Device control** (id `assist`) and **Home Assistant** (id `homeassistant`)
- tool sets that integrations add
- MCP servers other apps announced, once you add them under **Settings → Devices & services**

To set it up:

1. In Home Assistant, go to **Settings → System → AI**. If the **Model Context Protocol** card shows an **Enable** button, select it.
2. Set `enable_ha_core_mcp: true` and restart this app.
3. When another app's MCP server shows up as discovered under **Settings → Devices & services**, add it. No app restart is needed: new Claude sessions see it; in a session already open, run `/mcp` and reconnect `ha-core`.

Choose what Claude gets in the server's options (**Settings → System → AI**, then **Configure** next to **Main URL**): **Expose all AI tools** (the default) serves everything, or pick tool sets. If the bundled ha-mcp is on, deselect Home Assistant's own two sets, **Device control** and **Home Assistant**: both overlap ha-mcp, and Claude would see the same abilities twice. If you connected your own ha-mcp directly (see Using Your Own ha-mcp), deselect its tool set here too.

Keep the selection to the sets you use. With **Expose all AI tools** on, every integration that adds a tool set reaches Claude as well, and some add many: Spook's set alone brings over 200 tools, among them ones that clear statistics, remove devices, uninstall apps and install updates.

At every start the app log names the apps that offer an MCP server and whether Home Assistant has added each one. For an app it has added, the line ends with a command that gives that app's tools a server of their own in Claude, unless you already have one for them (in any scope: the line then names it), for example:

```bash
claude mcp add-json --scope user esphome '{"type":"http","url":"http://supervisor/core/api/mcp/mcp-01JQ7Z3V9K2M4N6P8R0S1T3W5X","headersHelper":"/opt/scripts/ha-core-mcp-headers.sh"}'
```

Run it in this app's terminal if you want it, under any name you like; new Claude sessions load it, and in one already open, `/mcp` connects it. It still goes through Home Assistant, which serves each tool set at its own address, with the same token helper as `ha-core`, so nothing secret is written down. What it gives you: its own line in `/mcp`, where you can turn it off or reconnect it on its own. Then deselect that app's tool set in `ha-core`'s options above, or Claude sees its tools twice. The app never adds or removes these servers. Claude cannot reach these MCP servers without Home Assistant: the ESPHome Device Builder's, for one, admits only Home Assistant itself.

Good to know:

- Tools from other apps reach Claude through Home Assistant's MCP client, which caps each call (30 seconds on current Home Assistant; ha-mcp's docs give 10), opens a new connection for every call, simplifies tool input schemas, and passes tools only. For ha-mcp itself, a direct connection works better.
- At startup the app checks once whether Home Assistant Core's MCP server answers. If it is off, the app log says "Home Assistant Core's MCP server is not enabled", and `/mcp` in Claude shows `ha-core` as failed until you turn it on. Right after a host reboot Home Assistant may not be up yet: the log then says "Home Assistant is not reachable yet". Claude sessions started after Home Assistant is up connect; in one already open, run `/mcp` and reconnect `ha-core`. If Home Assistant refuses the app's token, the log says so with the HTTP status. With `enable_ha_core_mcp` off, the log still names the apps that offer an MCP server, if any.
- Claude reaches the server through the Supervisor with this app's token, which a small helper reads from the session when Claude connects. The token is never written to Claude's configuration.
- The app only ever removes or replaces an `ha-core` registration it created itself. If you already have an MCP server named `ha-core` of your own, the app keeps it, does not register Home Assistant's, and logs a warning saying how to switch (`claude mcp remove --scope user ha-core`, then restart the app).
- Tools from other apps and from integrations are only as trustworthy as what provides them. With `dangerously_skip_permissions` on, Claude runs them without asking, and what they return can steer it.

To have Claude ask you first before the tools that change things, add `ask` rules to Claude's settings, `/data/home/.claude/settings.json` (create it if it is missing, or add to its `permissions` block). An `ask` rule holds even with `dangerously_skip_permissions` on. For the ESPHome Device Builder, these cover flashing a device and every change to configurations and secrets:

```json
{
  "permissions": {
    "ask": [
      "mcp__ha-core__esphome-device-builder__install",
      "mcp__ha-core__esphome-device-builder__create_device",
      "mcp__ha-core__esphome-device-builder__update_config",
      "mcp__ha-core__esphome-device-builder__add_component",
      "mcp__ha-core__esphome-device-builder__upsert_automation",
      "mcp__ha-core__esphome-device-builder__delete_automation",
      "mcp__ha-core__esphome-device-builder__set_secret"
    ]
  }
}
```

`install` compiles and flashes the device, which cannot be undone, and `set_secret` can overwrite a value in ESPHome's `secrets.yaml` for good. The rest of its tools only read or build. If you registered the app as a server of its own, put that server's name in place of `ha-core`. Other tool sets have tools like these too, Spook's among them: `/mcp` in Claude lists each server's tools, and the same kind of rule covers any of them. Claude applies the change to open sessions too, and `/permissions` lists every rule with the file it comes from.

### Install as App (PWA)

Claude Terminal can be installed as a Progressive Web App on your phone or tablet for quick access without opening a browser.

#### How to Install

**iOS (Safari):**
1. Open Claude Terminal in Safari
2. Tap the Share button (square with arrow)
3. Scroll down and tap "Add to Home Screen"
4. Tap "Add"

**Android (Chrome):**
1. Open Claude Terminal in Chrome
2. Tap the menu (⋮) in the top right
3. Tap "Add to Home screen" or "Install app"
4. Tap "Install"

**Desktop (Chrome/Edge):**
1. Open Claude Terminal in Chrome or Edge
2. Click the install icon in the address bar (or menu → "Install Claude Terminal Prowine")
3. Click "Install"

#### Access Methods

The PWA works with any of these access methods:
- **HA external URL**: Through Home Assistant's sidebar (via Nabu Casa or reverse proxy)
- **Custom reverse proxy**: e.g., `https://claude.yourdomain.com`
- **Direct port**: `http://your-ha-ip:7680` — off by default, see the warning below

**Tip:** For the most reliable PWA experience, install via a stable URL (reverse proxy, or the direct port) rather than HA ingress. Ingress tokens can rotate, which may require re-adding the app.

> [!WARNING]
> **The direct port has no authentication.** Ingress is gated by your Home
> Assistant login; port 7680 is not gated by anything. The web UI proxies
> straight through to a writable terminal attached to a root shell with access
> to `/config`, `/share`, every app's config, and — if you enabled it — the
> host Docker socket. Anyone who can reach `http://your-ha-ip:7680` has all of
> that, with no password.
>
> The app does refuse terminal connections opened by *other websites*, so a
> page someone on your LAN visits cannot reach the terminal through their
> browser. That closes the browser route only — anything that connects to the
> port directly still gets in.
>
> That is why the port is **not published by default**. To turn it on, open the
> app's **Configuration → Network** section, set **7680** as the host port,
> and save. Only do this on a network you trust, or put an authenticating
> reverse proxy in front of it **and set `proxy_token`** (below), since
> otherwise anything that skips the proxy reaches the port directly. Never
> forward this port to the internet.
>
> While the port is unpublished, the app refuses every connection that does
> not come through Home Assistant ingress — including other apps on the same
> machine, which could otherwise reach it over Home Assistant's internal
> network. A reverse proxy running as another app (Nginx Proxy Manager, for
> example) is turned away too, even when it reaches this app by its internal
> hostname; the app log says `Refused request from "172.30.33.x"`. Give it
> `proxy_token` (below) rather than publishing the port.
>
> **Upgrading from 2.8.5 or earlier?** The port used to be published by
> default. If you reach the app at `http://your-ha-ip:7680` (including a PWA
> installed from that URL) and it stops loading after the upgrade, re-add the
> port as above — your setup still works, it just has to be asked for now.

#### Locking the Port to Your Reverse Proxy

A reverse proxy with its own login (Authelia, Authentik, Cloudflare Access,
basic auth, …) protects only the requests that go through it. With port 7680
published, anything that connects to the port directly skips the proxy: other
devices on your LAN and every other app on the machine. Home Assistant cannot
publish a port to one interface only, so the app has to tell your proxy apart
itself:

1. Generate a long random value, for example with `openssl rand -hex 32`.
2. Put it in the app's `proxy_token` option and restart the app. The log then
   says `proxy_token is set: the web UI admits Home Assistant ingress, and any
   client that sends the token`.
3. Have your proxy add it to every request it forwards, in an
   `X-Claude-Terminal-Token` header. Your browser never sees it.

Ingress keeps working without the token. Anything else without it gets `403`,
and the log shows `Refused request from "…": no valid X-Claude-Terminal-Token`.
The header is removed before the request goes any further.

**Traefik** (dynamic configuration), with the header middleware after your
authentication middleware:

```yaml
http:
  middlewares:
    claude-terminal-token:
      headers:
        customRequestHeaders:
          X-Claude-Terminal-Token: "<your proxy_token>"
  routers:
    claude-terminal:
      rule: Host(`claude.example.com`)
      middlewares:
        - authelia@docker          # your authentication middleware
        - claude-terminal-token
      service: claude-terminal
  services:
    claude-terminal:
      loadBalancer:
        servers:
          - url: http://your-ha-ip:7680
```

**nginx:** `proxy_set_header X-Claude-Terminal-Token "<your proxy_token>";`
in the `location` that proxies to port 7680, next to the usual WebSocket
`Upgrade`/`Connection` headers.

**Caddy:** `reverse_proxy your-ha-ip:7680 { header_up X-Claude-Terminal-Token "<your proxy_token>" }`.

A proxy running as another app can use the same header while 7680 stays
unpublished: point it at the app's internal hostname, port 7680.

The token travels in the clear between the proxy and the app unless that hop
is HTTPS, so treat the network between them as trusted. Anyone holding the
token, or able to read that traffic, has the same access as the proxy.

#### Offline Support

When your network is unavailable, the app shows a branded offline page with a retry button instead of a browser error. The terminal requires a live connection to function, so reconnect and tap "Retry Connection" to resume.

### Enhanced Features

#### Uploading Files from the Terminal

Any file can go from your device to the app straight from the terminal,
and its path is typed at the prompt for you to use with Claude:

- **Paste** (Ctrl+V, or Cmd+V on a Mac) a screenshot, a copied image or a
  copied file, with the terminal or anything else on the page focused,
  except the Files sidebar: a paste with focus there is a sidebar upload,
  and one with a file preview open is refused (see Uploads under Files
  Sidebar). A clipboard that also holds plain text pastes that
  text instead (copied spreadsheet cells, for example, come with a picture
  of themselves).
- **Drop** files anywhere on the terminal.
- **📎** in the header opens a file picker; pick one file or several.

Where a file goes depends on what it is:

| File | Goes to | Limit |
|---|---|---|
| A PNG, JPEG, GIF, WebP or SVG image of at most 10 MB | `/data/images/`, under a name the app picks (`pasted-<time>-<random>.png`) | 10 MB |
| Anything else: other types, HEIC photos, bigger images | The upload inbox, `/config/uploads/`, under its own name | `upload_max_mb` (25 MB unless you change it) |

Paths are typed at the prompt without pressing Enter, so you can add to the
command before you run it. A name with spaces or other characters the shell
would read is quoted (`'/config/uploads/my report.pdf'`). Several files are
typed in the order they came, separated by spaces. If the terminal cannot take
the text (still loading, say), the paths are copied to the clipboard instead,
or shown in the status bar if that fails too. Folders cannot be dropped: drop
the files inside them.

Progress and refusals show in the status bar beside the header buttons. A
refusal says why: a file over `upload_max_mb` is refused before any of it is
sent, and the message names the limit. It stays until the next message.
Uploads are limited in rate: when the app answers "too many uploads", the
batch stops at that file, and the status bar says how many were not uploaded.
Wait a minute and send those again.

Behind your own reverse proxy (NGINX, Nginx Proxy Manager, Caddy, a tunnel),
the proxy's limit on request size applies first, to every upload, from the
terminal or the Files sidebar. NGINX allows 1 MB unless
`client_max_body_size` is raised, so set it above both `upload_max_mb` and
the 10 MB limit for terminal images, whichever is larger
(`client_max_body_size 30m;` for the default 25 MB) wherever it serves Home
Assistant, or this app's port. A file the proxy turns away is reported as
over the upload limit even though it is under the app's own limit. Home
Assistant ingress is not the cause: the app has it stream uploads through,
so the Supervisor's 16 MiB cap on buffered requests does not apply.

Both places are cleared at startup. `/data/images/` loses the app's own
`pasted-*` files once they are older than `image_retention_days`. **The inbox
is disposable:** every file at its top level is deleted once it is older than
`upload_retention_days`, whoever put it there, if the app made the folder
(see Uploads under Files Sidebar). A name already taken in the inbox gets a
number (`report (1).pdf`); nothing is overwritten. Move files you want to
keep somewhere else in `/config`.

```bash
# Use a typed path with Claude
analyze /data/images/pasted-1732374829123-1a2b3c4d.png
summarise '/config/uploads/my report.pdf'
```

##### Troubleshooting

**A file did not upload:** the status bar says why. The app's log may say
more; check that the disk is not full (`df -h /data /config`).

**A paste uploads nothing, or a copied file pastes as its name:** the
clipboard holds plain text as well as the file, and plain text wins (see
above). Some browsers put a copied file's name on the clipboard that way.
Drop the file or pick it with 📎 (Upload file) instead.

**Browsers:** tested in Chromium-based browsers and Safari (WebKit).

#### Files Sidebar

The **🗂️** button in the header opens a sidebar on the right of the terminal.
Hide it with **»** and it shrinks to a thin rail with buttons to open it again;
drag its left edge to resize it. It remembers whether it was open and how wide
it was. On a phone it covers the terminal while open and is out of the way
entirely when closed.

- **Files** is a tree of `/config`. Click a file to preview it, then **Insert
  path** types its path at the prompt (quoted if it has spaces, never followed
  by Enter) so you can hand it to Claude. **Copy path** puts it on the
  clipboard, and **Download** saves the file to your device. Each folder row
  has a **⋯** button with **Download as zip** and **Upload here**, and
  **⬆️ Upload** puts files in `/config/uploads` (see Uploads below). Dotfiles
  appear when you tick **Hidden files**.
- **Recent changes** lists the files in `/config` changed in the last hour,
  day or week, newest first, so you can see what Claude just edited. What Home
  Assistant rewrites by itself is left out: `.storage`, `deps`, `tts`,
  `backups`, databases and logs. So are build and dependency folders
  (`node_modules`, `venv`, `.venv`, `__pycache__`, ESPHome's `.esphome/build`,
  `.pio`), which would otherwise crowd out real edits.
- **Scratchpad** shows the scratchpad folder of the Claude Code session that is
  running (Claude keeps drafts and generated files there), with a **Scratchpad
  session** picker for any other session, including ones that have ended. It
  is read-only: preview, **Insert path**, **Copy path**, **Download** and
  **Download as zip** work as on the Files tab, uploads do not (there is no
  **Upload** button, and a drop or paste is refused with a notice pointing you
  to Files). Scratchpads live in `/tmp`, so they are gone after the app
  restarts.
- **✓ Check HA configuration** runs `ha core check` and shows the result, so
  you can validate an edit before restarting Home Assistant.

Apart from uploads, the sidebar changes nothing, and it is limited to `/config`. Paths are resolved through
symlinks and must stay inside it, so `/data`, where your Claude login lives, is
not reachable. Which files it shows follows Studio Code Server's defaults:

- `.git`, and any folder ending in `.git` (a bare repository), is never
  listed, previewed, downloaded or zipped: remote URLs in its `config` can carry access tokens.
- `secrets.yaml` is an ordinary file: listed, previewed, downloaded and zipped
  like any other.
- Files that are typically credentials are listed with a 🔒, and are not
  previewed or downloaded unless **Show protected files** is on (see below):
  `.storage`, `.cloud`, `.ssh`, `.gnupg`, `claude-config`, `.env`
  files and `.envrc`, Google Assistant's `service_account.json`, keys and
  certificates (`*.key`, `*.pem`, `*.p12`, `id_rsa` and
  friends), `.git-credentials`, `.gitconfig`, `.netrc`, `.npmrc`, `.pypirc`,
  and Claude Code's own `.credentials.json` and `.claude.json`. A symlink to
  one of these gets the 🔒 too.
- An upload still being written (`.ctp-upload-*.part`) is not listed. Any
  other `*.part` file is an ordinary file, listed and zipped like the rest.
- A name that is not valid UTF-8 (Linux allows almost any bytes in a name;
  such names usually come from old archives or other systems) cannot be shown
  or asked for, so it is left out of the listing, recent changes and zips,
  with everything inside such a folder. It is counted as a name that could
  not be read rather than dropped silently; recent changes counts every such
  name its search passed, however old, since without the name it cannot tell
  when the file changed. In the terminal `ls` shows it with `?` in place of
  those bytes; rename it there to bring it back.

Previews show at most the first 256 KB of a file, as plain text; binary files
are recognised and not shown. Some kinds are shown as what they are instead:

- **Images** (PNG, JPEG, GIF, WebP, AVIF, BMP, ICO, SVG) as pictures, up to
  25 MB each. An SVG's text can be copied too, and any script in it never runs.
- **Audio** (MP3, M4A, AAC, OGG, Opus, WAV, FLAC) and **video** (MP4, M4V,
  WebM, MOV) in a player you can seek, with no size limit: the file streams.
  Whether one plays is up to your browser (MOV mostly plays in Safari only).
  Closing the preview stops it.
- **Archives** as a list of what they hold: names, sizes and dates, nothing
  extracted. That is ZIP and the formats that are zips under another name
  (Python wheels `.whl`, `.jar`, `.apk`, `.epub`, `.xpi`, `.nupkg`, and
  Office/OpenDocument files), and TAR, plain or compressed: `.tar.gz`/`.tgz`,
  `.tar.zst`/`.tzst` and `.tar.br`. A listing shows the first 2000 entries and
  counts the rest. A large compressed tar has to be unpacked to be listed, so
  it stops after 10 seconds and says so; a plain `.tar` lists quickly at any
  size. Listing an archive counts towards the same two-at-a-time limit as zip
  downloads.
- **Archives inside a plain `.tar`** show as links: click one to list what it
  holds, and **← back** to return. A Home Assistant backup is such a tar,
  with one `.tar.gz` per app, so each app's files can be looked through
  without restoring anything. A backup made with a password keeps those
  inner archives encrypted, and they cannot be listed here. Only one level
  down, and only inside a plain `.tar`.
- **A single `.gz` file** (not a `.tar.gz`) is shown unpacked as text, with
  its original name and unpacked size when the file records them. Like any
  preview it shows at most the first 256 KB.

Anything else, or a file your browser cannot show, can still be downloaded. A
folder lists at most 1000 entries.

**Show protected files.** Tick it to preview and download the files marked
🔒. An amber strip across the sidebar stays up while it is on. Nothing
remembers it: it is off again every time the page loads. It shows on the Files
tab, and on Recent changes while it is on. Turning it off closes any protected
preview that is open. It works with **Hidden files**: most protected entries
are dotfiles, so to open `.storage/auth`, tick **Hidden files** to see
`.storage` and **Show protected files** to open what is inside. `.git` stays
unavailable either way.

**Downloads.** **Download** in a file's preview saves the file as it is. A file
reached through a symlink is saved under the name you clicked, not the name of
its target. **Download as zip** in a folder's **⋯** menu packs the folder and
everything below it, by these rules:

- Protected files and folders, `.git`, symlinks and uploads still being
  written are never put in a zip, even with **Show protected files** on, and a protected
  folder's **Download as zip** is disabled. A symlinked folder zipped from its
  own **⋯** packs the folder it points to, under the name you clicked; it is
  only symlinks *inside* the folder being zipped that are left out.
- A zip holds at most 200 MB before compression. A bigger folder is refused,
  and the message in the sidebar names its largest files so you can zip the
  parts you need. There is no zip of all of `/config` (the recorder database,
  `home-assistant_v2.db`, is usually over the limit on its own); use Home
  Assistant's backups for that.
- A folder with more than 20,000 entries, nested more than 8 levels deep, or
  that takes more than 3 seconds to list, is refused too.
- Two zips can be prepared or sent at once. A third does not start; the
  sidebar says so, and you can try again when one has finished.
- Within each folder, files come first and then subfolders, each sorted by
  name (capital letters before lowercase ones). Empty folders are left out.
  Photos, video, audio, archives and Office documents are stored as they are,
  not compressed again.
- If the folder you zip is named like a Windows drive (`C:x`), the zip and the
  folder inside it are named `C_x`. Folders and files inside it keep their
  names.
- Dotfiles that are not protected, such as `.gitignore`, are included whether
  or not **Hidden files** is ticked.

A link on another site cannot make your browser download a file or a zip from
the app: such a request is refused.

In the Home Assistant Companion app, the app's web view may preview a download
instead of saving it. If a download does not save, open Home Assistant in a
browser and download it from there.

**Uploads.** Files go into `/config` from your device in these ways:

- **⬆️ Upload** in the sidebar's toolbar puts them in the inbox,
  `/config/uploads`, which is made the first time it is needed. A name that is
  taken there gets a number instead (`photo (1).jpg`).
- **Upload here** in a folder's **⋯** menu puts them in that folder. If a file
  of that name is already there, the sidebar asks: **Replace**, **Keep both**
  (the new one gets a number) or **Cancel** (Escape cancels too, while the question has focus).
  When the question takes focus, it is on **Keep both**, so Enter loses nothing. If you hide
  the sidebar while a question waits, a dot on the **🗂️** button (and on the rail) shows that
  one is waiting, and the upload waits for your answer; open the sidebar to answer it. Nothing is
  ever overwritten without that question. Replace swaps in the whole new file at once and keeps
  the old file's permissions, so a private key stays private; Replace is not
  offered when the name belongs to a folder or a link.
- **Dropping files** on a folder row means Upload here; dropping them anywhere
  else on the sidebar sends them to the inbox. Folders themselves cannot be
  dropped: drop the files inside them.
- **Pasting files** (Ctrl+V, or Cmd+V on a Mac) after you click a row in the
  sidebar, or move to something in it with Tab, follows the same rule, with
  the selected row in place of the row dropped on: with a folder selected,
  they go into that folder (Upload here); with a file or nothing selected, or
  the sidebar down to its rail, they go to the inbox. With a folder's **⋯**
  menu open, they go into that folder. A folder that is no upload target
  refuses them, as it refuses a drop. Nothing is typed into the terminal.
  Where focus is decides, not where text happens to be selected: in Safari,
  clicking a button other than a row does not move focus, so click the row.
  While a file's preview is open, a pasted file is refused: close the preview
  first. A clipboard that also holds plain text pastes that text instead, as
  in the terminal.
- **From the terminal**, 📎, a paste or a drop puts anything but a small
  image in the inbox and types its path at the prompt (see Uploading Files
  from the Terminal).

You can pick, drop or paste several files at once; they upload one after another, a
progress bar shows how far each has got, and a question about a taken name
comes up for each in turn. The question takes focus only if you are working
in the sidebar; if you are typing in the terminal, or have a preview open, it
waits in the sidebar and the notice asks you to answer there, so a keystroke
meant for the terminal never answers it. Once they are in, the last file is
shown in the tree. Its preview opens only if you are still in the sidebar, and
not when any file in the batch was refused. A sidebar upload types nothing
into the terminal. A file whose name marks it as protected (a certificate such as
`fullchain.pem`, say) is shown in the tree but not opened unless **Show
protected files** is on.

Any type of file can be uploaded, up to `upload_max_mb` (25 MB unless you
change it; at most 1024 MB); a bigger one is refused before any of it is
sent, and the message names the limit. Names are cleaned: folders in the
name, control characters, invisible text-direction marks (which can make a
name read backwards) and leading dots are taken out (`.env` arrives as
`env`), and a very long name is shortened. Names are stored in Unicode's
composed form (NFC), so an accented letter typed on one device and the same
letter in a name from a Mac are one name. A file already in the folder whose
name only looks the same (the same letters stored another way, copied in over
Samba, say) counts as taken: the question names that file, and Replace
overwrites it under its own name (in a folder of over 10,000 entries, only the
exact name is checked). New files can be read by everyone
and run by no one (`0644`). Certificates and keys can be uploaded like any
other file. `secrets.yaml` is an ordinary name; replacing one goes through the
same question. An upload has 30 minutes to arrive, or longer if you raise
`upload_max_mb` (enough for a file at the limit over a 128 kbit/s link), but
never more than 12 hours.

If the app has to refuse a write, the message says why: the file system is
read-only, the app is not allowed to write there, the name is too long for
the file system, or the disk is full. Uploads are limited in rate: when the
app answers "too many uploads", the batch stops at that file, and one line
says how many were not uploaded (or names the one). Wait a minute and pick
the rest again.

Some folders are never upload targets: protected ones (their **Upload here**
is disabled and says why), `deps` (Home Assistant's own Python packages),
`.git`, anything outside `/config`, and a symlinked folder, which has no
**Upload here** at all. Upload into the folder it points to instead. The
folders inside a symlinked folder are listed at their real location, and do
have **Upload here**.

**The inbox is disposable.** At every start, the app deletes each file at
the top level of `/config/uploads` that was last modified more than
`upload_retention_days` days ago (30 unless you change it; `0` keeps them
forever), whoever put it there, Claude included. Folders inside the inbox,
and anything in them, are left alone, as are symlinks at its top level, and
so is every folder you chose with **Upload here**, except `/config/uploads`
itself: Upload here on it puts files in the inbox, and its menu says that
files there are cleared after `upload_retention_days` if the app made the
folder (it holds `.ctp-inbox`, below). Keep files you want to last somewhere
else. If `/config/uploads` is a
symlink or a file rather than a folder, it is never swept, and uploads to the
inbox are refused until it is a plain folder again.

Only an inbox the app made is swept. When it makes `/config/uploads`, it
writes a one-line note into it, `.ctp-inbox`, which marks the folder as its
own; the sidebar never shows the note, nor puts it in a zip, and the sweep
never deletes it. If you already had a folder called `uploads` in `/config`,
uploads go into it as well, but nothing in it is ever deleted: the log says
at every start that it is not swept, and why (unless `upload_retention_days`
is `0`, when nothing is swept anyway). If the app cannot write the note,
the log says so, and that inbox is not swept either. To have such a folder
swept like an inbox the app made, create the marker yourself (`touch
/config/uploads/.ctp-inbox` in the terminal). To keep it as your own, move or
rename it, and the app makes a fresh inbox on the next upload. Deleting
`.ctp-inbox` stops the sweep in the same way; the marker must be a plain
file, not a symlink.

An unfinished upload never leaves a partial file: if the connection drops,
the browser stops sending, the disk fills up, or the app restarts mid-way,
what had arrived is deleted (at the next start, in the last case). A page on
another site cannot upload into your `/config`: such a request is refused.

#### Persistent Package Management
- **System packages**: Install APK packages that survive restarts
- **Python packages**: Install pip packages in persistent virtual environment
- **Auto-install**: Configure packages to install automatically on startup
- **Simple command**: Use `persist-install` for all package management
- **Claude commands and skill**: the app's `/install`, `/install-python` and `/list-packages` commands and its persistent-package skill are refreshed in `~/.claude` on every start, so an update reaches existing installs. Your own commands and skills are left alone; save a variant of a shipped one under a different name, or the next start replaces it
- **Storage location**: `/data/packages/` (permanent storage)

See [PERSISTENT_PACKAGES.md](PERSISTENT_PACKAGES.md) for complete guide.

#### Session Management
- **Interactive menu**: Choose between new, continue, or resume sessions
- **GitHub CLI**: Pre-installed with persistent authentication
- **tmux integration**: Sessions persist across browser refreshes
- **Your own tmux settings**: put them in `~/.tmux.local.conf`. `~/.tmux.conf` is rewritten from the app on every start (it carries the mouse and clipboard setup), and it sources `~/.tmux.local.conf` last, so your settings win and survive restarts
- **Key buttons**: the header's `^C`, `Tab`, `⇧Tab`, `Esc`, arrow, `⇧↵` and `Enter` buttons send those keys, for phones and tablets without a keyboard. `⇧Tab` (Shift+Tab) is the one Claude uses to switch permission mode
  - `⇧↵` sends Shift+Enter: a new line in Claude's prompt without sending it, which an on-screen keyboard has no key for
  - Two Ctrl+C in a row quit Claude, so after a tap on `^C` the button is dimmed for two seconds and a second tap is ignored. To quit Claude, type `/exit`. Ctrl+C on a real keyboard is not affected
- **Text size**: the header's **Aa** button opens **A−** / size / **A+**, from 8 to 32 px; tap the size to go back to 13, ttyd's default. The size is kept in this browser, so a phone and a 4K screen each keep their own, and it applies at once. Unlike browser zoom, only the terminal changes, not the rest of Home Assistant. The popover closes a second after the last change, on a tap elsewhere, or with Escape
  - Every browser shows the same tmux session, and tmux sizes it to the one used most recently: after typing on a phone with a large size, a desktop still open shows the phone's width until you type there
- **Mouse and selection**: mouse reporting is on by default, so the wheel (and a touch swipe) always scrolls something sensible. Inside a full-screen program that wants the mouse - Claude Code, vim, htop - the wheel scrolls *that program's* view, the same content `PgUp`/`PgDn` moves through. At a shell prompt, where nothing has claimed the mouse, it scrolls tmux history instead. Nothing detects which program is running; tmux routes the wheel to whoever asked for it
  - **Drag to select**: a plain drag selects in tmux and copies to your clipboard automatically when you release
  - **Shift+drag** (**Option+drag** on macOS) selects using the terminal's own selection instead, which reaches into the full scrollback and also copies automatically. Use it when a full-screen app wants the mouse for itself
  - Turn reporting off with the `tmux_mouse_mode` option, or live with **Prefix + m**. With it off the wheel sends arrow keys to full-screen apps; scroll with `Ctrl+B, [`
- **New line without sending**: **Shift+Enter** inserts a line break in Claude's prompt. The terminal sends `\` + Enter for it, which Claude Code reads as a newline (and a shell as a line continuation). Claude's `/terminal-setup` is not needed and cannot configure this browser terminal
- **Clipboard (OSC 52)**: tmux runs with `set-clipboard on`, so any process on the terminal can place text on your system clipboard. This was always the intent of that setting, but the sequence was inert until the wrapper gained a handler — it is now live. Every such copy flashes the clipboard button in the header and leaves an unread dot on it, so a copy that arrives while you are reading the terminal is still there when you look up. Clicking the button places the text on your browser clipboard and clears the dot. Clipboard *read* requests are refused, so no process can exfiltrate your clipboard through the terminal. Control bytes are stripped from anything the wrapper puts on the clipboard (every byte below a space except tab and newline, so `ESC` and carriage return too), because clipboard text you later paste is interpreted by the terminal: without this, a copy driven by a process on the terminal — or by the name of a file another app wrote into `/config` and you copied from the Files sidebar — could carry an end-of-paste marker and make your next paste run a command. Ordinary text, including multi-line copies, is unchanged
  - **Over the direct `:7680` port, the click is required.** Browsers only expose the clipboard API on a secure origin, so on plain HTTP the copy is held until you click the clipboard button. Through Home Assistant ingress (HTTPS) it lands automatically and the button is just a notification. Selecting text with the mouse is unaffected either way — that path copies through the terminal itself, not the clipboard API

## Troubleshooting

- Run `claude-doctor` in the terminal first — it reports the environment faults
  behind most failures, including the two that look like a hang rather than an
  error: a CPU without AVX (common on Proxmox/QEMU VMs using the default `kvm64`
  CPU type) and a Claude binary that is installed but aborts on launch
- If Claude doesn't start automatically, try running `claude` manually
- If you see permission errors, try restarting the app
- If you have authentication issues, try logging out and back in
- Check the app logs for any error messages

## Credits

**Original Creator:** Tom Cassady ([@heytcass](https://github.com/heytcass))
**Fork Maintainer:** Javier Santos ([@esjavadex](https://github.com/esjavadex))

This app was created and enhanced with the assistance of Claude Code itself! The development process, debugging, and documentation were all completed using Claude's AI capabilities - a perfect demonstration of what this app can help you accomplish.