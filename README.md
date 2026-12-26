# drive-my-chrome

A [Claude Code](https://claude.com/claude-code) skill that lets Claude work in a Chrome window you are logged in to,
instead of a blank automated browser. You sign in to your sites once in a separate Chrome profile, and Claude can use
those sessions from then on.

Windows only: the launcher is a PowerShell script. You need Google Chrome, Node.js (for `npx`) and Claude Code.

## Setup

1. Clone the repo into your skills folder. The folder name matters:

   ```
   git clone https://github.com/rasmus8484/drive-my-chrome "$HOME/.claude/skills/drive-my-chrome"
   ```

2. Register the MCP server that talks to Chrome:

   ```
   claude mcp add chrome-attached -s user -- npx -y chrome-devtools-mcp@1.1.1 --browserUrl http://127.0.0.1:9222
   ```

3. Start the debug Chrome and sign in to the sites you want Claude to use:

   ```
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/drive-my-chrome/scripts/start-debug-chrome.ps1"
   ```

4. Start Claude Code, or restart it if it was already running. `claude mcp list` should show `chrome-attached` as
   connected.

Run these in PowerShell or Git Bash, not `cmd`.

## Use

Start the debug Chrome **before** Claude Code: the MCP server connects when a session starts. Then ask for something
like "use my browser session to open <site> and check X", or type `/drive-my-chrome`.

The debug Chrome has its own profile (`chrome-debug-profile` in your home folder), so it runs next to your normal
Chrome and keeps its logins between launches.

## Codex (untested)

The skill is written for Claude Code, but Codex uses the same `SKILL.md` format and also supports MCP servers, so it
should work there too. These steps follow Codex's docs and have not been tried:

1. Clone the repo into Codex's skills folder:

   ```
   git clone https://github.com/rasmus8484/drive-my-chrome "$HOME/.agents/skills/drive-my-chrome"
   ```

2. Register the MCP server:

   ```
   codex mcp add chrome-attached -- npx -y chrome-devtools-mcp@1.1.1 --browserUrl http://127.0.0.1:9222
   ```

3. Start the debug Chrome yourself, in a normal PowerShell window. Codex's Windows sandbox may block the launcher or
   close Chrome again when the command ends:

   ```
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.agents/skills/drive-my-chrome/scripts/start-debug-chrome.ps1"
   ```

4. Start Codex, then type `$` and pick `drive-my-chrome`, or find it with `/skills`. Codex may not pick it by itself.

`SKILL.md` mentions a few things that only exist in Claude Code: `ToolSearch`, `claude mcp list` and the
`~/.claude/skills` path. In Codex, skip `ToolSearch`, use `codex mcp list`, and use the `~/.agents/skills` path.

To remove it: `codex mcp remove chrome-attached`, then delete `~/.agents/skills/drive-my-chrome`.

## Security

While the debug Chrome is open, any program on your computer that can reach `127.0.0.1:9222` can control it without a
password, including every site you are signed in to there. Sign in only to what you need, close the window when you are
done, and don't use this on a shared computer.

## Remove

```
claude mcp remove chrome-attached -s user
```

Then delete `~/.claude/skills/drive-my-chrome` and `~/chrome-debug-profile` (that one holds your logins).
