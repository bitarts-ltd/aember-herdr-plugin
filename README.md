# Aember for Herdr

[Aember](https://aember.app) is a native Mac code editor that records every change to your project, saved or not, and who made it: you, or which agent's session. When one agent gets a change wrong, you take out just that change, in every file it touched, and keep everything after it.

This plugin connects [Herdr](https://herdr.dev) to Aember:

- **Open in Aember.** From any pane, opens the pane's project in Aember, or, with text selected that names a file (`src/app.swift`, `src/app.swift:42`, `src/app.swift:42:7`), that file at that line.
- **Opens links in Aember.** Control-click a `file://` link an agent or tool prints (with `#L42` or `:42` for a line), or an `aember://` link from Aember's own tools, and it opens in Aember instead of nowhere.
- **Opens the project when an agent starts.** When Herdr sees an agent start in a pane, the pane's project opens in Aember, behind Herdr, if it's in Aember's Open Recent. Agents started in scratch folders open nothing.
- **Shows what Aember knows in the sidebar.** Each agent's row shows the project open in Aember, how many files that agent changed through Aember, and how many files have unsaved changes (which the agent's builds and tests don't see), like `Aember: site · 5 files · 2 unsaved`.
- **Shows the agent's last change.** One action opens the last change the pane's agent made, in Aember's History, where you can undo it.

## You need

- A Mac with macOS 15 or later, on Apple silicon.
- [Aember](https://aember.app/download) 1.0.6 or later, running. Opening files, projects and links is free. The sidebar, opening projects when agents start, and the agent's changes come from Aember's server, which needs a license ($15, once) or the free two-week trial.
- [Herdr](https://herdr.dev) 0.9.5 or later.
- For "files the agent changed": an agent whose edits Aember can tell apart, which means Claude Code with [Aember's Claude Code plugin](https://github.com/bitarts-ltd/aember-claude-plugin), or Codex, GitHub Copilot or Gemini CLI with Aember's hooks (Aember > Settings > Agents > Hooks). For other agents the row counts the files any agent changed in the project since that agent started. With Claude Code plugin 3.0.0 or later, or Aember's hooks installed again from a version of Aember whose History aember-server keeps, files the agent's shell commands changed (`sed -i`, a generator, `git checkout`) count too: History credits them to the agent as probably its own.

## Install

```bash
herdr plugin install bitarts-ltd/aember-herdr-plugin
```

To pin a version, add `--ref v1.1.0`.

Herdr doesn't let plugins choose keys, so bind Open in Aember yourself, in Herdr's `config.toml` (`prefix+e` is Herdr's own scrollback editor, so `prefix+a` is suggested):

```toml
[[keys.command]]
key = "prefix+a"
type = "plugin_action"
command = "bitarts.aember.open"
description = "open in Aember"

[[keys.command]]
key = "prefix+shift+a"
type = "plugin_action"
command = "bitarts.aember.changes"
description = "agent's last change in Aember"
```

Without a key, run them with `herdr plugin action invoke bitarts.aember.open`.

## The sidebar

With no setup, the facts show in place of Herdr's "idle" and "done" text on the agent's row. To show them in rows of your own instead, add the plugin's tokens to `[ui.sidebar.agents]` in Herdr's `config.toml`, and turn the labels off (below):

```toml
[ui.sidebar.agents]
rows = [
  ["state_icon", "workspace", "tab"],
  ["agent", "$aember_project"],
  ["$aember_files", "$aember_unsaved"],
]
```

| Token | Example |
|---|---|
| `$aember_project` | `site` |
| `$aember_files` | `5 files` (`5 files by agents` for an agent Aember can't tell apart) |
| `$aember_unsaved` | `2 unsaved`, only when there are any |

A row is refreshed each time its agent's status changes, so it's current when the agent goes idle or finishes. The facts expire after 15 minutes without a refresh, and go at the next refresh once Aember quits.

## Options

Options go in a file named `config` in the plugin's config folder, which `herdr plugin config-dir bitarts.aember` prints, one `key=value` per line:

| Option | Default | What it does |
|---|---|---|
| `open_projects` | `on` | Opens a pane's project in Aember when an agent starts in it, if it's in Aember's Open Recent. |
| `sidebar` | `on` | Shows Aember's facts on agents' sidebar rows. |
| `state_labels` | `on` | Shows them in place of the idle and done text. `off` leaves only the tokens. |
| `aember_app` | empty | An Aember.app to open things with instead of the installed one. |

## Try it

1. In a pane in a git repository, press your Open in Aember key: the project opens in Aember.
2. Select `README.md:3` in a pane's output and press it again: the file opens at line 3.
3. Start Claude Code (with Aember's Claude Code plugin) in a project in Aember's Open Recent: it opens behind Herdr. Ask Claude to change something, and when it goes idle its row shows `Aember: project · 1 file`.
4. Press your key for the agent's last change: Aember shows it in History, with Undo This Change.

## What the plugin runs

`herdr-plugin.toml` runs `scripts/aember-herdr` (bash) for the actions, for Control-clicks on `file://` and `aember://` links, and when Herdr detects an agent or an agent's status changes. The script:

- asks Herdr's CLI (`$HERDR_BIN_PATH`) for the pane's folder and its foreground process, and reports the sidebar facts with `herdr pane report-metadata`;
- opens files and projects with Aember's `aember` command if installed (Aember > Install Command Line Tool…), else with `open` and an `aember://open` URL;
- finds Aember's server from the file Aember writes while it runs (`~/Library/Application Support/Aember/agent-server.json`: port, process id and token), and asks it with `curl`, on 127.0.0.1 only: `POST /agents/session-start` with the pane's folder and the agent's name, and `GET /agents` with the pane's folder, the agent's process id and when it started. The token is passed to `curl` in a header file, never on its command line.

It has no build step, installs nothing, fetches nothing and runs nothing in the background. `tests/run-tests.sh` tests it against a stand-in for Aember's server.

## Privacy

The plugin talks only to Aember and Herdr, on your Mac. What Aember tells it (the project's name, counts of files) goes only to Herdr's sidebar. See Aember's [privacy policy](https://aember.app/privacy/).

## Support

Report problems at [github.com/bitarts-ltd/aember-herdr-plugin/issues](https://github.com/bitarts-ltd/aember-herdr-plugin/issues). Aember's help is at [aember.app/help](https://aember.app/help/).

## License

MIT. See [LICENSE](LICENSE).
