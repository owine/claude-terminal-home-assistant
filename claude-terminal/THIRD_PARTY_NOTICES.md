# Third-Party Notices

The [MIT License](https://github.com/owine/claude-terminal-home-assistant/blob/main/LICENSE)
covers this repository's own code. The published container image also contains
software by others, and each part keeps its own license. The image's `MIT` label
describes this app's code, not everything inside the image.

## Trademarks and affiliation

This is an independent, unofficial community project. It is not made, endorsed,
sponsored or supported by Anthropic, Home Assistant, the Open Home Foundation or
Nabu Casa.

- Claude, Claude Code and Anthropic are trademarks of Anthropic PBC.
- Home Assistant and its logo are trademarks of the Open Home Foundation.
- Other product names belong to their respective owners and are used only to say
  what this app works with.

## Claude Code

Claude Code is proprietary software: © Anthropic PBC. All rights reserved. It is
**not** covered by this repository's MIT License. The image contains the binary
as Anthropic publishes it, unmodified and checked against Anthropic's SHA256
checksum.

Your use of it is between you and Anthropic, under the
[Commercial Terms](https://www.anthropic.com/legal/commercial-terms) or the
[Consumer Terms](https://www.anthropic.com/legal/consumer-terms), depending on
your account. You sign in with your own account, API key or provider credential,
and your usage is billed to you. See
[Claude Code's legal page](https://code.claude.com/docs/en/legal-and-compliance).

## Upstream projects

This app is a fork, and also includes later code ported from related forks. All
of them use the MIT License.

| Project | Author |
|---------|--------|
| [heytcass/home-assistant-addons](https://github.com/heytcass/home-assistant-addons) | Tom Cassady |
| [ESJavadex/claude-code-ha](https://github.com/ESJavadex/claude-code-ha) | Javier Santos and contributors, among them Neil Sleightholm and Thomas Maimann Andersen |
| [Eifel-Joe/claude-workbench](https://github.com/Eifel-Joe/claude-workbench) | Eifel-Joe |

## Software installed by the Dockerfile

| Component | License |
|-----------|---------|
| [Home Assistant base image](https://github.com/home-assistant/docker-base) | Apache-2.0 (its Alpine packages have their own) |
| [Home Assistant CLI](https://github.com/home-assistant/cli) | Apache-2.0 |
| [GitHub CLI](https://github.com/cli/cli) | MIT |
| [uv](https://github.com/astral-sh/uv) | Apache-2.0 or MIT |
| [ha-mcp](https://github.com/homeassistant-ai/ha-mcp) | MIT |
| [ttyd](https://github.com/tsl0922/ttyd) | MIT |
| [tmux](https://github.com/tmux/tmux) | ISC |
| [Node.js](https://nodejs.org/) | MIT |
| [npm](https://www.npmjs.com/) | Artistic-2.0 |
| [Python](https://www.python.org/) | PSF-2.0 |
| [Bash](https://www.gnu.org/software/bash/), [nano](https://www.nano-editor.org/) | GPL-3.0-or-later |
| [GNU Wget](https://www.gnu.org/software/wget/) | GPL-3.0-or-later with OpenSSL exception |
| [Git](https://www.git-scm.com/) | GPL-2.0-only |
| [tree](https://oldmanprogrammer.net/source.php?dir=projects/tree) | GPL-2.0-or-later |
| [Vim](https://www.vim.org/) | Vim |
| [curl](https://curl.se/) | curl |
| [jq](https://jqlang.github.io/jq/), [yq](https://github.com/mikefarah/yq) | MIT |
| Python packages from Alpine: aiohttp, Requests | Apache-2.0 |
| Python packages from Alpine: Beautiful Soup, pip, PyYAML | MIT |

This table lists what the Dockerfile installs by name. License files are in the
image as follows:

- **This app, GitHub CLI, uv and Home Assistant CLI:** in `/usr/share/licenses/`.
- **Alpine packages:** `apk info --license <package>` prints a package's license.
  They are Alpine's own builds, unmodified, including the GPL and LGPL ones.
  Alpine publishes the build recipes, with links to the sources, at
  [gitlab.alpinelinux.org/alpine/aports](https://gitlab.alpinelinux.org/alpine/aports).
- **npm packages:** license files are in `/opt/wrapper/node_modules/<package>/`.
- **ha-mcp's Python packages:** license files are in each `*.dist-info` folder
  under `/opt/ha-mcp/.venv/lib/`.

Packages you add yourself, for example with `persist-install`, are not part of
the image and come under their own licenses.

If you hold rights in something here and think it is credited or used wrongly,
please [open an issue](https://github.com/owine/claude-terminal-home-assistant/issues).
