# Claude Terminal Prowine for Home Assistant

An enhanced Home Assistant app that integrates Anthropic's Claude Code CLI with persistent package management and advanced features.

> **Unofficial project.** Not made, endorsed or supported by Anthropic, Home Assistant or the Open Home Foundation. Claude and Claude Code are trademarks of Anthropic PBC; Home Assistant is a trademark of the Open Home Foundation. Claude Code is proprietary software under Anthropic's own terms, not this project's MIT License. See [Third-Party Notices](https://github.com/owine/claude-terminal-home-assistant/blob/main/claude-terminal/THIRD_PARTY_NOTICES.md).

## Recommended Plugins

For an enhanced Claude Code experience with Home Assistant, we recommend installing the **Claude Home Assistant Plugins**:

**[https://github.com/ESJavadex/claude-homeassistant-plugins](https://github.com/ESJavadex/claude-homeassistant-plugins)**

These plugins provide Claude Code with specialized tools and context for Home Assistant development, including entity management, automation helpers, and more.

### Installation

Run this command inside Claude Terminal Prowine:

```bash
npx claude-plugins install @ESJavadex/claude-homeassistant-plugins/homeassistant-config
```

This creates a `CLAUDE.md` file in your Home Assistant config directory with context and instructions tailored for Home Assistant development.

## Fork Attribution

This project is a fork built upon work from two repositories:

| Repository | Author | Description |
|------------|--------|-------------|
| [heytcass/home-assistant-addons](https://github.com/heytcass/home-assistant-addons) | Tom Cassady ([@heytcass](https://github.com/heytcass)) | **Original** Claude Terminal app |
| [ESJavadex/claude-code-ha](https://github.com/ESJavadex/claude-code-ha) | Javier Santos ([@esjavadex](https://github.com/esjavadex)) | Enhanced fork with persistent packages |

**This fork:** [@owine](https://github.com/owine) - personal use

### Features from Upstream

- **Image Paste Support**: Paste (Ctrl+V), drop or pick (📎) a file, and its path is typed at the prompt for Claude. This fork extends it from images to any file
- **Persistent Package Management**: Install system and Python packages that survive reboots
- **Auto-install Configuration**: Configure packages to auto-install on startup
- **Native Claude Installation**: Uses Anthropic's official installer
- **GitHub CLI**: Pre-installed with persistent authentication

This project maintains the same MIT license as the original.

## Installation

To add this repository to your Home Assistant instance:

1. Go to **Settings** → **Apps** → **App Store**
2. Click the three dots menu in the top right corner
3. Select **Repositories**
4. Add the URL: `https://github.com/owine/claude-terminal-home-assistant`
5. Click **Add**

Then install the **Claude Terminal Prowine** app and start it. See [DOCS.md](claude-terminal/DOCS.md#installation) for the full step-by-step install and first-run guide.

## Apps

### Claude Terminal Prowine

A web-based terminal interface with Claude Code CLI pre-installed and enhanced package management. This app provides a terminal environment directly in your Home Assistant dashboard, allowing you to use Claude's powerful AI capabilities for coding, automation, and configuration tasks.

#### Core Features
- Web terminal access through your Home Assistant UI
- Pre-installed Claude Code CLI that launches automatically
- Direct access to your Home Assistant config directory (`/config`)
- Works with zero configuration out of the box (uses OAuth), with optional settings available
- **Install as App (PWA)**: Add to your iOS/Android home screen for quick access
- Access to Claude's complete capabilities including:
  - Code generation and explanation
  - Debugging assistance
  - Home Assistant automation help
  - Learning resources

#### Enhanced Features (Pro)
- **File Uploads from the Terminal**: Paste (Ctrl+V), drop or pick (📎) any file; small images go to `/data/images`, everything else to the `/config/uploads` inbox
  - Lightweight service (~10MB RAM, ARM-compatible)
  - JPEG, PNG, GIF, WebP and SVG images up to 10 MB go to `/data/images/`; HEIC photos, bigger images and every other type go to the inbox, up to `upload_max_mb` (25 MB by default)
  - Paths are typed at the prompt, quoted where needed, without pressing Enter
  - Perfect for OCR, image analysis, screenshot debugging, or any file you want Claude to read
- **Files Sidebar**: Browse and preview `/config`, upload files into it (an inbox by default, or a folder you pick), download files and folders (as zips), list recently changed files, insert a file's path at the prompt, and run `ha core check`
- **Persistent Package Management**: Install packages that survive container restarts
- **Auto-install Packages**: Configure APK and pip packages to auto-install on startup
- **Python Virtual Environment**: Isolated Python environment for packages
- **Simple Commands**: Use `persist-install` for easy package management
- **Unrestricted Mode**: Option to run Claude with `--dangerously-skip-permissions` for full file access

#### Configuration Options

The app works with zero configuration out of the box. Optional settings include auto-launch, unrestricted mode, the bundled ha-mcp server, Home Assistant Core's MCP server, working directory, OAuth token, tmux mouse mode, npm cache persistence, uploaded-image retention, persistent APK/pip packages, and Docker access with optional buildx. See the [full options reference in DOCS.md](claude-terminal/DOCS.md#options).

[Documentation](claude-terminal/DOCS.md)

## Community Tools

Tools built by the community to enhance Claude Terminal:

- **[ha-ws-client-go](https://github.com/schoolboyqueue/home-assistant-blueprints/tree/main/scripts/ha-ws-client-go)** by [@schoolboyqueue](https://github.com/schoolboyqueue) - Lightweight Go CLI for Home Assistant WebSocket API. Gives Claude direct access to entity states, service calls, automation traces, and real-time monitoring. Single binary, no dependencies.

## Support

If you have any questions or issues with this app, please create an issue in this repository.

## Credits

- **Original Creator:** Tom Cassady ([@heytcass](https://github.com/heytcass)) - Created the initial Claude Terminal app
- **Enhanced By:** Javier Santos ([@esjavadex](https://github.com/esjavadex)) - Added persistent package management and enhancements

**Integrated Contributions:**
- Petter Sandholdt ([@petterl](https://github.com/petterl)) - tmux session persistence ([PR #46](https://github.com/heytcass/home-assistant-addons/pull/46))
- Brian Egge ([@brianegge](https://github.com/brianegge)) - ha-mcp Home Assistant MCP integration ([PR #49](https://github.com/heytcass/home-assistant-addons/pull/49))
- Neil Sleightholm - terminal reconnect, viewport fit and window bar, ported from [claude-code-ha](https://github.com/ESJavadex/claude-code-ha)
- Thomas Maimann Andersen - terminal text size, ported from [claude-code-ha](https://github.com/ESJavadex/claude-code-ha)
- Eifel-Joe - Ctrl+C guard and PATH order, adapted from [Claude Workbench](https://github.com/Eifel-Joe/claude-workbench)

This app was created and enhanced with the assistance of Claude Code itself!

## License

This repository is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

That license covers this project's own code. Claude Code and the other software in the container image keep their own licenses: see [Third-Party Notices](https://github.com/owine/claude-terminal-home-assistant/blob/main/claude-terminal/THIRD_PARTY_NOTICES.md).
