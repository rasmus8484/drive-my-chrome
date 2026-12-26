---
name: drive-my-chrome
description: >-
  Use this whenever the user wants Claude to act inside their OWN logged-in
  Chrome: tasks that need their real authenticated browser session rather than a
  fresh, blank browser. Trigger for things like "drive my chrome window", "use my
  browser session", "log into my <site> account in the browser", "open my
  <portal> and check X", or any page behind the user's own login. Also trigger
  when the user mentions the "chrome-attached" server, the "debug Chrome", or
  port 9222. Do NOT use for public pages that need no login (fetch those
  directly) or for throwaway browser testing (use a blank browser).
---

# Drive My Chrome

Lets Claude control the user's **logged-in** Chrome via the `chrome-attached`
MCP server, instead of a blank automated browser. The user signs in once in a
dedicated debug profile; from then on Claude can operate that authenticated
session, and, unlike the Claude-in-Chrome extension,
there's **no glowing border/cursor overlay**, because this drives Chrome over
the DevTools protocol rather than from inside the page.

## How the pieces fit (read this first)

Three things must line up, and two of them are non-obvious:

1. **A debug Chrome must be running on port 9222**, launched on a dedicated
   profile so its `--remote-debugging-port` flag actually takes effect. The
   bundled `scripts/start-debug-chrome.ps1` handles this.
2. **The `chrome-attached` MCP server connects at *session startup*.** It is
   registered once with `claude mcp add` (see README.md) and points at
   `http://127.0.0.1:9222`.
   If Chrome wasn't on 9222 when this Claude Code session began, the server
   will be disconnected for the whole session: launching Chrome later does
   **not** retroactively connect it. So the reliable order is: **start the
   debug Chrome → then start (or restart) Claude Code.**
3. **The `mcp__chrome-attached__*` tools are deferred.** They appear by name
   but their schemas aren't loaded until you fetch them with `ToolSearch`.

## Keeping context small

Every screenshot stays in the conversation as an image (roughly 1,000 to 1,600
tokens each) for the rest of the session, so a browsing task can fill the
context fast. None of the rules below remove a capability: screenshots are
still there whenever the question is visual.

**1. Delegate multi-step browsing to a subagent.** If the task will take more
than a few page loads (clicking through a site, reading several pages,
filling a long form), spawn a `general-purpose` agent with the task and these
instructions (it has the same `chrome-attached` tools, it must load them with
`ToolSearch` itself). Its snapshots and screenshots stay in its own context;
only its answer comes back. Tell it exactly what to return (the facts, quotes
or file paths you need) so nothing has to be re-fetched. Drive the browser
directly only for a quick one or two step look, or when the user wants to
watch step by step.

**2. Pick the cheapest tool that answers the question:**

| Need | Use |
|---|---|
| Read text on the page | `evaluate_script` returning `innerText` of the relevant element (e.g. `document.querySelector('main').innerText`), not the whole body when a narrower container exists |
| Find something to click or fill | `take_snapshot` (text a11y tree with uids; leave `verbose` off) |
| Large page you only need parts of | `take_snapshot` / `evaluate_script` with `filePath`, then `Grep` / `Read` the parts you need |
| Genuinely visual question (layout, chart, image, "how does it look") | `take_screenshot`, clipped to the element via `uid`, `format: "jpeg"`, `quality` around 60, never `fullPage` unless the whole page is the question |
| Keep a record of a page without looking at it | `take_screenshot` with `filePath` (nothing enters context) |

**3. PDFs: get the file, not pictures of it.** Chrome's PDF viewer has no DOM
text, but the file itself is reachable with the user's cookies. Fetch it as
base64 in the page and write the result to disk instead of returning it
inline:

```js
async () => {
  const r = await fetch(location.href, { credentials: 'include' });
  const b = new Uint8Array(await r.arrayBuffer());
  let s = ''; for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode(...b.subarray(i, i + 0x8000));
  return btoa(s);
}
```

Call it with `evaluate_script` and `filePath` set to a file in the scratchpad.
The tool saves the return value as a JSON string and forces a `.json`
extension (`out.b64` becomes `out.json`; use the path it reports). Decode it:

```bash
python -I -c "import json,base64,sys;open(sys.argv[2],'wb').write(base64.b64decode(json.load(open(sys.argv[1]))))" out.json out.pdf
```

Then read the PDF from disk (the `Read` tool, or a PDF skill if one is installed). Fall back to page screenshots only for scanned PDFs with no
text layer, and then screenshot just the pages you need.

## Workflow

### Step 1: Make sure the debug Chrome is running

Run the bundled launcher (it's a no-op if the port is already live, so it's
safe to run anytime). The command works from both Bash and PowerShell:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/drive-my-chrome/scripts/start-debug-chrome.ps1"
```

Optionally open straight to a page:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/skills/drive-my-chrome/scripts/start-debug-chrome.ps1" -Url https://example.com
```

The profile (`chrome-debug-profile` in the user's home folder) is persistent, so the
user's login survives across launches. If a page shows signed-out, the user
just needs to sign in once in that window.

### Step 2: Confirm `chrome-attached` is connected

The MCP only attaches at session start. Check whether it's live before relying
on it, e.g. run `claude mcp list` and look for
`chrome-attached … ✓ Connected`, or just try Step 3 and see if the tools work.

If it's **disconnected** because Chrome wasn't up when the session started:
tell the user the honest situation: the debug Chrome is now running, but
Claude Code needs to be **restarted** (or the MCP server reconnected) for
`chrome-attached` to attach to it. There's no way to force-attach it mid-session
from Claude's side.

### Step 3: Load the tools, then drive

Fetch the schemas you need, then use them:

```
ToolSearch: select:mcp__chrome-attached__list_pages,mcp__chrome-attached__navigate_page,mcp__chrome-attached__take_snapshot,mcp__chrome-attached__click,mcp__chrome-attached__type_text
```

Start with `list_pages` to see what's open and confirm you're driving the right
window. Then `navigate_page`, `take_snapshot` (prefer snapshots over
screenshots: they're the a11y tree with element uids for clicking), `click`,
`type_text`, etc., following "Keeping context small" above. For a **PDF**
opened in Chrome's viewer, use the fetch-to-file approach from that section
rather than screenshotting pages.

## Security note (state it, don't bury it)

While the debug Chrome is open and signed in, **any local process that can reach
`127.0.0.1:9222` gets full, unauthenticated control of that session**, Claude
included. That's fine on the user's own machine, but: close the window when
done, and never leave it running on a shared/untrusted machine. The exposure is
scoped to whatever the user is signed into in that profile.

## Teardown

- Close the debug Chrome window to kill the port.
- To remove the whole setup: `claude mcp remove chrome-attached -s user`.
