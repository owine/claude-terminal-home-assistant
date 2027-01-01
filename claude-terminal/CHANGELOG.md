# Changelog

## [3.8.6](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.5...v3.8.6) (2027-01-01)

**1 bug fix · 5 dependency updates**

### 🐛 Bug Fixes

- replace the Claude logo and ship licence notices in the image ([#736](https://github.com/owine/claude-terminal-home-assistant/issues/736))

### 📦 Dependencies

- update dependency ha-mcp to v10.0.1 ([#749](https://github.com/owine/claude-terminal-home-assistant/issues/749))
- update tmux apk package to v3.8b-r0 ([#743](https://github.com/owine/claude-terminal-home-assistant/issues/743))
- update ghcr.io/home-assistant/base docker tag to v3.25 ([#739](https://github.com/owine/claude-terminal-home-assistant/issues/739))
- update ghcr.io/home-assistant/base:3.24 docker digest to 79952bf ([#738](https://github.com/owine/claude-terminal-home-assistant/issues/738))
- update vim apk package to v9.2.1611-r0 ([#730](https://github.com/owine/claude-terminal-home-assistant/issues/730))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.352 ¹ |
| ha-mcp | 10.0.1 |
| ttyd | 1.7.7 |
| tmux | 3.8b |
| Node.js | 26.15.1 |
| GitHub CLI | 2.108.0 |
| Home Assistant CLI | 6.2.0 |
| uv | 0.14.0 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.5](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.4...v3.8.5) (2026-12-27)

**ha-mcp 10:** Claude now has to read ha-mcp's best-practices guide before it can call services or manage pipelines. `ha_bulk_control` and `ha_get_operation_status` are now part of `ha_call_service`, so update any saved prompts, skills or permission rules that name them.

**1 dependency update**

### 📦 Dependencies

- update dependency ha-mcp to v10 ([#728](https://github.com/owine/claude-terminal-home-assistant/issues/728))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.352 ¹ |
| ha-mcp | 10.0.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.108.0 |
| Home Assistant CLI | 6.2.0 |
| uv | 0.14.0 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.4](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.3...v3.8.4) (2026-12-27)

**2 bug fixes · 2 dependency updates**

### 🐛 Bug Fixes

- keep ha-mcp working beside a component of another version ([#726](https://github.com/owine/claude-terminal-home-assistant/issues/726))
- install Python packages one at a time when they fail together ([#714](https://github.com/owine/claude-terminal-home-assistant/issues/714))

### 📦 Dependencies

- update dependency globals to v17.15.1 ([#719](https://github.com/owine/claude-terminal-home-assistant/issues/719))
- update dependency home-assistant/cli to v6.2.0 ([#712](https://github.com/owine/claude-terminal-home-assistant/issues/712))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.352 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.108.0 |
| Home Assistant CLI | 6.2.0 |
| uv | 0.14.0 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.3](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.2...v3.8.3) (2026-12-22)

**4 bug fixes · 3 dependency updates**

### 🐛 Bug Fixes

- state the shipped package skill's rule once, with its reason ([#709](https://github.com/owine/claude-terminal-home-assistant/issues/709))
- drop the auth helper options that piped a code into claude ([#707](https://github.com/owine/claude-terminal-home-assistant/issues/707))
- keep --dangerously-skip-permissions when the session picker is missing ([#706](https://github.com/owine/claude-terminal-home-assistant/issues/706))
- request NET_RAW so packet tools work on new installs ([#694](https://github.com/owine/claude-terminal-home-assistant/issues/694))

### 📦 Dependencies

- update all non-major dependencies ([#700](https://github.com/owine/claude-terminal-home-assistant/issues/700))
- update alpine packages ([#691](https://github.com/owine/claude-terminal-home-assistant/issues/691))
- update dependency claude-code to v2.1.352 ([#693](https://github.com/owine/claude-terminal-home-assistant/issues/693))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.352 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.108.0 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.14.0 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.2](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.1...v3.8.2) (2026-12-16)

> **The ha-mcp old-name check runs now.** 3.8.1's check for files still naming the bundled server's old tools (`mcp__home-assistant__<tool>`) never ran: it used a `grep` option that the app's BusyBox tools lack, and found nothing on every install. 3.8.2 runs it. If you updated from 3.7 or earlier, read the app log after this update: it names any settings, skill, agent, command, rule, `CLAUDE.md` or memory file still using the old names. Rename them to `mcp__ha-mcp__<tool>`.

**1 bug fix**

### 🐛 Bug Fixes

- find ha-mcp's old tool names with BusyBox's grep ([#690](https://github.com/owine/claude-terminal-home-assistant/issues/690))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.345 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.107.0 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.15 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.8.0...v3.8.1) (2026-12-16)

> **Check more than settings for ha-mcp's old tool names.** 3.8.0 renamed the bundled server's tools from `mcp__home-assistant__<tool>` to `mcp__ha-mcp__<tool>`, but its start-up warning only checked settings files. 3.8.1 also warns about skills, agents, commands, rules, `CLAUDE.md` and Claude's memory that still name the old tools. Those don't fail loudly: Claude just stops finding the tools they point to. After updating, read the app log and rename what it lists.

**2 bug fixes**

### 🐛 Bug Fixes

- warn about skills, agents, CLAUDE.md and memory that name ha-mcp's old tools ([#688](https://github.com/owine/claude-terminal-home-assistant/issues/688))
- find the user's own server for an app's tool set in every scope ([#687](https://github.com/owine/claude-terminal-home-assistant/issues/687))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.345 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.107.0 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.15 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.8.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.7.1...v3.8.0) (2026-12-16)

> **The bundled ha-mcp server is now called `ha-mcp` in Claude.** Its tools are named `mcp__ha-mcp__<tool>` instead of `mcp__home-assistant__<tool>`. The app moves its registration by itself. If you wrote permission rules or hooks for the old names, rename them: the app log warns at start about any settings file that still uses them.

**2 features · 3 dependency updates**

### ✨ Features

- register the bundled ha-mcp with Claude as ha-mcp ([#686](https://github.com/owine/claude-terminal-home-assistant/issues/686))
- name the apps that offer MCP servers at startup ([#681](https://github.com/owine/claude-terminal-home-assistant/issues/681))

### 📦 Dependencies

- update dependency astral-sh/uv to v0.13.15 ([#684](https://github.com/owine/claude-terminal-home-assistant/issues/684))
- update dependency claude-code to v2.1.345 ([#678](https://github.com/owine/claude-terminal-home-assistant/issues/678))
- update dependency eslint to v10.17.0 ([#679](https://github.com/owine/claude-terminal-home-assistant/issues/679))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.345 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.107.0 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.15 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.7.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.7.0...v3.7.1) (2026-12-14)

**1 bug fix · 1 dependency update**

### 🐛 Bug Fixes

- keep ha-mcp's registration when it is already current ([#671](https://github.com/owine/claude-terminal-home-assistant/issues/671))

### 📦 Dependencies

- update dependency cli/cli to v2.107.0 ([#674](https://github.com/owine/claude-terminal-home-assistant/issues/674))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.107.0 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.14 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.7.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.6.3...v3.7.0) (2026-12-13)

> **Requires Home Assistant 2026.12.2.** The bundled ha-mcp 9.5.0 needs 2026.12.1 or newer, and the app asks for 2026.12.2, which fixes a security issue in 2026.12.1. On an older Home Assistant, this update appears once you update Home Assistant.

**4 features · 2 bug fixes · 1 dependency update**

### ✨ Features

- opt-in connection to Home Assistant Core's MCP server ([#666](https://github.com/owine/claude-terminal-home-assistant/issues/666))
- **picker:** list other windows and check free memory before starting Claude ([#661](https://github.com/owine/claude-terminal-home-assistant/issues/661))
- window bar for the terminal's tmux windows ([#663](https://github.com/owine/claude-terminal-home-assistant/issues/663))
- terminal text size control in the header ([#662](https://github.com/owine/claude-terminal-home-assistant/issues/662))

### 🐛 Bug Fixes

- require Home Assistant 2026.12.2 for ha-mcp 9.5.0 ([#670](https://github.com/owine/claude-terminal-home-assistant/issues/670))
- keep a user's own home-assistant MCP registration ([#665](https://github.com/owine/claude-terminal-home-assistant/issues/665))

### 📦 Dependencies

- update all non-major dependencies ([#668](https://github.com/owine/claude-terminal-home-assistant/issues/668))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.5.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.106.1 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.14 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.6.3](https://github.com/owine/claude-terminal-home-assistant/compare/v3.6.2...v3.6.3) (2026-12-12)

**1 bug fix · 2 dependency updates**

### 🐛 Bug Fixes

- close a tmux window when its shell exits ([#648](https://github.com/owine/claude-terminal-home-assistant/issues/648))

### 📦 Dependencies

- update nodejs apk package to v24.24.0-r0 ([#658](https://github.com/owine/claude-terminal-home-assistant/issues/658))
- update python3 apk package to v3.14.11-r0 ([#652](https://github.com/owine/claude-terminal-home-assistant/issues/652))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.4.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.24.0 |
| GitHub CLI | 2.106.1 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.13 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.6.2](https://github.com/owine/claude-terminal-home-assistant/compare/v3.6.1...v3.6.2) (2026-12-06)

**4 bug fixes**

### 🐛 Bug Fixes

- recreate the tmux session when it is gone, instead of a dead terminal ([#644](https://github.com/owine/claude-terminal-home-assistant/issues/644))
- run bash in new tmux windows, like the first ([#647](https://github.com/owine/claude-terminal-home-assistant/issues/647))
- don't send input to a disconnected terminal and say it was sent ([#643](https://github.com/owine/claude-terminal-home-assistant/issues/643))
- stop ttyd asking "Close terminal?" on reload or close ([#641](https://github.com/owine/claude-terminal-home-assistant/issues/641))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.4.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.106.1 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.13 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.6.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.6.0...v3.6.1) (2026-12-04)

**1 bug fix**

### 🐛 Bug Fixes

- keep ha-mcp's per-request log lines out of the app log ([#637](https://github.com/owine/claude-terminal-home-assistant/issues/637))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.4.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.106.1 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.13 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.6.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.5.2...v3.6.0) (2026-12-04)

> **Requires Home Assistant 2026.12.** ha-mcp now runs as one background server shared by every Claude session. If Claude shows `home-assistant` as failed right after an update, run `/mcp` and reconnect.

**1 feature · 2 bug fixes · 3 dependency updates**

### ✨ Features

- run ha-mcp as one loopback HTTP server ([#631](https://github.com/owine/claude-terminal-home-assistant/issues/631))

### 🐛 Bug Fixes

- require Home Assistant 2026.12 for the bundled ha-mcp ([#627](https://github.com/owine/claude-terminal-home-assistant/issues/627))
- post the login notification over the Supervisor socket ([#618](https://github.com/owine/claude-terminal-home-assistant/issues/618))

### 📦 Dependencies

- update all non-major dependencies ([#629](https://github.com/owine/claude-terminal-home-assistant/issues/629))
- update dependency globals to v17.15.0 ([#626](https://github.com/owine/claude-terminal-home-assistant/issues/626))
- update dependency claude-code to v2.1.332 ([#620](https://github.com/owine/claude-terminal-home-assistant/issues/620))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.332 ¹ |
| ha-mcp | 9.4.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.106.1 |
| Home Assistant CLI | 6.1.1 |
| uv | 0.13.13 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.5.2](https://github.com/owine/claude-terminal-home-assistant/compare/v3.5.1...v3.5.2) (2026-12-02)

**2 bug fixes · 2 dependency updates**

### 🐛 Bug Fixes

- arm the login banner's paste field for the plain "Paste code here" prompt ([#615](https://github.com/owine/claude-terminal-home-assistant/issues/615))
- accept Claude Code's short sign-in link in the login helper ([#614](https://github.com/owine/claude-terminal-home-assistant/issues/614))

### 📦 Dependencies

- update dependency claude-code to v2.1.331 ([#609](https://github.com/owine/claude-terminal-home-assistant/issues/609), [#612](https://github.com/owine/claude-terminal-home-assistant/issues/612))
- update dependency eslint to v10.16.0 ([#610](https://github.com/owine/claude-terminal-home-assistant/issues/610))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.331 ¹ |
| ha-mcp | 9.3.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.106.0 |
| Home Assistant CLI | 6.0.0 |
| uv | 0.13.10 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.5.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.5.0...v3.5.1) (2026-11-30)

**1 dependency update**

### 📦 Dependencies

- update all non-major dependencies ([#606](https://github.com/owine/claude-terminal-home-assistant/issues/606))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.326 ¹ |
| ha-mcp | 9.3.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.106.0 |
| Home Assistant CLI | 6.0.0 |
| uv | 0.13.10 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.5.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.4.1...v3.5.0) (2026-11-29)

**1 feature**

### ✨ Features

- preview images, audio, video and archives in the Files sidebar ([#605](https://github.com/owine/claude-terminal-home-assistant/issues/605))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.326 ¹ |
| ha-mcp | 9.2.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.105.0 |
| Home Assistant CLI | 6.0.0 |
| uv | 0.13.10 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.4.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.4.0...v3.4.1) (2026-11-28)

**1 bug fix · 2 dependency updates**

### 🐛 Bug Fixes

- stop logging a proxy error line per starting-page reload ([#599](https://github.com/owine/claude-terminal-home-assistant/issues/599))

### 📦 Dependencies

- update ghcr.io/home-assistant/base:3.24 docker digest to 5021aac ([#600](https://github.com/owine/claude-terminal-home-assistant/issues/600))
- update all non-major dependencies ([#602](https://github.com/owine/claude-terminal-home-assistant/issues/602))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.326 ¹ |
| ha-mcp | 9.2.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.105.0 |
| Home Assistant CLI | 6.0.0 |
| uv | 0.13.10 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.4.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.3.0...v3.4.0) (2026-11-25)

**1 feature · 7 bug fixes · 8 dependency updates**

### ✨ Features

- a ⇧↵ key in the key row adds a new line to Claude's prompt on phones, and a quick second tap on ^C is held so a double tap no longer quits Claude ([#587](https://github.com/owine/claude-terminal-home-assistant/issues/587))

### 🐛 Bug Fixes

- the terminal reconnects by itself after a laptop sleeps, the network drops, or Home Assistant or the app restarts, instead of stopping at "Press ⏎ to Reconnect" ([#595](https://github.com/owine/claude-terminal-home-assistant/issues/595))
- while the app is still starting (installing packages, say), the terminal shows "Starting the terminal…" instead of a 502, and points to the Log tab if it takes more than five minutes ([#594](https://github.com/owine/claude-terminal-home-assistant/issues/594))
- a login link cut short on screen is no longer posted as a notification ([#592](https://github.com/owine/claude-terminal-home-assistant/issues/592))
- voice and paste-bar text is typed as one line and can no longer press Enter, Tab or Escape by itself; you review it and press Enter ([#589](https://github.com/owine/claude-terminal-home-assistant/issues/589))
- running /login while already logged in (to renew or switch account) now posts the login link as a notification too ([#593](https://github.com/owine/claude-terminal-home-assistant/issues/593))
- a Python package installed in the persistent venv can no longer replace the app's own programs, such as a pip package that ships its own `node` ([#591](https://github.com/owine/claude-terminal-home-assistant/issues/591))
- with persistent_pip_packages set, an offline start no longer waits minutes on pip ([#590](https://github.com/owine/claude-terminal-home-assistant/issues/590))

### 📦 Dependencies

- update python3 apk package to v3.14.10-r2 ([#585](https://github.com/owine/claude-terminal-home-assistant/issues/585))
- update dependency claude-code to v2.1.325 ([#584](https://github.com/owine/claude-terminal-home-assistant/issues/584))
- update dependency home-assistant/cli to v6 ([#580](https://github.com/owine/claude-terminal-home-assistant/issues/580))
- update all non-major dependencies ([#567](https://github.com/owine/claude-terminal-home-assistant/issues/567), [#578](https://github.com/owine/claude-terminal-home-assistant/issues/578))
- update py3-pip apk package to v26.1.2-r1 ([#575](https://github.com/owine/claude-terminal-home-assistant/issues/575))
- update dependency eslint to v10.15.0 ([#572](https://github.com/owine/claude-terminal-home-assistant/issues/572))
- update vim apk package to v9.2.1352-r0 ([#560](https://github.com/owine/claude-terminal-home-assistant/issues/560), [#561](https://github.com/owine/claude-terminal-home-assistant/issues/561), [#568](https://github.com/owine/claude-terminal-home-assistant/issues/568))
- update nodejs apk package to v24.22.3-r0 ([#558](https://github.com/owine/claude-terminal-home-assistant/issues/558))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.325 ¹ |
| ha-mcp | 9.2.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.3 |
| GitHub CLI | 2.105.0 |
| Home Assistant CLI | 6.0.0 |
| uv | 0.13.9 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.3.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.2.1...v3.3.0) (2026-11-11)

**1 feature · 3 dependency updates**

### ✨ Features

- copy a previewed file's contents from the Files sidebar ([#548](https://github.com/owine/claude-terminal-home-assistant/issues/548))

### 📦 Dependencies

- update dependency ha-mcp to v9.1.2 ([#553](https://github.com/owine/claude-terminal-home-assistant/issues/553), [#555](https://github.com/owine/claude-terminal-home-assistant/issues/555))
- update git apk package to v2.54.1-r0 ([#554](https://github.com/owine/claude-terminal-home-assistant/issues/554))
- update vim apk package to v9.2.1310-r0 ([#550](https://github.com/owine/claude-terminal-home-assistant/issues/550))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.311 ¹ |
| ha-mcp | 9.1.2 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.1 |
| GitHub CLI | 2.103.3 |
| Home Assistant CLI | 5.6.0 |
| uv | 0.13.7 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.2.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.2.0...v3.2.1) (2026-11-06)

**2 bug fixes**

### 🔒 Security

This release fixes two more issues from the same review as 3.1.1, both reachable through the normal terminal (ingress included) and independent of whether port 7680 is published.

- **A process on the terminal, or a copied file name, could make your next paste run a command.** Text placed on your clipboard — by an `OSC 52` write from any program on the terminal (or a host at the far end of an ssh session), or by the Files sidebar's "Copy path" on a file another app wrote into `/config` — could carry an escape sequence that breaks out of bracketed paste. The wrapper now strips control characters (everything below a space except tab and newline) from everything it places on the clipboard (#542).
- **Another app could plant the terminal's Claude login.** After you ran `/logout`, a login written by a different add-on or Samba user into a legacy location under `/config` was copied in on the next start, so the terminal could come up signed in to someone else's account. Credential migration is now a one-time step that closes permanently after the first start and never runs again (#543).

### 🐛 Bug Fixes

- close the legacy-auth migration window after the first boot ([#543](https://github.com/owine/claude-terminal-home-assistant/issues/543))
- strip control bytes from clipboard writes to stop paste injection ([#542](https://github.com/owine/claude-terminal-home-assistant/issues/542))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.311 ¹ |
| ha-mcp | 9.1.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.1 |
| GitHub CLI | 2.103.3 |
| Home Assistant CLI | 5.6.0 |
| uv | 0.13.7 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.2.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.1.1...v3.2.0) (2026-11-06)

**1 feature · 1 bug fix**

### 🔒 Lock a published port to your reverse proxy

**Using port 7680 behind your own reverse proxy?** Since 3.1.1, an *unpublished* port admits only Home Assistant ingress. A *published* one still admits anyone who can reach it, whatever login your proxy adds: devices on your LAN, and every other app on the machine.

The new **Reverse proxy token** option (`proxy_token`) closes that gap:

1. Set it to a random value, for example `openssl rand -hex 32`.
2. Have your proxy send it in an `X-Claude-Terminal-Token` header.

Every connection except ingress must then carry it; anything else gets `403`. A reverse proxy running as another app can use the token instead of publishing the port. The token is never logged, and it isn't passed to the terminal or Claude.

Setup for Traefik, nginx and Caddy is in the docs under **Locking the Port to Your Reverse Proxy**. The option is empty by default, so nothing changes until you set it.

### ✨ Features

- add proxy_token to lock port 7680 to your reverse proxy ([#539](https://github.com/owine/claude-terminal-home-assistant/issues/539))

### 🐛 Bug Fixes

- read the port with bashio::app.port, not the deprecated alias ([#538](https://github.com/owine/claude-terminal-home-assistant/issues/538))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.311 ¹ |
| ha-mcp | 9.1.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.1 |
| GitHub CLI | 2.103.3 |
| Home Assistant CLI | 5.6.0 |
| uv | 0.13.7 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.1.1](https://github.com/owine/claude-terminal-home-assistant/compare/v3.1.0...v3.1.1) (2026-11-06)

**5 bug fixes · 1 dependency update**

### 🔒 Security

This release fixes four issues found in a security review. **Please update soon**, especially if you leave port 7680 blank in the Network tab, which is the default.

- **Other apps could open the terminal.** With port 7680 unpublished, the web terminal was still reachable from every other app on Home Assistant's internal network. A client that sent no `Origin` header could open the root terminal and use the Files API. While 7680 is unpublished, the app now accepts only Home Assistant's ingress proxy and its own loopback (#530).
- **A file placed in `/config` could run as root at startup.** Startup now runs from `/`, and `persist-install` runs Python isolated from the current directory (#531).
- **`persistent_pip_packages` entries were matched as file names in `/config`**, so a planted file could change what pip installed. They are now passed exactly as written (#532).
- **Programs in the terminal could read your last copied text through tmux**, as could a host at the far end of an ssh session. tmux now refuses clipboard reads. Copying out of the terminal still works (#533).
- The image no longer ships `tempio`, an unused binary from the Home Assistant base image that security scanners flagged (#536).

### ⚠️ Behaviour change

If a reverse proxy that runs as another Home Assistant app, such as Nginx Proxy Manager, reaches this app over the internal network, **publish port 7680** in the app's Network tab. Otherwise the proxy gets `403`, and the app log shows `Refused request from "172.30.33.x"`. Opening the terminal from the sidebar (ingress) is not affected.

### 🐛 Bug Fixes

- register ha-mcp in the user scope, so every session loads it ([#537](https://github.com/owine/claude-terminal-home-assistant/issues/537))
- run boot from / and isolate persist-install's python3 ([#531](https://github.com/owine/claude-terminal-home-assistant/issues/531))
- stop tmux answering OSC 52 clipboard reads ([#533](https://github.com/owine/claude-terminal-home-assistant/issues/533))
- pass persistent_pip_packages to persist-install verbatim ([#532](https://github.com/owine/claude-terminal-home-assistant/issues/532))
- **wrapper:** admit only ingress and loopback while 7680 is unpublished ([#530](https://github.com/owine/claude-terminal-home-assistant/issues/530))

### 📦 Dependencies

- update ghcr.io/home-assistant/base:3.24 docker digest to 5842248 ([#534](https://github.com/owine/claude-terminal-home-assistant/issues/534))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.311 ¹ |
| ha-mcp | 9.1.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.1 |
| GitHub CLI | 2.103.3 |
| Home Assistant CLI | 5.6.0 |
| uv | 0.13.7 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.1.0](https://github.com/owine/claude-terminal-home-assistant/compare/v3.0.0...v3.1.0) (2026-11-04)

**1 feature · 3 dependency updates**

### ✨ Features

- show Claude Code's scratchpad in the Files sidebar ([#522](https://github.com/owine/claude-terminal-home-assistant/issues/522))

### 📦 Dependencies

- update all non-major dependencies ([#526](https://github.com/owine/claude-terminal-home-assistant/issues/526))
- update dependency globals to v17.14.0 ([#524](https://github.com/owine/claude-terminal-home-assistant/issues/524))
- update dependency claude-code to v2.1.311 ([#518](https://github.com/owine/claude-terminal-home-assistant/issues/518), [#521](https://github.com/owine/claude-terminal-home-assistant/issues/521))

<!-- bundled-versions -->
### Bundled versions

| Component | Version |
|---|---|
| Claude Code | 2.1.311 ¹ |
| ha-mcp | 9.1.0 |
| ttyd | 1.7.7 |
| tmux | 3.7c |
| Node.js | 24.22.1 |
| GitHub CLI | 2.103.3 |
| Home Assistant CLI | 5.6.0 |
| uv | 0.13.7 |

¹ Claude Code updates itself on a running install; this is the version the image starts with.

## [3.0.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.12.0...v3.0.0) (2026-10-30)

**1 breaking change · 2 features · 3 bug fixes · 5 dependency updates**

### 💥 Breaking Changes

- keep Claude out of secrets.yaml, .storage and databases by default ([#500](https://github.com/owine/claude-terminal-home-assistant/issues/500))

> **Upgrading:** Claude can no longer read or edit `/config/secrets.yaml`, `/config/.storage` or the databases at the top of `/config`. To restore access, set `secrets_yaml_access`, `storage_access` or `database_access` to `read_only` or `full` in the Configuration tab. This holds even with `dangerously_skip_permissions` on.
>
> Packages installed with `persist-install` are now reinstalled through apk at every start, complete with their dependencies. On the first start after upgrading, packages installed the old way are migrated automatically. Check the app log for any it couldn't match.

### ✨ Features

- add a Shift+Tab key button for switching Claude's mode on phones ([#498](https://github.com/owine/claude-terminal-home-assistant/issues/498))
- Shift+Enter inserts a newline in Claude's prompt ([#495](https://github.com/owine/claude-terminal-home-assistant/issues/495))

### 🐛 Bug Fixes

- start ha-mcp without its PyPI update checks so it connects at boot ([#509](https://github.com/owine/claude-terminal-home-assistant/issues/509))
- persist packages as a recorded list replayed through apk ([#501](https://github.com/owine/claude-terminal-home-assistant/issues/501))
- refresh the shipped Claude commands and skill on every start ([#497](https://github.com/owine/claude-terminal-home-assistant/issues/497))

### 📦 Dependencies

- update all non-major dependencies ([#505](https://github.com/owine/claude-terminal-home-assistant/issues/505))
- update dependency ha-mcp to v9 ([#507](https://github.com/owine/claude-terminal-home-assistant/issues/507))
- update ghcr.io/home-assistant/base:3.24 docker digest to 8800161 ([#502](https://github.com/owine/claude-terminal-home-assistant/issues/502))
- update dependency eslint to v10.14.0 ([#506](https://github.com/owine/claude-terminal-home-assistant/issues/506))
- update nodejs apk package to v24.22.1-r1 ([#494](https://github.com/owine/claude-terminal-home-assistant/issues/494))

## [2.12.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.11.2...v2.12.0) (2026-10-28)

**1 feature · 4 bug fixes · 8 dependency updates**

### ✨ Features

- label every option in the Configuration tab ([#489](https://github.com/owine/claude-terminal-home-assistant/issues/489))

### 🐛 Bug Fixes

- stream uploads through ingress so files over 16 MiB arrive ([#487](https://github.com/owine/claude-terminal-home-assistant/issues/487))
- map app configs with all_app_configs, at /addon_configs ([#488](https://github.com/owine/claude-terminal-home-assistant/issues/488))
- update body-parser to v2.4.0 [security] ([#468](https://github.com/owine/claude-terminal-home-assistant/issues/468))
- update dependency multer to v2.5.0 [security] ([#463](https://github.com/owine/claude-terminal-home-assistant/issues/463))

### 📦 Dependencies

- update python3 apk package to v3.14.10-r1 ([#486](https://github.com/owine/claude-terminal-home-assistant/issues/486))
- update dependency cli/cli to v2.103.2 ([#480](https://github.com/owine/claude-terminal-home-assistant/issues/480), [#484](https://github.com/owine/claude-terminal-home-assistant/issues/484))
- update ghcr.io/home-assistant/base:3.24 docker digest to 89f3a85 ([#473](https://github.com/owine/claude-terminal-home-assistant/issues/473), [#482](https://github.com/owine/claude-terminal-home-assistant/issues/482))
- update all non-major dependencies ([#476](https://github.com/owine/claude-terminal-home-assistant/issues/476))
- update curl apk package to v8.23.0-r0 ([#471](https://github.com/owine/claude-terminal-home-assistant/issues/471))
- update nodejs apk package to v24.22.1-r0 ([#462](https://github.com/owine/claude-terminal-home-assistant/issues/462))
- update nano apk package to v9.3-r0 ([#461](https://github.com/owine/claude-terminal-home-assistant/issues/461))
- update dependency claude-code to v2.1.306 ([#455](https://github.com/owine/claude-terminal-home-assistant/issues/455))

## [2.11.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.11.1...v2.11.2) (2026-10-20)


### Bug Fixes

* **files:** paste files in the Files sidebar as a sidebar upload ([#456](https://github.com/owine/claude-terminal-home-assistant/issues/456)) ([073294b](https://github.com/owine/claude-terminal-home-assistant/commit/073294b01c2cf0098bfe0f107c1b852033826dd5))
* **files:** store upload names in NFC and treat a look-alike name as taken ([#452](https://github.com/owine/claude-terminal-home-assistant/issues/452)) ([2223431](https://github.com/owine/claude-terminal-home-assistant/commit/2223431e0b262fc5f2483e6af8c9f31aa5dc1a29))


### Dependencies

* update dependency claude-code to v2.1.304 ([#455](https://github.com/owine/claude-terminal-home-assistant/issues/455)) ([d9389c7](https://github.com/owine/claude-terminal-home-assistant/commit/d9389c77391e3bf6c66571b1b17f4496fe6fc792))

## [2.11.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.11.0...v2.11.1) (2026-10-19)


### Bug Fixes

* rebuild the image's Alpine packages on every release ([#449](https://github.com/owine/claude-terminal-home-assistant/issues/449)) ([6c19fcc](https://github.com/owine/claude-terminal-home-assistant/commit/6c19fcc98347afcfb182a426bd1ee1694b138957))

## [2.11.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.10.2...v2.11.0) (2026-10-19)


### Features

* add a Files sidebar for browsing /config ([#419](https://github.com/owine/claude-terminal-home-assistant/issues/419)) ([dd9f644](https://github.com/owine/claude-terminal-home-assistant/commit/dd9f6445791d841a68881413c7c6906f3abcf676))
* add init_commands option to run commands at startup ([#414](https://github.com/owine/claude-terminal-home-assistant/issues/414)) ([4cd58e6](https://github.com/owine/claude-terminal-home-assistant/commit/4cd58e6a70151b55502a385f243a407c6ae128d6))
* download files and folders from the Files sidebar ([#422](https://github.com/owine/claude-terminal-home-assistant/issues/422)) ([3bdd065](https://github.com/owine/claude-terminal-home-assistant/commit/3bdd06549dc392fb038a105fa6b532fa0cdf8768))
* post Claude's login link as a Home Assistant notification ([#416](https://github.com/owine/claude-terminal-home-assistant/issues/416)) ([63c4877](https://github.com/owine/claude-terminal-home-assistant/commit/63c48771b8887186d8210e701442073c09206acb))
* show the add-on version in the panel header and /health ([#418](https://github.com/owine/claude-terminal-home-assistant/issues/418)) ([deccac0](https://github.com/owine/claude-terminal-home-assistant/commit/deccac02be0372ec699056906b834da1c64fbd24))
* upload any file from the terminal's paperclip, paste and drop ([#429](https://github.com/owine/claude-terminal-home-assistant/issues/429)) ([bde95c5](https://github.com/owine/claude-terminal-home-assistant/commit/bde95c582c46dd2f649024b98327c72e32a87fb6))
* upload files into /config from the Files sidebar ([#428](https://github.com/owine/claude-terminal-home-assistant/issues/428)) ([1b3acb0](https://github.com/owine/claude-terminal-home-assistant/commit/1b3acb0f7e1542aac33fb0dabe13c86c85dd51de))


### Bug Fixes

* **a11y:** make the Files sidebar's tabs a complete tab set ([#438](https://github.com/owine/claude-terminal-home-assistant/issues/438)) ([55e62f8](https://github.com/owine/claude-terminal-home-assistant/commit/55e62f8b4524b20772c69e42758c84b82b2cdadb))
* **a11y:** stop presenting the Files sidebar's rows as a tree ([#423](https://github.com/owine/claude-terminal-home-assistant/issues/423)) ([d67bfb6](https://github.com/owine/claude-terminal-home-assistant/commit/d67bfb6db501f5ce0fe8dadced9dcc9c2e866e71))
* cap the log lines a cross-site page can cause ([#436](https://github.com/owine/claude-terminal-home-assistant/issues/436)) ([ec37c64](https://github.com/owine/claude-terminal-home-assistant/commit/ec37c648542159a528230da2ef4882e30aa0ff75))
* **files:** judge names correctly, keep track of every upload part, and report unreadable names ([#444](https://github.com/owine/claude-terminal-home-assistant/issues/444)) ([c92a53d](https://github.com/owine/claude-terminal-home-assistant/commit/c92a53d38b5d2e51a0e191108c0dd614197b0129))
* **files:** sidebar question focus and badge, mid-upload collisions, per-route 429, and listing robustness ([#447](https://github.com/owine/claude-terminal-home-assistant/issues/447)) ([dc07ab5](https://github.com/owine/claude-terminal-home-assistant/commit/dc07ab51064ee1986f973260b05f143b9d89f533))
* fit the terminal to its frame on first load ([#420](https://github.com/owine/claude-terminal-home-assistant/issues/420)) ([940d8b9](https://github.com/owine/claude-terminal-home-assistant/commit/940d8b94c2345f0d276b15b36039732720ed75e8))
* keep all files when a retention period is too large to count ([#437](https://github.com/owine/claude-terminal-home-assistant/issues/437)) ([60ed198](https://github.com/owine/claude-terminal-home-assistant/commit/60ed19824c542bbb208560f6bee5fbc3eaecad30))
* keep the terminal above the on-screen keyboard inside Home Assistant ([#434](https://github.com/owine/claude-terminal-home-assistant/issues/434)) ([9f91388](https://github.com/owine/claude-terminal-home-assistant/commit/9f91388e3f2b3e43e8c9c0c16cbc090f85a4f12b))
* let the upload button take a second image without a reload ([#417](https://github.com/owine/claude-terminal-home-assistant/issues/417)) ([023e6cd](https://github.com/owine/claude-terminal-home-assistant/commit/023e6cd02af36c7bd84a5200051fe1ff22abebda))
* login-link re-posting and polling, session picker terminal state, init_commands hint ([#445](https://github.com/owine/claude-terminal-home-assistant/issues/445)) ([4061417](https://github.com/owine/claude-terminal-home-assistant/commit/4061417ce60a69f503ec1da5fc2f616cc9bac1de))
* only sweep an upload inbox the add-on created ([#443](https://github.com/owine/claude-terminal-home-assistant/issues/443)) ([6a213a5](https://github.com/owine/claude-terminal-home-assistant/commit/6a213a5acbbb3578779f8f55d4d88709204bddee))
* **pwa:** only delete this add-on's own caches when the worker updates ([#424](https://github.com/owine/claude-terminal-home-assistant/issues/424)) ([5d843df](https://github.com/owine/claude-terminal-home-assistant/commit/5d843df2ea067af0e46130994099ab4eccf9649e))
* reset the terminal before the session picker draws its menu ([#413](https://github.com/owine/claude-terminal-home-assistant/issues/413)) ([1a44576](https://github.com/owine/claude-terminal-home-assistant/commit/1a4457671f9b083bc6d1a893c1119d0f01b65923))
* show that an upload question waits while the Files sidebar is hidden ([#440](https://github.com/owine/claude-terminal-home-assistant/issues/440)) ([754a580](https://github.com/owine/claude-terminal-home-assistant/commit/754a580f49e18b8f3c7fc85d879710caf38ea876))
* **wrapper:** pre-1970 zip crash, refused-upload bodies, log forging, and guard hardening ([#446](https://github.com/owine/claude-terminal-home-assistant/issues/446)) ([f01d590](https://github.com/owine/claude-terminal-home-assistant/commit/f01d590bd296f8894c90aa26ed15cb0513ea07d4))


### Dependencies

* bump vim and yq-go apk pins dropped from Alpine 3.24 ([#421](https://github.com/owine/claude-terminal-home-assistant/issues/421)) ([266b3ec](https://github.com/owine/claude-terminal-home-assistant/commit/266b3ecd87f3d6a80cc0a98b8786572e54e6953a))
* update all non-major dependencies ([#431](https://github.com/owine/claude-terminal-home-assistant/issues/431)) ([b75e785](https://github.com/owine/claude-terminal-home-assistant/commit/b75e7859bdb0acf1cdb8929f2aacfdda8db5cc9e))
* update dependency eslint to v10.13.0 ([#439](https://github.com/owine/claude-terminal-home-assistant/issues/439)) ([a026779](https://github.com/owine/claude-terminal-home-assistant/commit/a026779d8ac68e100950045ebd27c597896eaa13))
* update vim apk package to v9.2.1178-r0 ([#411](https://github.com/owine/claude-terminal-home-assistant/issues/411)) ([a7335e2](https://github.com/owine/claude-terminal-home-assistant/commit/a7335e2a950ff2297cf8dbafe0902b28fd57bff3))


### Performance Improvements

* leave caches and the Claude binary out of HA backups ([#415](https://github.com/owine/claude-terminal-home-assistant/issues/415)) ([6182f8b](https://github.com/owine/claude-terminal-home-assistant/commit/6182f8bd68825b1c31ee0d6086022e6f24945687))

## [2.10.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.10.1...v2.10.2) (2026-10-13)


### Dependencies

* update dependency express to v5.3.0 ([#407](https://github.com/owine/claude-terminal-home-assistant/issues/407)) ([0762630](https://github.com/owine/claude-terminal-home-assistant/commit/0762630727c2349c19fad5111ccbaca2ecbf193f))
* update ghcr.io/home-assistant/base:3.24 docker digest to 8fde417 ([#402](https://github.com/owine/claude-terminal-home-assistant/issues/402)) ([4bcdfcc](https://github.com/owine/claude-terminal-home-assistant/commit/4bcdfcc20bbb546cfa7f9b9e6e14e8b110fb7bdd))

## [2.10.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.10.0...v2.10.1) (2026-10-05)


### Dependencies

* update dependency eslint to v10.12.0 ([#399](https://github.com/owine/claude-terminal-home-assistant/issues/399)) ([f3f4085](https://github.com/owine/claude-terminal-home-assistant/commit/f3f4085eaab5ebee5cf4f1ac61c2a4aaa5fbdb72))
* update python3 apk package to v3.14.8-r0 ([#389](https://github.com/owine/claude-terminal-home-assistant/issues/389)) ([fa610de](https://github.com/owine/claude-terminal-home-assistant/commit/fa610de00d703f2dd97c3b7f47d28cc520451123))

## [2.10.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.9.1...v2.10.0) (2026-09-29)


### Features

* serve the UI before slow startup steps, and prune old uploads ([#380](https://github.com/owine/claude-terminal-home-assistant/issues/380)) ([d685687](https://github.com/owine/claude-terminal-home-assistant/commit/d685687bcc63ac0827c76b6b1938f7523dd710c7))


### Bug Fixes

* keep the wrapper alive — crash-proof proxy errors and restart on exit ([#372](https://github.com/owine/claude-terminal-home-assistant/issues/372)) ([bd88360](https://github.com/owine/claude-terminal-home-assistant/commit/bd883605e4c4bb1c8eaa7ca0ba08ec612704f04a))
* keep users' tmux settings across restarts via ~/.tmux.local.conf ([#381](https://github.com/owine/claude-terminal-home-assistant/issues/381)) ([1175851](https://github.com/owine/claude-terminal-home-assistant/commit/1175851aea8e800166edfaa21bf8461a76be5f33))
* make persist-install report failed installs ([#378](https://github.com/owine/claude-terminal-home-assistant/issues/378)) ([a2e0991](https://github.com/owine/claude-terminal-home-assistant/commit/a2e0991769b894403d37d8a6282958a4f8cc788a))
* migrate legacy credentials to where Claude Code reads them ([#377](https://github.com/owine/claude-terminal-home-assistant/issues/377)) ([8910b09](https://github.com/owine/claude-terminal-home-assistant/commit/8910b09796973ddfcf4bd49eb447a9c6db36a62c))
* refuse cross-origin WebSocket upgrades and bind ttyd to loopback ([#371](https://github.com/owine/claude-terminal-home-assistant/issues/371)) ([8ed192d](https://github.com/owine/claude-terminal-home-assistant/commit/8ed192d3dc1789a97ce5f9d3ef13862ec70238be))
* run every health check even after one fails ([#374](https://github.com/owine/claude-terminal-home-assistant/issues/374)) ([12316e4](https://github.com/owine/claude-terminal-home-assistant/commit/12316e4a8b470f774b9d8247db51e774c427ecdf))
* unique upload names, offline page for the start URL, quote-aware custom command ([#379](https://github.com/owine/claude-terminal-home-assistant/issues/379)) ([e696dc3](https://github.com/owine/claude-terminal-home-assistant/commit/e696dc39a526e7372c5c5d9754f683a00bba5dad))

## [2.9.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.9.0...v2.9.1) (2026-09-22)


### Dependencies

* update dependency eslint to v10.11.0 ([#367](https://github.com/owine/claude-terminal-home-assistant/issues/367)) ([9264446](https://github.com/owine/claude-terminal-home-assistant/commit/92644462fc7665f80423acb0b3768682d226c4c1))

## [2.9.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.5...v2.9.0) (2026-09-14)


### Features

* add a claude_code_oauth_token option for non-interactive auth ([e1c4415](https://github.com/owine/claude-terminal-home-assistant/commit/e1c441566e5a44e34978ed07947ddfdd7926db3d))
* add a working_directory option ([e644cf5](https://github.com/owine/claude-terminal-home-assistant/commit/e644cf51a2c84b751c661aceb04f394c90a5df14))
* expose the health check as a claude-doctor command ([cc0d74e](https://github.com/owine/claude-terminal-home-assistant/commit/cc0d74e7b7ffbc10dbad66b9d5416a8175f6a9bc))
* mount the shared folder at /share ([8015c3a](https://github.com/owine/claude-terminal-home-assistant/commit/8015c3a271117c936144e87468f19ad9bd820761))
* persist libexec helpers so `docker compose` survives a restart ([2ea570a](https://github.com/owine/claude-terminal-home-assistant/commit/2ea570a9835630cc1842a54399d1b60989cfce71))


### Bug Fixes

* bump the PWA cache version for the changed shell ([67672df](https://github.com/owine/claude-terminal-home-assistant/commit/67672dff7284585090ca77e894bb99f2126d9599))
* do not publish the unauthenticated web UI port by default ([6a36999](https://github.com/owine/claude-terminal-home-assistant/commit/6a3699926a745f04037ef4fff03f8e70f399e155))
* migrate legacy auth files once, and actually copy them ([9c605aa](https://github.com/owine/claude-terminal-home-assistant/commit/9c605aa953bd94f6596f8d985339c3f6456ac06c))
* normalize both sides of the origin comparison ([9d9b9d8](https://github.com/owine/claude-terminal-home-assistant/commit/9d9b9d8413922e3aa7f9646f3d5b9f41c4b86339))
* persist packages that apk lists with relative paths ([a329540](https://github.com/owine/claude-terminal-home-assistant/commit/a329540b5381de9390b1d1062bc02f76e7153422))
* prune superseded Claude Code binaries from persistent storage ([7e4c518](https://github.com/owine/claude-terminal-home-assistant/commit/7e4c5187f4727eb5c821fe2377b56d7815ea9cad))
* return 400 for a rejected upload, and cover the wrapper's guards ([40f6926](https://github.com/owine/claude-terminal-home-assistant/commit/40f69266805a02e239f7190891942119ef0bac82))
* stop persisting SUPERVISOR_TOKEN into /data ([6ee2169](https://github.com/owine/claude-terminal-home-assistant/commit/6ee21699ef3046091983938dd5d2fe3a8d918aef))
* verify the Home Assistant CLI download executes ([bcffa29](https://github.com/owine/claude-terminal-home-assistant/commit/bcffa29624d6fb841663c580787e203f84b6198c))


### Dependencies

* update all non-major dependencies ([#352](https://github.com/owine/claude-terminal-home-assistant/issues/352)) ([d6c1f13](https://github.com/owine/claude-terminal-home-assistant/commit/d6c1f133b6bd02b2160701ec7e8c64e40fbe74ec))
* update dependency alpine_3_24/vim to v9.2.1091-r0 ([#346](https://github.com/owine/claude-terminal-home-assistant/issues/346)) ([b34089d](https://github.com/owine/claude-terminal-home-assistant/commit/b34089d90346cd3973843fcceca4b8b26d9ca268))

## [2.8.5](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.4...v2.8.5) (2026-09-08)


### Dependencies

* update all non-major dependencies ([#340](https://github.com/owine/claude-terminal-home-assistant/issues/340)) ([e4a4a95](https://github.com/owine/claude-terminal-home-assistant/commit/e4a4a9507eddf21257998777aa067951f45d3973))
* update all non-major dependencies ([#344](https://github.com/owine/claude-terminal-home-assistant/issues/344)) ([134d671](https://github.com/owine/claude-terminal-home-assistant/commit/134d6714a01004d269af383dee048b81bb3efe11))
* update dependency alpine_3_24/curl to v8.22.0-r0 ([#336](https://github.com/owine/claude-terminal-home-assistant/issues/336)) ([ebaed89](https://github.com/owine/claude-terminal-home-assistant/commit/ebaed89315f8986c8a4b7bc1f591bd7307c43bb6))
* update dependency alpine_3_24/jq to v1.8.2-r0 ([#334](https://github.com/owine/claude-terminal-home-assistant/issues/334)) ([1fa2587](https://github.com/owine/claude-terminal-home-assistant/commit/1fa2587d00a7a6ad203ce53e530d9eda7c8a11b3))
* update dependency alpine_3_24/yq-go to v4.53.3-r1 ([#337](https://github.com/owine/claude-terminal-home-assistant/issues/337)) ([6fb5e85](https://github.com/owine/claude-terminal-home-assistant/commit/6fb5e8528445f112a91acf26a08bae250529cc90))
* update dependency eslint to v10.10.0 ([#342](https://github.com/owine/claude-terminal-home-assistant/issues/342)) ([c85c73d](https://github.com/owine/claude-terminal-home-assistant/commit/c85c73d93f0b79c20e6422ba6e435f393a1c7330))

## [2.8.4](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.3...v2.8.4) (2026-08-31)


### Bug Fixes

* warn on missing AVX and stop a wedged claude blocking startup ([#325](https://github.com/owine/claude-terminal-home-assistant/issues/325)) ([bffa3ca](https://github.com/owine/claude-terminal-home-assistant/commit/bffa3ca62d0c3b2acb3537ac018ceece9ccb260a))


### Dependencies

* update all non-major dependencies ([#328](https://github.com/owine/claude-terminal-home-assistant/issues/328)) ([7180dfb](https://github.com/owine/claude-terminal-home-assistant/commit/7180dfb233dccefcbccba12bc523cc271eb7649f))
* update all non-major dependencies ([#332](https://github.com/owine/claude-terminal-home-assistant/issues/332)) ([14c5e56](https://github.com/owine/claude-terminal-home-assistant/commit/14c5e5649646f9b450d50464f16361e03b2d8f04))
* update dependency alpine_3_24/vim to v9.2.1011-r0 ([#322](https://github.com/owine/claude-terminal-home-assistant/issues/322)) ([eb38407](https://github.com/owine/claude-terminal-home-assistant/commit/eb3840728af625a686f17e3a363f44ecd1e6bc14))
* update dependency alpine_3_24/vim to v9.2.1014-r0 ([#324](https://github.com/owine/claude-terminal-home-assistant/issues/324)) ([b022b49](https://github.com/owine/claude-terminal-home-assistant/commit/b022b49e6837146974d1707c288c1d661da3bcda))
* update dependency home-assistant/cli to v5.4.0 ([#330](https://github.com/owine/claude-terminal-home-assistant/issues/330)) ([c0d6b5e](https://github.com/owine/claude-terminal-home-assistant/commit/c0d6b5ebc8750f62afea22f982e32106df2ead53))
* update ha-mcp to v8.4.0 ([#331](https://github.com/owine/claude-terminal-home-assistant/issues/331)) ([5574c11](https://github.com/owine/claude-terminal-home-assistant/commit/5574c11445eb1b3c1b1f2721fba48e33bf1de283))

## [2.8.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.2...v2.8.3) (2026-08-25)


### Dependencies

* update all non-major dependencies ([#318](https://github.com/owine/claude-terminal-home-assistant/issues/318)) ([bfc8d1e](https://github.com/owine/claude-terminal-home-assistant/commit/bfc8d1e9ffc17310d55e5b4bad7a54405ccba05a))
* update all non-major dependencies ([#320](https://github.com/owine/claude-terminal-home-assistant/issues/320)) ([6d90a5c](https://github.com/owine/claude-terminal-home-assistant/commit/6d90a5c010da1fd34bf1a0619d445eed60b28b31))

## [2.8.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.1...v2.8.2) (2026-08-19)


### Dependencies

* update dependency claude-code to v2.1.227 ([#313](https://github.com/owine/claude-terminal-home-assistant/issues/313)) ([bf30492](https://github.com/owine/claude-terminal-home-assistant/commit/bf30492895ec2a79f55c3138958d36f27b9234d4))
* update ghcr.io/home-assistant/base:3.24 docker digest to 93ef607 ([#312](https://github.com/owine/claude-terminal-home-assistant/issues/312)) ([ca4bc6a](https://github.com/owine/claude-terminal-home-assistant/commit/ca4bc6aa7b67e38430d3a11c905cf74f4ee2ee69))

## [2.8.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.8.0...v2.8.1) (2026-08-17)


### Dependencies

* update all non-major dependencies ([#305](https://github.com/owine/claude-terminal-home-assistant/issues/305)) ([e16bdfc](https://github.com/owine/claude-terminal-home-assistant/commit/e16bdfc1c557370e2474d5e137d12067670397e5))
* update all non-major dependencies ([#307](https://github.com/owine/claude-terminal-home-assistant/issues/307)) ([ab09a12](https://github.com/owine/claude-terminal-home-assistant/commit/ab09a1257c04bac5dca153eaee04a79fc51670f5))
* update dependency alpine_3_24/python3 to v3.14.7-r1 ([#302](https://github.com/owine/claude-terminal-home-assistant/issues/302)) ([b1ad23c](https://github.com/owine/claude-terminal-home-assistant/commit/b1ad23cb0455efc1af4e063ffcc113af80208fec))
* update dependency alpine_3_24/tmux to v3.7c-r0 ([#308](https://github.com/owine/claude-terminal-home-assistant/issues/308)) ([0a4e371](https://github.com/owine/claude-terminal-home-assistant/commit/0a4e3716b08587a4089645088b39e584d0191323))
* update dependency eslint to v10.8.1 ([#299](https://github.com/owine/claude-terminal-home-assistant/issues/299)) ([cd94e13](https://github.com/owine/claude-terminal-home-assistant/commit/cd94e13978287527210b2f159e84e7aa2be639be))

## [2.8.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.7.4...v2.8.0) (2026-08-10)


### Features

* update dependency ha-mcp to v8 ([#293](https://github.com/owine/claude-terminal-home-assistant/issues/293)) ([4110ff3](https://github.com/owine/claude-terminal-home-assistant/commit/4110ff3511e52a7795c8a3d079335adbc541c807))


### Dependencies

* update all non-major dependencies ([#291](https://github.com/owine/claude-terminal-home-assistant/issues/291)) ([e72f08c](https://github.com/owine/claude-terminal-home-assistant/commit/e72f08cf135c34b637ea9516b47ec4ef261fd524))
* update all non-major dependencies ([#297](https://github.com/owine/claude-terminal-home-assistant/issues/297)) ([9277763](https://github.com/owine/claude-terminal-home-assistant/commit/9277763f9ebad7d6e10cf249d5c9d855b5200658))
* update dependency ha-mcp to v8.1.1 ([#296](https://github.com/owine/claude-terminal-home-assistant/issues/296)) ([7dab318](https://github.com/owine/claude-terminal-home-assistant/commit/7dab318ffdd0d4bf3bd150f53c672232fead9e6d))

## [2.7.4](https://github.com/owine/claude-terminal-home-assistant/compare/v2.7.3...v2.7.4) (2026-08-07)


### Bug Fixes

* announce clipboard copies on a button instead of in the status bar ([#284](https://github.com/owine/claude-terminal-home-assistant/issues/284)) ([4adab2b](https://github.com/owine/claude-terminal-home-assistant/commit/4adab2b47de12453434d2e789068ae12decd3a87))
* let the wheel scroll the program that owns the mouse ([#283](https://github.com/owine/claude-terminal-home-assistant/issues/283)) ([f781563](https://github.com/owine/claude-terminal-home-assistant/commit/f781563af49a4b6cb7b1436aafc53143359ca19f))

## [2.7.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.7.2...v2.7.3) (2026-08-06)


### Bug Fixes

* let tmux own the mouse instead of negotiating with it ([#281](https://github.com/owine/claude-terminal-home-assistant/issues/281)) ([a49819f](https://github.com/owine/claude-terminal-home-assistant/commit/a49819f6b447b4a4f5c3e79d9346a35ab683001b))

## [2.7.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.7.1...v2.7.2) (2026-08-05)


### Bug Fixes

* make the browser revalidate shell assets ([#279](https://github.com/owine/claude-terminal-home-assistant/issues/279)) ([67dd7e5](https://github.com/owine/claude-terminal-home-assistant/commit/67dd7e55583881b3af841dd156247ed003c2afdc))

## [2.7.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.7.0...v2.7.1) (2026-08-05)


### Bug Fixes

* converge mouse tracking instead of deciding once ([#277](https://github.com/owine/claude-terminal-home-assistant/issues/277)) ([faeb728](https://github.com/owine/claude-terminal-home-assistant/commit/faeb7281346021c9c5a26143492fd7074feec12a))

## [2.7.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.5...v2.7.0) (2026-08-05)


### Features

* give the browser sole authority over terminal mouse tracking ([#275](https://github.com/owine/claude-terminal-home-assistant/issues/275)) ([533a7bc](https://github.com/owine/claude-terminal-home-assistant/commit/533a7bcfd8b82e1de14a211a5c490bced05381c0))

## [2.6.5](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.4...v2.6.5) (2026-08-04)


### Bug Fixes

* add .dockerignore to stop host node_modules leaking into image ([#267](https://github.com/owine/claude-terminal-home-assistant/issues/267)) ([db3bbfb](https://github.com/owine/claude-terminal-home-assistant/commit/db3bbfb478051d6e5d753a34ea98d7f9f16eea77))


### Dependencies

* update all non-major dependencies ([#266](https://github.com/owine/claude-terminal-home-assistant/issues/266)) ([32c4b93](https://github.com/owine/claude-terminal-home-assistant/commit/32c4b930ee22490e2bdbf811697edff5d295fed1))
* update dependency alpine_3_24/nano to v9.2-r0 ([#262](https://github.com/owine/claude-terminal-home-assistant/issues/262)) ([071686a](https://github.com/owine/claude-terminal-home-assistant/commit/071686a06014147d7c48f98ce623871b86aa690a))
* update dependency alpine_3_24/nodejs to v24.18.1-r0 ([#260](https://github.com/owine/claude-terminal-home-assistant/issues/260)) ([7a1ab63](https://github.com/owine/claude-terminal-home-assistant/commit/7a1ab63a4dc13491a377a9d672a974a902a28026))
* update dependency astral-sh/uv to v0.12.1 ([#269](https://github.com/owine/claude-terminal-home-assistant/issues/269)) ([b62394f](https://github.com/owine/claude-terminal-home-assistant/commit/b62394fafd782fc426d302f3c6c02e959bc4d23b))
* update dependency claude-code to v2.1.220 ([#271](https://github.com/owine/claude-terminal-home-assistant/issues/271)) ([7353f62](https://github.com/owine/claude-terminal-home-assistant/commit/7353f62e27e029191ad07a81e935b43217db2d6c))

## [2.6.4](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.3...v2.6.4) (2026-07-28)


### Dependencies

* update all non-major dependencies ([#255](https://github.com/owine/claude-terminal-home-assistant/issues/255)) ([9614ec4](https://github.com/owine/claude-terminal-home-assistant/commit/9614ec4f69d1d03c586744052ee8f440ae8359e9))
* update dependency alpine_3_24/vim to v9.2.0843-r0 ([#250](https://github.com/owine/claude-terminal-home-assistant/issues/250)) ([b2c7821](https://github.com/owine/claude-terminal-home-assistant/commit/b2c782115121b44eab0337553f45f20efc57fa44))
* update dependency alpine_3_24/vim to v9.2.0854-r0 ([#252](https://github.com/owine/claude-terminal-home-assistant/issues/252)) ([4647e9d](https://github.com/owine/claude-terminal-home-assistant/commit/4647e9dd0728269f3bca0451323b62477e95fe7e))
* update dependency eslint to v10.8.0 ([#257](https://github.com/owine/claude-terminal-home-assistant/issues/257)) ([896bb6d](https://github.com/owine/claude-terminal-home-assistant/commit/896bb6d277203c52915129af9be8ce685a492298))

## [2.6.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.2...v2.6.3) (2026-07-21)


### Dependencies

* update all non-major dependencies ([#239](https://github.com/owine/claude-terminal-home-assistant/issues/239)) ([cfb5f12](https://github.com/owine/claude-terminal-home-assistant/commit/cfb5f120853a03d5c2ac1b8186c1004d0f3adf90))
* update all non-major dependencies ([#244](https://github.com/owine/claude-terminal-home-assistant/issues/244)) ([d40e0f5](https://github.com/owine/claude-terminal-home-assistant/commit/d40e0f597cf10d485adbc155c1a49edbdbd290a1))
* update all non-major dependencies ([#248](https://github.com/owine/claude-terminal-home-assistant/issues/248)) ([7956dbb](https://github.com/owine/claude-terminal-home-assistant/commit/7956dbb523178b993f328d68bc70bcc7a1ad23fe))

## [2.6.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.1...v2.6.2) (2026-07-13)


### Dependencies

* update all non-major dependencies ([#235](https://github.com/owine/claude-terminal-home-assistant/issues/235)) ([a0d553a](https://github.com/owine/claude-terminal-home-assistant/commit/a0d553a0f7879963377a369156d501c5213ad07e))
* update all non-major dependencies ([#238](https://github.com/owine/claude-terminal-home-assistant/issues/238)) ([2b96b60](https://github.com/owine/claude-terminal-home-assistant/commit/2b96b604cf36a3f18da075c5eecddcee8b5a83f9))

## [2.6.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.6.0...v2.6.1) (2026-07-08)


### Bug Fixes

* update dependency ha-mcp to v7.10.0 [security] ([#231](https://github.com/owine/claude-terminal-home-assistant/issues/231)) ([6f30031](https://github.com/owine/claude-terminal-home-assistant/commit/6f30031f9e7912372599a5320bcade30883c6efd))

## [2.6.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.5.3...v2.6.0) (2026-07-07)


### Features

* login link assistant for Claude Code auth in the terminal ([#224](https://github.com/owine/claude-terminal-home-assistant/issues/224)) ([63b08c1](https://github.com/owine/claude-terminal-home-assistant/commit/63b08c173c6e1568e46e17dbfecd1b5ebd59c98e))
* make npm cache ephemeral by default to keep it out of HA backups ([#226](https://github.com/owine/claude-terminal-home-assistant/issues/226)) ([499874b](https://github.com/owine/claude-terminal-home-assistant/commit/499874ba977523f360d0fce1270039d96c000178))
* mount all add-on configs for cross-add-on access ([#227](https://github.com/owine/claude-terminal-home-assistant/issues/227)) ([bbaf1df](https://github.com/owine/claude-terminal-home-assistant/commit/bbaf1df8fe6e3e353a3788f0e63d13cbf5bffb73))


### Bug Fixes

* remove redundant --ha-cli flag from persist-install ([#228](https://github.com/owine/claude-terminal-home-assistant/issues/228)) ([1525c1c](https://github.com/owine/claude-terminal-home-assistant/commit/1525c1ceffb0ff756c0f5964d017ddcf2ec661c7))

## [2.5.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.5.2...v2.5.3) (2026-07-07)


### Dependencies

* lock file maintenance ([#222](https://github.com/owine/claude-terminal-home-assistant/issues/222)) ([ce6f312](https://github.com/owine/claude-terminal-home-assistant/commit/ce6f312cbb510521591d249c2a51c64f5e7ec1fc))
* update alpine_3_24/vim to v9.2.0747-r0 ([#209](https://github.com/owine/claude-terminal-home-assistant/issues/209)) ([50659b7](https://github.com/owine/claude-terminal-home-assistant/commit/50659b78452b373f0a93c233413b71c76da8d491))
* update all non-major dependencies ([#221](https://github.com/owine/claude-terminal-home-assistant/issues/221)) ([5b387f9](https://github.com/owine/claude-terminal-home-assistant/commit/5b387f990e2ae6ee9bdbe5854edb1ae9e525515f))

## [2.5.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.5.1...v2.5.2) (2026-07-06)


### Bug Fixes

* use modern object form for config.yaml map (preserve /config) ([#200](https://github.com/owine/claude-terminal-home-assistant/issues/200)) ([b445560](https://github.com/owine/claude-terminal-home-assistant/commit/b445560a8ab7460d0e4bcbf7d191859090eb2afb))


### Dependencies

* lock file maintenance ([#215](https://github.com/owine/claude-terminal-home-assistant/issues/215)) ([6416833](https://github.com/owine/claude-terminal-home-assistant/commit/6416833f9c4898ce26c5a26ca2ae3a9ae97f4f58))
* lock file maintenance ([#219](https://github.com/owine/claude-terminal-home-assistant/issues/219)) ([00ad9b1](https://github.com/owine/claude-terminal-home-assistant/commit/00ad9b1e8a7b6be1250621e3a5f057428e78d1d4))
* remove cryptography override now that ha-mcp 7.9.0 dropped the 48.0.0 pin ([#217](https://github.com/owine/claude-terminal-home-assistant/issues/217)) ([d97765a](https://github.com/owine/claude-terminal-home-assistant/commit/d97765af758a3b85bfb4434cda0a22a3b94c1a3a))

## [2.5.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.5.0...v2.5.1) (2026-07-01)


### Bug Fixes

* update all non-major dependencies ([#210](https://github.com/owine/claude-terminal-home-assistant/issues/210)) ([ca93d61](https://github.com/owine/claude-terminal-home-assistant/commit/ca93d618b21fcd8128a0dddb85cc0b5dd1214163))


### Dependencies

* lock file maintenance ([#212](https://github.com/owine/claude-terminal-home-assistant/issues/212)) ([ddef23f](https://github.com/owine/claude-terminal-home-assistant/commit/ddef23fb13ad62df33353b15cc7e4ec471155aa3))
* update alpine packages to v9.2.0699-r0 ([#192](https://github.com/owine/claude-terminal-home-assistant/issues/192)) ([a3f229f](https://github.com/owine/claude-terminal-home-assistant/commit/a3f229f40836c02b09efd062d4342d6e9466378d))

## [2.5.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.5...v2.5.0) (2026-06-21)


### Features

* declare multi-arch image: in config.yaml ([e6c4800](https://github.com/owine/claude-terminal-home-assistant/commit/e6c4800ac2b2f886671a95c3c269d7736c1645b9))


### Bug Fixes

* update all non-major dependencies ([#201](https://github.com/owine/claude-terminal-home-assistant/issues/201)) ([8d74cda](https://github.com/owine/claude-terminal-home-assistant/commit/8d74cda787fa580354d7344923534a5cbc393fdf))
* update http-proxy-middleware to 4.1.1 and multer to 2.2.0 [security] ([a419824](https://github.com/owine/claude-terminal-home-assistant/commit/a419824d127fd060016a140c7cec0e725baaaae6))


### Dependencies

* bump vim apk pin to 9.2.0680-r0 ([93cce59](https://github.com/owine/claude-terminal-home-assistant/commit/93cce59440f69d85561661f086e7bc74c72a46ff))
* lock file maintenance all non-major dependencies ([#204](https://github.com/owine/claude-terminal-home-assistant/issues/204)) ([f1559c9](https://github.com/owine/claude-terminal-home-assistant/commit/f1559c9777ad2360a574f419c54844284d2ac114))

## [2.4.5](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.4...v2.4.5) (2026-06-16)


### Bug Fixes

* rebuild persistent venv when base-image Python version changes ([#187](https://github.com/owine/claude-terminal-home-assistant/issues/187)) ([54dc703](https://github.com/owine/claude-terminal-home-assistant/commit/54dc70362f0fbc6f95c6e521e8a64074b8b9f7aa))

## [2.4.4](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.3...v2.4.4) (2026-06-16)


### Bug Fixes

* override cryptography to 49.0.0 to resolve GHSA-537c-gmf6-5ccf ([#185](https://github.com/owine/claude-terminal-home-assistant/issues/185)) ([14f3315](https://github.com/owine/claude-terminal-home-assistant/commit/14f3315e28f7d54db83cfc6351bf169d639f92af))
* update all non-major dependencies ([#180](https://github.com/owine/claude-terminal-home-assistant/issues/180)) ([fd10889](https://github.com/owine/claude-terminal-home-assistant/commit/fd1088981525bdc134bf3b0ce7397720164d050f))


### Dependencies

* lock file maintenance all non-major dependencies ([#181](https://github.com/owine/claude-terminal-home-assistant/issues/181)) ([37ca54d](https://github.com/owine/claude-terminal-home-assistant/commit/37ca54d8f4e31bfdd03ac612f6ad784236bcff7d))
* lock file maintenance all non-major dependencies ([#184](https://github.com/owine/claude-terminal-home-assistant/issues/184)) ([b6b21bb](https://github.com/owine/claude-terminal-home-assistant/commit/b6b21bb9da68b09d8b4db4ef1b3746fa7a460cf1))
* migrate to Alpine 3.24 base image + refresh .trivyignore ([#186](https://github.com/owine/claude-terminal-home-assistant/issues/186)) ([e68ee2a](https://github.com/owine/claude-terminal-home-assistant/commit/e68ee2a37b9665761b1aef2b8367fc2dd8d26f33))

## [2.4.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.2...v2.4.3) (2026-06-08)


### Dependencies

* lock file maintenance all non-major dependencies ([#176](https://github.com/owine/claude-terminal-home-assistant/issues/176)) ([9fe6f07](https://github.com/owine/claude-terminal-home-assistant/commit/9fe6f073dc670c17899ad29380c0a9c0fce85030))
* lock file maintenance all non-major dependencies ([#179](https://github.com/owine/claude-terminal-home-assistant/issues/179)) ([74d82b3](https://github.com/owine/claude-terminal-home-assistant/commit/74d82b37bd7856b1cc3cce986066422040360b7d))

## [2.4.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.1...v2.4.2) (2026-06-01)


### Bug Fixes

* update all non-major dependencies ([#171](https://github.com/owine/claude-terminal-home-assistant/issues/171)) ([b3f2759](https://github.com/owine/claude-terminal-home-assistant/commit/b3f27598becb47402a33fa2e75ddd9aebb6a5b17))


### Dependencies

* lock file maintenance ([#172](https://github.com/owine/claude-terminal-home-assistant/issues/172)) ([5cebf99](https://github.com/owine/claude-terminal-home-assistant/commit/5cebf99affe7b66d53a51864cbaece7ae3448ba9))

## [2.4.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.4.0...v2.4.1) (2026-05-25)


### Dependencies

* lock file maintenance ([#164](https://github.com/owine/claude-terminal-home-assistant/issues/164)) ([e34f7c5](https://github.com/owine/claude-terminal-home-assistant/commit/e34f7c5cc945edac385f3f731360567bf8421549))
* lock file maintenance ([#168](https://github.com/owine/claude-terminal-home-assistant/issues/168)) ([c598607](https://github.com/owine/claude-terminal-home-assistant/commit/c59860741fecb1237cf2755d52776ddf90ce394a))

## [2.4.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.10...v2.4.0) (2026-05-21)


### Features

* optional Docker socket access ([#158](https://github.com/owine/claude-terminal-home-assistant/issues/158)) ([aec79be](https://github.com/owine/claude-terminal-home-assistant/commit/aec79bed634f729c25c9581fb8ad7e4dc0c5f276))


### Dependencies

* lock file maintenance ([#155](https://github.com/owine/claude-terminal-home-assistant/issues/155)) ([4b56253](https://github.com/owine/claude-terminal-home-assistant/commit/4b5625378b9647b9edc30838e4c947d6d5196140))

## [2.3.10](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.9...v2.3.10) (2026-05-15)


### Dependencies

* lock file maintenance ([#151](https://github.com/owine/claude-terminal-home-assistant/issues/151)) ([b558df4](https://github.com/owine/claude-terminal-home-assistant/commit/b558df4159a0a0a0e1086bec3ef387fdf618cdbc))

## [2.3.9](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.8...v2.3.9) (2026-05-15)


### Bug Fixes

* update dependency ha-mcp to v7.5.0 [security] ([#148](https://github.com/owine/claude-terminal-home-assistant/issues/148)) ([52c93b8](https://github.com/owine/claude-terminal-home-assistant/commit/52c93b8e2ade1107f58757f312fc324f80925fee))


### Dependencies

* lock file maintenance ([#146](https://github.com/owine/claude-terminal-home-assistant/issues/146)) ([c38356c](https://github.com/owine/claude-terminal-home-assistant/commit/c38356c40c8a1364e6af3ef22834eba123f5fac5))

## [2.3.8](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.7...v2.3.8) (2026-05-11)


### Bug Fixes

* tighten menu ASCII boxes to fit mobile terminal widths ([416eb6a](https://github.com/owine/claude-terminal-home-assistant/commit/416eb6ae1d34cb15970f5f37a50432f3067aa437))


### Dependencies

* update all non-major dependencies ([#137](https://github.com/owine/claude-terminal-home-assistant/issues/137)) ([8fba689](https://github.com/owine/claude-terminal-home-assistant/commit/8fba689957d9d7295dcf12c64e3abc3c34d7b78d))
* update all non-major dependencies ([#139](https://github.com/owine/claude-terminal-home-assistant/issues/139)) ([27e3cab](https://github.com/owine/claude-terminal-home-assistant/commit/27e3cab4da884e7ab733955c359ab98b153f4045))
* update dependency http-proxy-middleware to v4 ([#140](https://github.com/owine/claude-terminal-home-assistant/issues/140)) ([c2c4be5](https://github.com/owine/claude-terminal-home-assistant/commit/c2c4be5f15622e638e7775142e314ad74be67c87))

## [2.3.7](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.6...v2.3.7) (2026-05-04)


### Bug Fixes

* revert ttyd DOM renderer now that iOS canvas blur is resolved ([59880f4](https://github.com/owine/claude-terminal-home-assistant/commit/59880f49a3617946edf1e7152de27e7974e0a014))


### Dependencies

* lock file maintenance ([#134](https://github.com/owine/claude-terminal-home-assistant/issues/134)) ([e334467](https://github.com/owine/claude-terminal-home-assistant/commit/e334467d87ee96b7dc332c8fe2ac098e470e40dd))
* update all non-major dependencies ([#133](https://github.com/owine/claude-terminal-home-assistant/issues/133)) ([272eee5](https://github.com/owine/claude-terminal-home-assistant/commit/272eee521feb3f7d6ed13701653af50e9081e9c3))
* update dependency home-assistant/cli to v5.1.0 ([#136](https://github.com/owine/claude-terminal-home-assistant/issues/136)) ([58345d8](https://github.com/owine/claude-terminal-home-assistant/commit/58345d8f0ce1d9d5c35fd436cbd2afdb6bbd70fc))

## [2.3.6](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.5...v2.3.6) (2026-04-28)


### Dependencies

* lock file maintenance ([#132](https://github.com/owine/claude-terminal-home-assistant/issues/132)) ([ed246e0](https://github.com/owine/claude-terminal-home-assistant/commit/ed246e0d313f795f9165361ce36a9a181264c19e))
* update all non-major dependencies ([#126](https://github.com/owine/claude-terminal-home-assistant/issues/126)) ([627d2ca](https://github.com/owine/claude-terminal-home-assistant/commit/627d2cae4d22f63202749c2c6fd7473d97604819))
* update all non-major dependencies ([#128](https://github.com/owine/claude-terminal-home-assistant/issues/128)) ([2b5b6ed](https://github.com/owine/claude-terminal-home-assistant/commit/2b5b6edaf9f1872488c61b799b903a9b557e6ff9))
* update dependency astral-sh/uv to v0.11.8 ([#130](https://github.com/owine/claude-terminal-home-assistant/issues/130)) ([a73ccaa](https://github.com/owine/claude-terminal-home-assistant/commit/a73ccaa6e43a09fb5f10d45c31190f75d38cb80a))

## [2.3.5](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.4...v2.3.5) (2026-04-20)


### Dependencies

* lock file maintenance ([#124](https://github.com/owine/claude-terminal-home-assistant/issues/124)) ([304a163](https://github.com/owine/claude-terminal-home-assistant/commit/304a1634dcd86f3c975c7471504c3271aa139f2c))
* update all non-major dependencies ([#123](https://github.com/owine/claude-terminal-home-assistant/issues/123)) ([5be307f](https://github.com/owine/claude-terminal-home-assistant/commit/5be307f82051369c315bee287f3ced68a2e59b15))

## [2.3.4](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.3...v2.3.4) (2026-04-15)


### Bug Fixes

* switch ttyd to DOM renderer to fix blurry text on iOS 26 ([3b4c8dc](https://github.com/owine/claude-terminal-home-assistant/commit/3b4c8dcba82e74626d941eac3d68431eee79d112))

## [2.3.3](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.2...v2.3.3) (2026-04-15)


### Bug Fixes

* resolve spurious health check warning on every startup ([4a45c9d](https://github.com/owine/claude-terminal-home-assistant/commit/4a45c9de42a9ed0ceefce1b394bc96573d01532d))
* set xterm.js dark theme via JS instead of ttyd --theme flag ([499e3d3](https://github.com/owine/claude-terminal-home-assistant/commit/499e3d3813002be30def1cc498e2dab9c0df8b42))

## [2.3.2](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.1...v2.3.2) (2026-04-15)


### Bug Fixes

* disable raw ttyd port 7681 by default ([2cd5850](https://github.com/owine/claude-terminal-home-assistant/commit/2cd5850efae4606a0b77b19a55ebf7c182e6b3ca))
* enable tmux focus-events for Claude Code and editor integration ([1e0a33e](https://github.com/owine/claude-terminal-home-assistant/commit/1e0a33e29e42bd0fac5ae5a4b6b7e0a23ef94c7f))
* enable xterm-keys for Ctrl+Arrow and extended key sequence support ([1a659f4](https://github.com/owine/claude-terminal-home-assistant/commit/1a659f462b9ab606560056cf0689a0b0bdf2743d))
* force explicit ttyd theme to prevent invisible text on Safari/iOS ([3aaf45d](https://github.com/owine/claude-terminal-home-assistant/commit/3aaf45d664216f907a6e457a0ce4293be2a6f2d4))
* increase tmux display-time for readability in browser terminal ([e042093](https://github.com/owine/claude-terminal-home-assistant/commit/e042093685b8ad1984ddf8f031363b9e5aee772c))


### Dependencies

* lock file maintenance ([#115](https://github.com/owine/claude-terminal-home-assistant/issues/115)) ([afd4c24](https://github.com/owine/claude-terminal-home-assistant/commit/afd4c24df3efe4e90c4d5dc427c4bb6eab71a352))
* lock file maintenance ([#120](https://github.com/owine/claude-terminal-home-assistant/issues/120)) ([3c880ee](https://github.com/owine/claude-terminal-home-assistant/commit/3c880ee7ea9cfd3bffbb5930b07064f0108b2205))
* update all non-major dependencies ([#114](https://github.com/owine/claude-terminal-home-assistant/issues/114)) ([9d692ed](https://github.com/owine/claude-terminal-home-assistant/commit/9d692ed92d11cc14cacac7658d9760d977951d14))
* update all non-major dependencies ([#119](https://github.com/owine/claude-terminal-home-assistant/issues/119)) ([8071990](https://github.com/owine/claude-terminal-home-assistant/commit/807199062e0139bd35f6b418f28ef24a5aeee83d))

## [2.3.1](https://github.com/owine/claude-terminal-home-assistant/compare/v2.3.0...v2.3.1) (2026-04-07)


### Bug Fixes

* move ttyd install from runtime to build-time ([172396c](https://github.com/owine/claude-terminal-home-assistant/commit/172396c3f7a611d43b4219d118ba9d7fbdbdbb80))


### Dependencies

* lock file maintenance ([#108](https://github.com/owine/claude-terminal-home-assistant/issues/108)) ([26bf089](https://github.com/owine/claude-terminal-home-assistant/commit/26bf089b1e2d2a7eb7e473dee22ceadb7805c8b6))
* lock file maintenance ([#110](https://github.com/owine/claude-terminal-home-assistant/issues/110)) ([1091c6b](https://github.com/owine/claude-terminal-home-assistant/commit/1091c6b7c171c4a130942cf4299b581742f409e8))
* lock file maintenance ([#113](https://github.com/owine/claude-terminal-home-assistant/issues/113)) ([4ce22d0](https://github.com/owine/claude-terminal-home-assistant/commit/4ce22d0eaf5d1513638455881f1aaf41092bfdfa))
* pin Alpine apk packages and add Repology to Renovate ([90cca72](https://github.com/owine/claude-terminal-home-assistant/commit/90cca72a45aacd8778bb21da2f10c3f57fe24687))
* update all non-major dependencies ([#107](https://github.com/owine/claude-terminal-home-assistant/issues/107)) ([d181e60](https://github.com/owine/claude-terminal-home-assistant/commit/d181e60ac5f8c8032c513024e0d2f94cc4d4e5bc))
* update homeassistant-ai/skills digest to 4d0e4bd ([#111](https://github.com/owine/claude-terminal-home-assistant/issues/111)) ([cae723d](https://github.com/owine/claude-terminal-home-assistant/commit/cae723d8fa480d9a1a085df9ebe5796b601fcae7))
* update homeassistant-ai/skills digest to e503410 ([#112](https://github.com/owine/claude-terminal-home-assistant/issues/112)) ([120bb5c](https://github.com/owine/claude-terminal-home-assistant/commit/120bb5c0db8b03840c45e26dcb68d5ee821d35c5))

## [2.3.0](https://github.com/owine/claude-terminal-home-assistant/compare/v2.2.6...v2.3.0) (2026-04-02)


### Features

* vendor HA agent skills into ha-mcp package ([5011f12](https://github.com/owine/claude-terminal-home-assistant/commit/5011f1246d33fa808229eb9cb33c4968a948c44f))


### Bug Fixes

* consolidate ha-mcp RUN instructions to fix DL3059 lint ([60044fd](https://github.com/owine/claude-terminal-home-assistant/commit/60044fd3b112d27a0cbb19586fb009f7dabece90))


### Miscellaneous Chores

* re-trigger release with app token ([db6f3cd](https://github.com/owine/claude-terminal-home-assistant/commit/db6f3cd36b7ea80bc44133fd8466f62fe3c1e261))

## [2.2.6](https://github.com/owine/claude-terminal-home-assistant/compare/v2.2.5...v2.2.6) (2026-04-01)


### Dependencies

* lock file maintenance ([#102](https://github.com/owine/claude-terminal-home-assistant/issues/102)) ([1ce8f41](https://github.com/owine/claude-terminal-home-assistant/commit/1ce8f4167ef8f00d9b7efee822a9c40588aae91a))
* update all non-major dependencies ([#100](https://github.com/owine/claude-terminal-home-assistant/issues/100)) ([56cc426](https://github.com/owine/claude-terminal-home-assistant/commit/56cc426acd842caf000775a1d2cf11aab8abe704))
* update dependency home-assistant/cli to v5 ([#101](https://github.com/owine/claude-terminal-home-assistant/issues/101)) ([20cc508](https://github.com/owine/claude-terminal-home-assistant/commit/20cc508b6c3aeb86634e46cd13ff27581d40f081))

## [2.2.5](https://github.com/owine/claude-terminal-home-assistant/compare/v2.2.4...v2.2.5) (2026-03-30)


### Bug Fixes

* correct release-please config — use generic updater to preserve YAML formatting ([9021d79](https://github.com/owine/claude-terminal-home-assistant/commit/9021d7908fc8d3ca14a1b737538d8c9c35104487))


### Dependencies

* lock file maintenance ([#97](https://github.com/owine/claude-terminal-home-assistant/issues/97)) ([e99f248](https://github.com/owine/claude-terminal-home-assistant/commit/e99f2480fcb9cc914deb63d2017c1ad95466c12d))

## 2.2.4

### 🔧 Technical - Dependency Updates
- **Update all non-major dependencies**: Routine dependency bump across npm and other tracked packages via Renovate

## 2.2.3

### 🐛 Bug Fix - iOS Scroll and Keyboard Both Working
- **Fix scrolling regression from keyboard fix**: The `pointer-events: none` approach broke scrolling because iOS assigns touch targets at `touchstart` — mid-gesture changes to `pointer-events` don't redirect touches
  - Overlay is now always active (`pointer-events: auto`) on touch devices
  - Swipes are captured and converted to terminal scroll commands (unchanged)
  - Taps focus xterm.js's hidden `.xterm-helper-textarea` directly from the `touchend` handler — iOS treats this as a user-initiated focus and opens the keyboard

### 🛠️ Improvement - Favicon
- **Add browser tab icon**: Reuses the PWA `icon-192.png` as the favicon so browser tabs show the Claude HA icon instead of a generic globe

## 2.2.2

### 🐛 Bug Fix - iOS Keyboard Not Opening
- **Fix keyboard not appearing on tap**: The touch overlay was blocking native taps from reaching the iframe, preventing iOS from opening the virtual keyboard
  - Overlay now defaults to `pointer-events: none` so taps pass through natively to the iframe
  - Document-level capture listeners detect vertical swipes and only enable the overlay mid-gesture
  - Overlay returns to transparent on touchend so the next tap reaches the iframe
  - iOS requires a real (not synthetic) user tap on an input element to open the keyboard — this approach preserves that

## 2.2.1

### 🐛 Bug Fix - iOS Keyboard Hides Terminal Bottom
- **Fix terminal resizing when iOS keyboard opens**: On iOS, the virtual keyboard doesn't shrink the layout viewport (`100vh` stays full screen), causing the bottom of the terminal to be hidden behind the keyboard
  - Uses the Visual Viewport API to track the actual visible height and sets a `--app-height` CSS custom property
  - Body and container heights dynamically adjust when the keyboard opens/closes
  - Falls back to `100vh` on browsers without Visual Viewport API support

## 2.2.0

### 🔧 Technical - Migrate to New HA Builder Composable Actions
- **Replace deprecated `home-assistant/builder` action**: Migrate from monolithic builder (v2026.02.1) to composable actions (v2026.03.2)
  - `prepare-multi-arch-matrix` — generates build matrix with native runner selection
  - `build-image` — per-architecture builds with Docker Buildx, cosign signing, and caching
  - `publish-multi-arch-manifest` — combines per-arch images into unified multi-arch manifest
- **Native ARM builds**: aarch64 now builds on `ubuntu-24.04-arm` runners instead of QEMU emulation
- **Multi-arch manifest**: New `ghcr.io/owine/claude-terminal-prowine` manifest image alongside per-arch images
- **Image naming convention change**: Images now use arch-prefix format (`{arch}-claude-terminal-prowine`) matching HA ecosystem convention
- **SHA-pinned composable actions**: All builder sub-actions pinned to `62a1597b` (v2026.03.2)

## 2.1.4

### 🔧 Technical - Dependency Updates
- **Update all non-major dependencies**: Bumped npm and other non-major dependencies to latest versions for security and compatibility improvements

## 2.1.3

### 🐛 Bug Fix - iOS Touch Scrolling via Overlay
- **Fix terminal scrolling on iOS**: Touch events don't reach iframes on iOS, so previous JS handler on the container never fired
  - Added transparent touch overlay (`#touch-scroll-overlay`) positioned above the terminal iframe
  - Overlay only appears on touch devices via `@media (pointer: coarse)`
  - Vertical swipes are converted to both `WheelEvent` dispatches (for tmux mouse mode) and `scrollLines()` calls (for xterm.js buffer)
  - Single taps pass through to the iframe for normal terminal interaction
  - Horizontal swipes are ignored (not captured)
- **Viewport meta update**: Added `interactive-widget=resizes-content` for better iOS virtual keyboard behavior

## 2.1.2

### 🐛 Bug Fix - iOS Terminal Scroll (Touch-to-Wheel Forwarding)
- **Fix terminal output scrolling on iOS**: Previous CSS-only fix caused rubber-band bounce instead of scrolling terminal output
  - Added JavaScript touch-to-scroll handler that captures touch events on the terminal container
  - Converts touch swipe gestures into synthetic `WheelEvent`s dispatched on xterm.js's viewport inside the iframe
  - Reverted `overflow: auto` on terminal container back to `overflow: hidden` to prevent rubber-band effect
  - Works with both tmux mouse mode on (scrolls history) and off (scrolls xterm.js buffer)

## 2.1.1

### 🐛 Bug Fix - iOS Terminal Scrolling in PWA Mode
- **Fix touch scrolling on iOS**: Terminal was unresponsive to swipe/scroll gestures when running as a PWA on iOS
  - Added `touch-action: manipulation` to prevent iOS from capturing touch events for double-tap-zoom
  - Added `overscroll-behavior: none` to prevent viewport bounce from swallowing touch events
  - Enabled `-webkit-overflow-scrolling: touch` on the terminal container for momentum scrolling
  - Set `touch-action: auto` on the terminal iframe so it handles its own touch events
  - Disabled pinch-to-zoom via viewport meta to prevent conflicts with terminal touch handling

## 2.1.0

### ✨ New Feature - Progressive Web App (PWA) Support
- **Install to home screen**: Users can now install Claude Terminal as a standalone app on iOS and Android devices
  - App appears with a Claude `{ }` icon featuring a Home Assistant badge
  - Launches in standalone mode (no browser chrome) for a native app experience
  - Works across all access methods: direct port, HA ingress, and reverse proxies
- **Offline fallback**: When network is unavailable, a branded offline page is shown with a retry button instead of a browser error
- **OS theme integration**: Status bar and theme color adapt to the device's light/dark mode preference
- **iOS support**: Includes Apple-specific meta tags for standalone mode and status bar styling on iOS < 16.4
- **Known limitation**: PWA installed via HA ingress may need re-adding if the ingress token rotates. For the most reliable experience, install via a stable URL (direct IP or reverse proxy)

## 2.0.0

### ✨ New Feature - Mouse Mode Toggle
- **Runtime mouse mode toggle**: Added a toggle button in the header bar to switch between scroll mode and text selection mode without restarting the container
  - **Select mode** (default): Normal browser text selection works — highlight and copy as usual
  - **Scroll mode**: Mouse wheel scrolls through terminal history (50k line buffer)
  - Click the mouse button in the header to switch instantly
- **Server-side toggle API**: New `/mouse-mode` endpoints in the wrapper service execute `tmux set -g mouse` directly, so toggling doesn't disrupt the running terminal session
- **Keyboard shortcut**: Added `Prefix + m` (Ctrl+B, m) tmux key binding as an alternative to the UI button
- **Startup default preserved**: The `tmux_mouse_mode` config option still controls which mode is active on container start

### 🔧 Technical - Rename image-service to wrapper
- **Renamed `image-service/` directory to `wrapper/`**: The service now handles UI, terminal proxy, image uploads, and mouse mode toggle — not just images
  - Renamed `IMAGE_SERVICE_PORT` env var to `WRAPPER_PORT`
  - Updated Dockerfile, run.sh, .gitignore, package.json, and all documentation references
  - No user-facing changes — the service works identically

### 🛠️ Improvement - Health Check Reorder
- **Moved health check after environment init**: The Claude CLI check no longer reports a false failure on startup because PATH is now configured before the check runs

### 🐛 Bug Fix - Shellcheck Cleanup
- **Fixed all shellcheck warnings**: Resolved warnings across run.sh, claude-auth-helper.sh, claude-session-picker.sh, ha-api-examples.sh, and persistent-packages.sh

### 🔧 Technical - Dependency Updates
- **ha-mcp v6.7.2 → v7.0.0**: Major upgrade with new tools (`ha_check_update_notes`), persistent notifications in `ha_get_overview`, bundled HA skills as MCP resources, and SSRF/XSS security fix in OAuth
- **pyjwt 2.11.0 → 2.12.1**: Fix CVE-2026-32597 (RFC 7515 `crit` header validation)
- **Pin aquasecurity/trivy-action**: SHA256 digest pinning for supply chain security
- **Update GitHub Actions digests**: claude-code-action, uv, cli/cli, actions/download-artifact
- **uv 0.10.9 → 0.10.10**: Patch update for Python package manager

## 1.8.2

### 🐛 Bug Fix - Alpine CVE Patch
- **Patch Alpine base image packages**: Added `apk upgrade --no-cache` to Dockerfile to pick up security patches (zlib CVE-2026-22184) without waiting for base image releases
- **Trivy ignore-unfixed**: Only block CI on CVEs that have available fixes, avoiding false failures from upstream issues with no patch
- **Trivy ignore Windows-only CVE**: Suppress CVE-2025-15558 (docker/cli Windows privilege escalation) which is not exploitable in Alpine Linux containers

## 1.8.1

### 🔧 Technical - Security Scanning CI/CD
- **Trivy filesystem scanning**: Scans for CVEs in dependencies, leaked secrets, and Dockerfile misconfigurations on every PR and push
  - Blocks on CRITICAL and HIGH severity findings
  - Weekly scheduled scan (Mondays) catches newly disclosed CVEs
- **Trivy image scanning**: Scans published container images for OS-level vulnerabilities before release announcement
  - Runs as post-build gate in publish workflow
  - Scans Alpine base image and all installed packages

### 🐛 Bug Fix - Security Hardening
- **Path traversal prevention**: Validate uploaded image file paths stay within the upload directory, rejecting directory escape attempts
- **SHA-pin HA Builder action**: Pin `home-assistant/builder` to commit SHA for supply chain security, matching all other GitHub Actions
- **WebSocket example**: Use `wss://` protocol in API examples documentation

## 1.8.0

### ✨ New Feature - Mobile Terminal Controls
- **Control buttons**: Added ^C, Tab, Esc, arrow keys, and Enter buttons to the header bar for mobile/touch devices that lack physical keyboards
- **Paste input bar**: Text input field in the header for typing or pasting text directly into the terminal, with mobile-optimized `enterkeyhint="send"`
- **Direct iframe terminal access**: Uses ttyd's xterm.js `term` instance via same-origin iframe access for reliable input injection — no parallel WebSocket needed
- **Auto-inject image paths**: Uploaded image file paths are now sent directly to the terminal instead of relying on clipboard copy/paste
- **Voice Send to Terminal**: Voice transcripts can be sent directly to the terminal via a new "Send to Terminal" button in the voice modal
- **Responsive layout**: Header uses flex-wrap to adapt from single row (desktop) to multi-row (mobile)
- **Terminal ready indicator**: Green/red dot shows whether the terminal's xterm.js instance is accessible

## 1.7.9

### 🔧 Technical - Code Quality & Dependency Updates
- **Resolve shellcheck warnings across shell scripts**: Fixed 18 shellcheck warnings (SC2155, SC2124) across claude-session-picker.sh, health-check.sh, install-ha-cli.sh, and persistent-packages.sh
- **Lock file maintenance**: Updated @types/node 25.3.3 → 25.3.5, refreshed uv.lock for ha-mcp dependencies

### Reverted - Mobile Terminal Controls (moved to feature branch)
- Mobile terminal controls (v1.8.0-1.8.3) reverted from main due to ttyd WebSocket protocol incompatibilities requiring further development
- All work preserved on `feature/mobile-terminal-controls` branch

## 1.7.8

### 🐛 Bug Fix - Fix ha-mcp failing on Home Assistant OS (musl/Alpine Linux)
- **Pre-install ha-mcp at build time with locked dependencies**: The `ha-mcp` MCP server failed to start on Home Assistant OS because `uv`'s default `first-index` resolution strategy found `pydantic` on the HA musllinux wheel index (which lacks v2.12.5) and refused to fall through to PyPI.
  - Root cause: HA base image sets `UV_EXTRA_INDEX_URL` for the musllinux wheel index. When `uv` found `pydantic` there (wrong version), its `first-index` strategy blocked checking PyPI
  - Added `claude-terminal/ha-mcp/pyproject.toml` with pinned `ha-mcp==6.7.2` and `index-strategy = "unsafe-best-match"`
  - Added `claude-terminal/ha-mcp/uv.lock` pinning all 75 transitive dependencies with exact versions and SHA256 hashes
  - Dockerfile now runs `uv sync --locked` at build time, eliminating runtime dependency resolution entirely
  - `setup-ha-mcp.sh` now references the pre-installed binary (`/opt/ha-mcp/.venv/bin/ha-mcp`) instead of `uvx ha-mcp@latest`
  - Container startup is faster (no Python 3.14 download + 71 package resolution on every fresh start)
  - Renovate will automatically track ha-mcp and all transitive dependency updates via the `uv` manager
  - Pre-configured `ENABLE_SKILLS=true` and `ENABLE_SKILLS_AS_TOOLS=true` env vars for upcoming bundled HA best-practice skills (no-op until next ha-mcp stable release ships the feature)

## 1.7.7

### 🔧 Technical - Dependency Updates
- **Update claude-code to v2.1.50**: Keep Claude Code CLI dependency current
- **Update anthropics/claude-code-action**: Two digest bumps for the Claude Code GitHub Actions integration
- **Update astral-sh/uv to v0.10.7**: Keep uv Python package manager current
- **Lock file maintenance**: Refresh npm/pip lock files for reproducible builds
- **Set Renovate timezone to America/Chicago**: Align automated dependency update scheduling to local timezone

## 1.7.6

### 🛠️ Improvement - Docker layer caching for CI test builds
- **Add registry login to test workflow for layer cache reuse**: The test workflow now authenticates with ghcr.io (`packages: read`) so the HA builder can pull `latest` images as `--cache-from` sources. This reuses unchanged Docker layers (apk packages, npm ci, CLI downloads) for ~30-60% faster builds on PRs that only change scripts or config.
  - Added `docker/login-action` step with SHA-pinned digest
  - Added `permissions.packages: read` for least-privilege access
  - Restricted `push` trigger to `main` branch only to avoid duplicate runs on PRs
  - Updated CLAUDE.md CI documentation to describe caching behavior

## 1.7.5

### 🐛 Bug Fix - Package auto-install now actually works
- **Read /data/options.json directly instead of using bashio::config for lists**: `bashio::config` mangles list-type config values through shell variable assignment, making them unparseable as JSON. This caused package auto-install to silently skip even when packages were configured.
  - Read `/data/options.json` directly with `jq` — bypasses bashio entirely for list configs
  - Log messages now show package count (e.g., "Auto-installing 2 system package(s)")
  - Gracefully handles missing options file, missing keys, and invalid JSON
  - Locally tested with both populated and empty package lists

## 1.7.3

### 🐛 Bug Fix - Startup crash from package auto-install config parsing
- **Fix jq parse error crashing startup script**: The `auto_install_packages()` function piped `bashio::config` output directly to `jq` without validating it was valid JSON. Combined with `set -e` and `set -o pipefail`, a jq parse error (`Invalid numeric literal at line 2, column 0`) would terminate the entire startup script — not just skip the package auto-install step.
  - Add JSON validation gate before parsing config arrays
  - Add `|| true` pipeline safety to prevent `set -o pipefail` from propagating jq failures
  - Add `"null"` guard to config value checks (handles missing keys in options.json)
  - Remove unused second argument from `bashio::config` calls (Bashio ignores it for list types)
  - Log a clear warning instead of a cryptic jq error when config is unparseable

### 🔧 Technical - Dependency Updates
- **Dependency Updates**
  - Updated claude-code to v2.1.44
  - Updated cli/cli (GitHub CLI) to v2.87.3
  - Updated anthropics/claude-code-action digest to 35a9e02
  - Updated astral-sh/uv to v0.10.5
  - Updated home-assistant/builder action to v2026.02.1
  - Lock file maintenance for npm dependencies

## 1.7.2

### 🔧 Technical - Dependency Updates
- **Dependency Updates**
  - Updated cli/cli (GitHub CLI) to v2.87.2

## 1.7.1

### 📚 Documentation - Rename "add-on" to "app"
- **Align with Home Assistant 2026.2 nomenclature**: Updated all references from "add-on" to "app" across user-facing docs, internal docs, code comments, and dev tooling
  - User-facing: README, DOCS, CONTRIBUTING, PERSISTENT_PACKAGES, config.yaml, script messages
  - Internal: CLAUDE.md, code comments, linter configs, GitHub workflow comments, test scripts, tools/
  - Navigation paths updated: "Settings → Add-ons → Add-on Store" → "Settings → Apps → App Store"
  - Preserved as-is: API paths (`/addons/`), GitHub repo URLs, dev command names (`build-addon`), `flake.nix`, LICENSE, historical changelog entries

## 1.7.0

### 🛠️ Improvement - Harden Dangerous Mode Security
- **Add ALLOW_YOLO_MODE environment gate**: Dangerous mode now requires explicit opt-in via the `dangerously_skip_permissions` add-on configuration before it appears in the session picker menu
  - Menu option 9 is hidden entirely unless the gate is enabled
  - Input validation adjusts dynamically (1-8 vs 1-9) based on gate state
- **Strengthen warning messaging**: Expanded risk banner with Home Assistant-specific consequences (configuration deletion, credential exposure, automation modification, destructive commands)
  - Renamed menu entry to "Dangerous Mode (YOLO)" with radiation symbol for emphasis
  - Added recommendation to use isolated test environments only

### 🔧 Technical - CI Fix for Forked PRs
- **Skip Claude code review on fork PRs**: Added conditional to prevent OIDC/secrets failures when community contributors open PRs from forks

## 1.6.4

### 🔧 Technical - Dependency Updates
- **Dependency Updates**
  - Updated anthropics/claude-code-action to latest digest (68cfeea) via 6 incremental updates
  - Updated astral-sh/uv to v0.10.2
  - Lock file maintenance for npm dependencies

### 📚 Documentation - Accuracy Fixes
- **CLAUDE.md maintenance**
  - Removed stale version reference from documentation
  - Fixed inaccuracies in v1.6.3 changelog entry

## 1.6.3

### 🐛 Bug Fix - CI Configuration
- **Fix auto-release workflow prompt parameter** (auto-release.yml)
  - Changed incorrect `direct_prompt` input to correct `prompt` input for claude-code-action
  - Resolves workflow completing without actually running Claude

### 🔧 Technical - CI & Dependency Updates
- **Add automated weekly release workflow** (auto-release.yml)
  - Automates version bumping, changelog updates, and GitHub release creation
  - Runs every Monday at 10:00 UTC or manually via workflow dispatch
  - Analyzes commits since last tag to determine appropriate version bump (major/minor/patch)
- **Dependency Updates**
  - Updated astral-sh/uv to v0.10.1
  - Updated anthropics/claude-code-action to latest digests (b433f16, 6c61301)

## 1.6.2

### 🐛 Bug Fix - Security Hardening (Critical & High Severity)
- **Fix command injection via `eval` in session picker** (claude-session-picker.sh)
  - Replaced `eval "$CLAUDE_BIN $custom_args $base_flags"` with direct execution
  - Prevents shell metacharacter injection (`;`, `|`, `$()`, `&&`) in custom command input
  - Word splitting for user-provided flags still works correctly without `eval`
- **Add rate limiting to image upload service** (server.js)
  - General API endpoints: 60 requests/minute per IP
  - Upload endpoint: 10 uploads/minute per IP (stricter)
  - Uses in-memory sliding-window rate limiter (no new dependencies)
  - Returns HTTP 429 when rate limit exceeded
  - Periodic cleanup prevents memory leaks from abandoned IPs
- **Add CSRF protection on upload endpoint** (server.js)
  - Validates `Origin`/`Referer` header on POST requests against `Host` header
  - Blocks cross-origin attacks from malicious websites targeting local HA instances
  - Allows same-origin, CLI tools (no Origin header), and HA ingress requests
- **Remove internal path disclosure from API responses** (server.js)
  - `/health` endpoint no longer exposes `uploadDir` filesystem path
  - `/config` endpoint no longer exposes `uploadDir` filesystem path
- **Remove plaintext auth code temp file** (claude-auth-helper.sh)
  - Removed unnecessary write of auth code to world-readable `/tmp/claude-auth-code`
  - Auth code is now piped directly to Claude without touching disk
  - File-based auth reads and deletes credential file immediately to minimize exposure

## 1.6.1

### 🛠️ Improvement - Enhanced Image Upload User Experience
- **Clearer paste instructions after image upload** (index.html)
  - Changed ambiguous "Ready to use!" message to explicit "Copied! Click terminal and press Cmd+V (Mac) or Ctrl+V (Windows) to paste"
  - Added platform-specific keyboard shortcuts for better clarity
  - Updated all copy-related status messages to consistently show paste instructions
- **Visual feedback for paste location** (index.html)
  - Added blue border pulse animation (3 pulses) to highlight terminal after upload
  - Terminal highlight also triggers when clicking status to re-copy path
  - Draws user attention to where they need to paste the image path
- **Improved status message on click** (index.html)
  - Changed "click to select" to "click here to copy again" for clarity
  - Re-copying triggers paste instructions and terminal highlight
  - Consistent messaging across all copy/paste interactions

**Background:** The auto-paste functionality fails due to browser security (cross-origin iframe restrictions), which is expected and cannot be bypassed. These UX improvements make it crystal clear that manual paste is required and guide users through the correct workflow.

**Use Case:** Users upload an image, path is copied to clipboard, terminal pulses blue, status shows clear instructions with keyboard shortcuts, user clicks terminal and pastes. Previously, users were confused by "Ready to use!" message and didn't realize they needed to manually paste.

### 🐛 Bug Fix - CI Workflow Improvements
- **Skip claude-review workflow on GitHub Actions updates** (.github/workflows/claude-code-review.yml)
  - Prevents claude-review from blocking automerge on GHA workflow updates
  - The code-review plugin consistently errors when analyzing YAML workflows
  - Allows GitHub Actions dependency updates to auto-merge while still reviewing code changes
  - Fixes CI failures that were blocking Renovate's automerge feature

### 🔧 Technical - Dependency Management & Updates
- **Configure Renovate for stable Claude Code channel with automerge** (renovate.json)
  - Switch Claude Code datasource from 'latest' to 'stable' channel
  - Add automerge rule for Claude Code patch updates only
  - Ensures bug fixes auto-merge while features/breaking changes need review
  - Improves dependency update reliability and reduces maintenance burden
- **Updated Claude Code CLI to v2.1.33** (Dockerfile)
  - Patch version update from v2.1.32
  - Includes bug fixes and stability improvements
  - Automatic SHA256 integrity verification during build
- **Updated astral-sh/uv to v0.10.0** (.github/workflows/)
  - Python package manager used in development workflow
  - Renovate PR #31
- **Updated claude-code-action to digest b113f49** (.github/workflows/)
  - GitHub Action for automated code reviews
  - Internal improvements and bug fixes
  - Renovate PR #29

## 1.6.0

### ✨ New Feature - YOLO Mode for Unrestricted Sessions
- **Menu option 9: Launch Claude with `--dangerously-skip-permissions`** (claude-session-picker.sh) - *contributed by @alexcf*
  - Provides unrestricted file access and command execution for power users
  - Requires typing "YOLO" to confirm understanding of security risks
  - Visual separator in menu distinguishes dangerous option from standard modes
  - Comprehensive warning screen explains all risks before proceeding
  - Sub-menu for session type selection (New/Continue/Resume)
  - Command-scoped `IS_SANDBOX=1` prevents environment pollution
  - Pre-flight validation ensures Claude binary exists before showing prompts
  - Error handling with actionable messages for exit codes 1-128
  - Logs all operations to stderr for debugging and monitoring
  - Returns to menu after session ends (consistent with other options)

**Use Case:** Advanced users who trust Claude completely and want to eliminate permission prompts for faster workflows. Similar to `sudo` in Linux - powerful but requires understanding of risks.

**Security Notes:**
- Only use YOLO mode when you fully trust the code Claude will execute
- Different from config option `dangerously_skip_permissions` (global) - this is per-session
- Uses undocumented `IS_SANDBOX=1` workaround to bypass root privilege restrictions
- Exit code handling provides visibility into session outcomes

### 🔧 Technical - Dependency Updates
- **Updated Claude Code CLI to v2.1.32** (Dockerfile)
  - Patch version update with bug fixes and improvements
  - Automatic SHA256 integrity verification during build
- **Updated claude-code-action to digest 006aaf2** (.github/workflows/)
  - Internal refactor for better action performance
  - Includes Claude Code v2.1.32 and Agent SDK v0.2.32
  - CI/CD workflow improvements

## 1.5.6

### ✨ New Feature - 'menu' Shell Alias for Easy Navigation
- **Added convenient 'menu' alias to return to session picker from bash** (run.sh, claude-session-picker.sh)
  - When users drop to bash shell (menu option 7), they can now type `menu` to return
  - Alias automatically added to `/etc/profile.d/persistent-packages.sh` during startup
  - Available in all bash login shells without additional configuration
  - Updated drop-to-bash tips to highlight the new `menu` command
  - Improves user experience: No need to remember the full path `/usr/local/bin/claude-session-picker`

**Use Case:**
Users frequently drop to bash for quick commands, then want to return to the menu to start a new Claude session. Previously required typing the full script path or restarting the add-on. Now just type `menu`.

### 📚 Documentation - Comprehensive Cleanup and Consolidation
- **Fixed incorrect installation URLs** (README.md, DOCS.md)
  - Updated all references from ESJavadex repository to owine's fork
  - Ensures users add the correct repository: `https://github.com/owine/claude-terminal-home-assistant`
- **Removed outdated version history** (README.md)
  - Replaced v1.0.x version history with reference to CHANGELOG.md
  - Prevents confusion about current version (was showing v1.0.2, actual is 1.5.6)
- **Updated dependency versions** (DOCS.md, IMAGE_PASTE.md → DOCS.md)
  - Express: v4.18.2 → v5.2.1 (security improvements)
  - Multer: v1.4.5 → v2.0.2 (fixes 4 critical CVEs)
  - Added security context to dependency descriptions
- **Enhanced DOCS.md with recent features**
  - Added session picker menu documentation with all 8 options
  - Documented `menu` alias for returning to picker from bash
  - Added tmux mouse mode configuration option
  - Expanded image paste support details (formats, storage, usage)
  - Added persistent package management overview
  - Included session management features (GitHub CLI, tmux persistence)
  - Updated configuration options table with all current settings
- **Consolidated documentation files**
  - Merged IMAGE_PASTE.md (172 lines) into DOCS.md as detailed subsection
  - Deleted `config/README.md` (40 lines) - test directory is self-explanatory
  - Deleted `tools/README.md` (36 lines) - single tool with its own documentation
  - Reduced total markdown file count: 16 → 13 files
  - Single source of truth for image paste feature documentation

**Impact**: Users now have accurate, up-to-date, and well-organized documentation that reflects the current state of the add-on with all recent features. Streamlined file structure is easier to navigate and maintain.

## 1.5.5

### 🐛 Bug Fix - Home Assistant Config Schema Validation Error
- **Fixed invalid config.yaml schema for tmux_mouse_mode** (config.yaml)
  - Error: `does not match regular expression` for `tmux_mouse_mode` schema
  - Root cause: Nested `name`/`description` structure not supported in Home Assistant schema
  - Previous structure: Incorrectly used nested object with `name`, `description`, `type` fields
  - New structure: Simple `bool?` type definition with comment-based description
  - Impact: Add-on config now validates correctly in Home Assistant Supervisor
  - Users can now see and configure `tmux_mouse_mode` without schema warnings

**Technical Details:**
- Home Assistant's add-on schema validator doesn't support inline nested metadata
- Schema field must be a type definition regex (e.g., `bool?`, `str?`, `int(0,100)?`)
- Descriptions should be provided as comments in `options` section, not in `schema`
- This fix resolves Supervisor warnings in `/data/addons/git/*/config.yaml` validation

## 1.5.4

### 🐛 Bug Fix - Claude Binary "Leftover npm Installation" Warning
- **Eliminated false warning about npm installation** (Dockerfile, run.sh)
  - Root cause: Claude CLI detects `/usr/local/bin/claude` and assumes old npm install
  - Previous approach: Binary installed to `/root/.local/bin/` with symlink to `/usr/local/bin/`
  - The symlink triggered Claude's built-in warning about deprecated npm installations
  - New approach: Copy binary to persistent home directory on first run
  - Changes:
    - Removed symlink from Dockerfile (no more `/usr/local/bin/claude`)
    - Added copy logic in run.sh to copy `/root/.local/bin/claude` → `/data/home/.local/bin/claude`
    - Copy happens once on first run (persistent across restarts and updates)
    - Leverages existing `$HOME/.local/bin` in PATH (no PATH modifications needed)
  - Benefits:
    - ✅ Warning eliminated (no file at `/usr/local/bin/claude`)
    - ✅ Claude accessible via PATH (`which claude` works)
    - ✅ Binary persists in `/data/home` (survives updates)
    - ✅ Follows same pattern as skills installation
    - ✅ No additional PATH entries needed

### 📚 Documentation - Claude Command Examples
- **Fixed incorrect Claude command examples in DOCS.md**
  - Removed incorrect `node` prefix (Claude is a native binary, not Node.js script)
  - Before: `node /usr/local/bin/claude`
  - After: `claude`
  - Simplified all command examples to use PATH-resolved `claude`

**Technical Note:**
- Claude CLI checks standard locations (`/usr/local/bin`) for deprecated npm installations
- Modern installation uses native binaries in `~/.local/bin` (XDG Base Directory spec)
- By removing the symlink and using persistent home directory, we follow best practices

## 1.5.3

### ✨ New Feature - Configurable tmux Mouse Mode
- **Added configuration option for tmux mouse mode** (config.yaml, run.sh, tmux.conf)
  - Users can now choose between mouse mode on/off in add-on settings
  - **Default: Disabled** (mouse mode off) for easier text selection
  - When disabled: Normal browser text selection works (click and drag to copy)
  - When enabled: Mouse wheel scrolling in tmux, but requires Shift+select to copy text
  - Setting is applied dynamically at container startup
  - Configuration: Settings → Add-ons → Claude Terminal Prowine → Configuration → "Enable tmux mouse mode"

**Why this matters:**
- Previous versions had mouse mode always enabled, making text selection difficult
- Users reported text deselects immediately when trying to copy
- Now users can choose based on their preference:
  - Prefer easy text copying? Keep disabled (default)
  - Prefer mouse scrolling? Enable in settings (requires Shift+select for copying)

## 1.5.2

### 🐛 Bug Fix - WebSocket Connection Failure (Blank Terminal)
- **Fixed critical WebSocket path rewriting bug in image-service proxy** (server.js:100-121)
  - Root cause: WebSocket upgrade handler didn't strip `/terminal` prefix like HTTP requests
  - HTTP proxy worked: `/terminal/token` → `/token` (path stripped ✓)
  - WebSocket failed: `/terminal/ws` → `/terminal/ws` (path NOT stripped ✗)
  - Result: ttyd rejected connections with "illegal ws path: /terminal/ws"
  - Symptom: Blank terminal window with "Press Enter to Reconnect" message
  - Fix: Added explicit `pathRewrite: {'^/terminal': ''}` to proxy configuration
  - WebSocket upgrades now correctly strip ingress prefix before forwarding to ttyd
  - Terminal now loads and displays session picker/Claude interface correctly

### 🔧 Technical - Multi-Arch Build System Fix
- **Fixed multi-arch build configuration** (Dockerfile, build.yaml, renovate.json)
  - Removed hardcoded `BUILD_FROM` default with architecture-specific SHA256 digest
  - Before: `ARG BUILD_FROM=ghcr.io/home-assistant/amd64-base:3.23@sha256:...` (hardcoded amd64)
  - After: `ARG BUILD_FROM` (no default, provided by builder or developer)
  - Benefits:
    - Eliminates risk of aarch64 builds using amd64 base image
    - Clear separation: `build.yaml` controls CI/CD, `--build-arg` controls local builds
    - Local Docker testing works (home-assistant base is standalone-capable)
    - Renovate tracks both architectures in `build.yaml` via custom regex manager
  - Added Renovate comments to `build.yaml` for automated version updates
  - Updated CLAUDE.md with correct local build command using `--build-arg`

## 1.5.1

### 🐛 Bug Fix - Session Picker Immediately Exits
- **Fixed critical shell quoting bug in tmux session creation** (run.sh:361)
  - Root cause: Single quotes in `bash -l -c '$launch_command'` prevented variable expansion
  - Bash received literal string `$launch_command` instead of actual command
  - Result: "command not found" → immediate session exit
  - Fix: Changed to `bash -l -c \"$launch_command\"` with escaped double quotes
  - Sessions now start correctly with the session picker menu when `auto_launch_claude: false`

## 1.5.0

### 🔒 Security - Binary Integrity Verification & Supply Chain Hardening

- **Implemented SHA256 checksum verification for all verifiable dependencies**
  - Claude Code: Verifies SHA256 from manifest.json before installation
  - uv: Downloads and verifies platform-specific .sha256 files
  - GitHub CLI: Verifies against checksums.txt from releases
  - All builds fail on checksum mismatch (prevents compromised binaries)

- **Discovered and fixed security issue in uv installer**
  - Official uv installer script does NOT verify checksums despite having verification code
  - Replaced with manual download + SHA256 verification
  - Binary integrity now guaranteed for all CLI tools

- **Enhanced supply chain security**
  - Version pinning for all dependencies tracked by Renovate
  - Automated dependency updates via Renovate PRs
  - SHA256 digest pinning for GitHub Actions
  - SHA256 digest pinning for Docker base images

**Security coverage:**
- ✅ Claude Code 2.1.29 - SHA256 verified (manifest.json)
- ✅ uv 0.9.28 - SHA256 verified (.sha256 file)
- ✅ GitHub CLI 2.86.0 - SHA256 verified (checksums.txt)
- ✅ GitHub Actions - SHA256 digest pinned
- ✅ Docker base images - SHA256 digest pinned
- ❌ Home Assistant CLI - No checksums provided by upstream

**Technical implementation:**
- Download manifest/checksum file for each dependency
- Extract platform-specific expected SHA256
- Download binary and compute actual SHA256
- Fail build if mismatch detected
- Install only verified binaries

### 🔧 CI/CD Improvements

- **Pinned GitHub Actions runner to ubuntu-24.04**
  - Replaces ubuntu-latest (moving target)
  - Ensures reproducible builds across all workflows
  - Prevents unexpected breakage from runner upgrades
  - Applies to: test, publish, claude, claude-code-review workflows

- **Enhanced Renovate dependency management**
  - Custom regex managers for Dockerfile ARG versions
  - Automatic detection of uv, gh CLI, and ha CLI versions
  - Grouped patch updates with auto-merge for CLI tools
  - Separate PRs for major updates with clear labeling
  - Fixed configuration to use correct manager syntax

**Renovate tracking:**
- 21 total dependencies monitored
- 4 custom regex dependencies (Claude Code, uv, gh CLI, ha CLI)
- Automated PR creation for all updates
- Smart grouping reduces PR noise

**Updated workflows:**
- All workflows now use ubuntu-24.04 instead of ubuntu-latest
- Digest pinning for actions (except home-assistant/builder)
- Best-practices preset with semantic commits

### 📚 Documentation

- Updated CLAUDE.md with comprehensive release process documentation
- Documented two-stage CI/CD workflow (test on push, publish on release)
- Added troubleshooting guide for pre-built images
- Clarified GitHub Container Registry usage

**Files updated:**
- Dockerfile - Added SHA256 verification for Claude Code, uv, and GitHub CLI
- renovate.json - Added custom managers and package rules for CLI tools
- .github/workflows/* - Pinned ubuntu-24.04, digest pinning
- CLAUDE.md - Enhanced release documentation

## 1.4.0

### ⚠️ Breaking Change - Remove armv7 Support

- **BREAKING: Removed armv7 (32-bit ARM) architecture support**
  - Modern Home Assistant installations primarily use 64-bit systems
  - Simplifies build and maintenance overhead
  - Reduces CI/CD build time by ~33%

**Supported architectures:**
- ✅ amd64 (x86-64)
- ✅ aarch64 (64-bit ARM)
- ❌ armv7 (32-bit ARM) - removed

**Impact:**
- Users on 32-bit ARM systems (Raspberry Pi 2, older devices) cannot use v1.4.0+
- Most modern systems (Raspberry Pi 3+, 4, 5) use aarch64 and are unaffected

**Updated files:**
- build.yaml - Removed armv7 base image
- config.yaml - Removed armv7 from arch list
- Dockerfile - Removed armv7 architecture cases
- renovate.json - Removed armv7 base image tracking
- Documentation - Updated to reflect amd64/aarch64 only

## 1.3.1

### 🔧 CI/CD Improvements - Enhanced Build Security & Testing

- **Two-stage CI/CD workflow**:
  - Test builds on pull requests (using `--test` flag, no publishing)
  - Production builds on version tags with image signing
  - Manual workflow dispatch with test-only option

- **Cosign image signing**: All published images now cryptographically signed
  - Enables verification of build chain integrity
  - Adds `id-token: write` permission for cosign
  - Follows Home Assistant Builder security best practices

- **Fixed Claude CLI PATH warning during Docker build**:
  - Set `PATH` before running installer to silence warnings
  - Warning was harmless (symlink + runtime PATH worked correctly)
  - Build output now cleaner without false-positive warnings

**Why this matters:**
- PRs are now validated with actual builds before merging
- Published images are cryptographically signed for security
- CI/CD follows Home Assistant's recommended two-stage workflow

**Technical details:**
- `test-build` job: Runs on PRs, uses `--test` flag (no registry push)
- `publish-build` job: Runs on tags, uses `--cosign` flag for signing
- Dockerfile: Sets PATH before Claude installer to prevent warnings

## 1.3.0

### 🚀 Major Change - Pre-Built Images via GitHub Container Registry

- **BREAKING: Now uses pre-built Docker images instead of local builds**
  - Images built in GitHub Actions (controlled environment)
  - Published to GitHub Container Registry (ghcr.io)
  - Fast installation (~30 seconds vs ~5 minutes)
  - Guaranteed correct dependency versions

**Why this change:**
- Home Assistant's local build system is fundamentally broken
- Ignores package-lock.json, ignores exact version pins
- Random build failures, slow builds, inconsistent results
- Pre-built images are standard practice for production HA add-ons

**What changed:**
- `build.yaml`: Now references `ghcr.io/owine/claude-terminal-prowine-{arch}`
- GitHub Actions: Builds images on version tags (v1.3.0)
- Dockerfile: Restored proper `npm ci` (runs in GHA, not HA)
- Removed bundled node_modules (no longer needed)

**User impact:**
- ✅ Much faster installation (download vs build)
- ✅ More reliable (no build failures)
- ✅ Automatic updates when new versions released
- ❌ Requires GitHub Container Registry access (free, public)

**For developers:**
- Images built automatically on `git push origin v1.3.0`
- Multi-arch support: amd64, aarch64, armv7
- Uses GitHub Actions build cache for speed

This is the **correct long-term solution** vs the v1.2.5 workaround
of bundling node_modules.

## 1.2.5

### 🔴 NUCLEAR OPTION - Bundle node_modules in Repository

- **CRITICAL: Pre-install node_modules to bypass broken HA build system**
  - Home Assistant's npm install is fundamentally broken
  - Ignores package-lock.json, ignores exact version pins
  - Installs http-proxy-middleware v2 despite explicit v3.0.5 pin
  - Even removing/re-adding repository doesn't clear cache

**What we tried (all failed):**
1. ✅ v1.2.3: Added package-lock.json - HA ignored it
2. ✅ v1.2.4: Pinned exact versions (no ^ semver) - HA ignored it
3. ✅ Changed slug to force fresh build - HA used old cache
4. ✅ Removed/re-added repository - HA still installed wrong versions

**Root Cause:**
Home Assistant's Docker build system has an aggressive npm cache or
pre-built image cache that CANNOT be bypassed by any conventional means.

**Nuclear Solution: Bundle node_modules (8.5MB)**
- Commit the entire node_modules directory with correct versions
- Skip `npm install` in Dockerfile entirely
- Guarantees correct dependencies regardless of HA build process
- Trade-off: Larger repository, but deterministic builds

**This is the final, last-resort fix.** If this doesn't work, the HA build
system is irreparably broken and would require switching to a different
deployment method entirely.

## 1.2.4

### 🔧 Critical Fix - Pin Exact Dependency Versions

- **CRITICAL: Removed semver ranges from package.json**
  - Changed `^5.2.1` → `5.2.1` (express)
  - Changed `^2.0.2` → `2.0.2` (multer)
  - Changed `^3.0.5` → `3.0.5` (http-proxy-middleware)

**Root Cause:**
- Home Assistant's build process was not using package-lock.json
- Even after removing/re-adding repository, HA installed wrong versions
- npm with semver ranges (`^3.0.5`) can resolve to different versions
- Without lockfile enforcement, npm installed http-proxy-middleware v2 instead of v3

**Impact:** v1.2.0-1.2.3 all failed to deploy correct dependencies despite:
- package-lock.json being committed (v1.2.3)
- Changing slug to force fresh build
- Completely removing and re-adding repository
- Multiple clean reinstalls

**Solution:** Pin exact versions in package.json as last resort
- Even if HA ignores package-lock.json, it MUST respect exact versions
- This guarantees correct dependency installation regardless of build environment

**This is the final fix** - exact versions ensure deterministic builds even when lockfile is ignored.

## 1.2.3

### 🔧 Build Fix - Missing Package Lockfile

- **CRITICAL: Added package-lock.json for deterministic builds**
  - Previous versions (1.2.0-1.2.2) failed to deploy updated dependencies
  - `npm install` in Docker build was resolving versions from scratch
  - Docker layer caching caused old dependency versions to be used
  - Added gitignore exception for `claude-terminal/image-service/package-lock.json`

**Root Cause:**
- `.gitignore` blanket-ignored all `package-lock.json` files
- Docker builds ran `npm install` without a lockfile
- This caused npm to install unpredictable versions or use cached layers with old dependencies (http-proxy-middleware v2 instead of v3)

**Impact:** v1.2.0-1.2.2 code changes were correct, but couldn't be deployed because:
- `util._extend` deprecation persisted (still using http-proxy-middleware v2)
- WebSocket upgrade handler existed but wasn't running (old code in container)
- Security fixes in multer v2 and express v5 weren't applied

**Fix:**
- Generated package-lock.json with correct versions (express 5.2.1, multer 2.0.2, http-proxy-middleware 3.0.5)
- Added gitignore exception to track the lockfile in version control
- **REBUILD REQUIRED:** `podman build --no-cache` to bypass Docker layer cache

This is a **critical build fix** - v1.2.0-1.2.2 will not work without rebuilding with this lockfile.

## 1.2.2

### 🔴 Critical Fix - WebSocket Upgrade Handler

- **CRITICAL: Fixed WebSocket proxying in http-proxy-middleware v3**
  - Added explicit `server.on('upgrade', terminalProxy.upgrade)` handler
  - WebSocket upgrade now properly forwarded to ttyd terminal
  - Fixes "illegal ws path: /terminal/ws" errors

**Root Cause:**
- http-proxy-middleware v3 requires explicit upgrade event handling
- The `ws: true` option alone is insufficient for WebSocket proxying
- Must call `proxy.upgrade` on the server's upgrade event

**Impact:** Without this fix, terminal WebSocket connections fail completely, preventing interactive terminal access.

**Technical Details:**
- Extracted proxy middleware to named constant for upgrade handler registration
- Server now properly handles HTTP → WebSocket protocol upgrade
- Added logging to confirm WebSocket handler is registered

This is a **critical hotfix** for v1.2.0 and v1.2.1 - WebSocket functionality was broken in both versions.

## 1.2.1

### 🐛 Bug Fix - WebSocket Error Handling

- **Fixed critical WebSocket proxy error**: TypeError when WebSocket upgrade fails
  - Error handler now properly checks if `res.status` exists before calling
  - WebSocket errors use `res.writeHead` for proper error responses
  - Prevents image service crash when WebSocket connection fails

**Technical Details:**
- http-proxy-middleware v3 has different error signatures for HTTP vs WebSocket
- WebSocket upgrade errors don't have Express's `res.status()` method
- Added defensive checks to handle both error types gracefully

This hotfix is required for v1.2.0 to work properly with WebSocket connections.

## 1.2.0

### 🛡️ Security - Critical Dependency Updates & Automation

- **Major dependency security updates**:
  - multer: 1.4.5-lts.2 → 2.0.2 (fixes 4 critical CVEs: CVE-2025-47935, CVE-2025-47944, CVE-2025-48997, CVE-2025-7338)
  - express: 4.18.2 → 5.2.1 (security improvements, CVE-2024-47764)
  - http-proxy-middleware: 2.0.6 → 3.0.5 (eliminates Node.js deprecation warnings)

- **Code modernization**:
  - Migrated http-proxy-middleware to v3 API (new event syntax, auto-stripping mount points)
  - Updated proxy configuration for compatibility with latest version
  - Eliminated `util._extend` deprecation warning

- **Automated dependency management**:
  - Added Renovate for automatic dependency updates
  - Smart auto-merge rules for patch updates
  - Security vulnerability alerts enabled
  - Tracks 25+ dependencies across npm, Docker, and GitHub Actions

- **CI/CD improvements**:
  - Fixed Claude Code Review workflow to support Renovate bot
  - GitHub Actions updated: actions/checkout v4 → v6
  - Improved automation reliability

### 🔧 Technical Details

- **Breaking dependency changes** (transparent to users):
  - Express v5: Stricter status code validation, removed `res.redirect('back')`
  - http-proxy-middleware v3: New event handler syntax, automatic path stripping
  - multer v2: Requires Node.js 10.16+ (already met by Alpine 3.23)

- **Renovate configuration**:
  - Auto-merge enabled for patch updates
  - Grouped minor updates for easy review
  - Individual PRs for major updates requiring careful review
  - Monthly lockfile maintenance

All changes are backward compatible for add-on users. Internal dependencies modernized with no breaking changes to add-on functionality.

## 1.1.0

### ✨ Feature - tmux Session Persistence & Menu Improvements

- **tmux session persistence**: Fixed using pattern from [ttyd#1396](https://github.com/tsl0922/ttyd/issues/1396)
  - tmux session created BEFORE ttyd starts (avoids nesting errors)
  - Sessions persist when navigating away from add-on
  - 50k line scroll history, mouse support, OSC 52 clipboard
- **Menu as home base**: When Claude exits, returns to menu
  - Renamed "Session Picker" to "Menu"
  - Added "Clear & restart session" option
  - "Drop to bash" exits menu permanently
- **Alpine 3.23 base image**: Updated from 3.19
  - ttyd: 1.7.4 → 1.7.7
  - libwebsockets: 4.3.2 → 4.3.5

## 1.0.1

### 🐛 Bug Fix - Revert tmux auto-session

- **Removed automatic tmux session management**: tmux was causing "sessions should be nested with care" errors when running inside ttyd's container environment
  - Session picker now launches Claude directly without tmux wrapper
  - tmux remains installed and available for manual use if desired
  - All session picker options (new, continue, resume, custom) work correctly

## 1.0.0

### 🎉 Initial Release - Personal Fork

Personal fork maintained by [@owine](https://github.com/owine).

**Built upon work from:**
- [heytcass/home-assistant-addons](https://github.com/heytcass/home-assistant-addons) - Original Claude Terminal add-on by Tom Cassady
- [ESJavadex/claude-code-ha](https://github.com/ESJavadex/claude-code-ha) - Enhanced fork by Javier Santos

**Integrated PRs from upstream:**
- [PR #46](https://github.com/heytcass/home-assistant-addons/pull/46) - tmux session persistence by Petter Sandholdt
- [PR #49](https://github.com/heytcass/home-assistant-addons/pull/49) - ha-mcp Home Assistant MCP integration by Brian Egge

### Current Features

- **Native Claude Code Installation**: Uses Anthropic's official installer (`curl -fsSL https://claude.ai/install.sh`)
- **tmux Session Persistence**: Terminal sessions survive navigation away from the add-on
  - Sessions created before ttyd to avoid nesting issues
  - Reconnect to existing sessions automatically
  - Press `Ctrl+B R` to respawn if Claude exits
  - 50k line scroll history, OSC 52 clipboard support
- **Home Assistant MCP Integration**: Natural language control of Home Assistant via [ha-mcp](https://github.com/homeassistant-ai/ha-mcp)
  - 97+ tools for entity control, automations, scripts, dashboards, history
  - Automatic authentication via Supervisor API
  - Enable/disable via `enable_ha_mcp` config option
- **Persistent Package Management**: Install packages that survive reboots with `persist-install`
- **Image Paste Support**: Upload images via paste, drag-drop, or button click
- **Voice Input**: Speech-to-text using Web Speech API
- **GitHub CLI**: Pre-installed `gh` with persistent authentication
- **Interactive Menu**: Home base for session management (returns after Claude exits)
- **Full Home Assistant API Access**: Supervisor, Core, and WebSocket APIs

### Technical Details

- Alpine Linux base with ttyd web terminal
- Multi-architecture support: amd64, aarch64, armv7
- Persistent storage in `/data` for credentials, packages, and images
- Native Claude binary installed to `~/.local/bin`
- uv package manager for ha-mcp execution

---

## Previous Version History (Fork)

<details>
<summary>Click to expand changelog from forked repositories</summary>

### From ESJavadex fork (2.0.x series)

- Native Claude Code installation (replaces npm)
- GitHub CLI pre-installed with persistent authentication
- Pre-installed Python libraries and system tools
- Git pre-installed in Docker image

### From heytcass original (1.0.x - 1.7.x series)

- Web-based terminal interface using ttyd
- Pre-installed Claude Code CLI
- OAuth authentication with Anthropic account
- Session picker with multiple launch modes
- Persistent package system (`persist-install`)
- Image paste support with drag-drop
- Voice input with Web Speech API
- Full Home Assistant API access
- Multi-architecture support

</details>
