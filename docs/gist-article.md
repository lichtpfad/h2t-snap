# h2t-snap: Eyes and Hands for AI Agents on the Desktop

AI agents have conquered the browser. Playwright, Puppeteer, Selenium — pick your weapon and your agent can see, click, and type on any web page. But ask your agent to click a button in Photoshop, Houdini, or Excel — and it's blind.

**h2t-snap** solves this. One 17 MB executable that gives any AI agent the ability to capture screenshots and interact with any desktop application on Windows.

No Python. No dependencies. No cloud API. Download, put in PATH, done.

## The Problem Nobody Talks About

The AI agent ecosystem has a massive blind spot: **desktop software**.

- **Playwright** handles browsers brilliantly — but your agent can't see Photoshop through it.
- **Anthropic's Computer Use** requires a Linux VM in the cloud — latency in seconds, costs per action.
- **OpenAI Operator** is cloud-only, consumer-focused, and you don't control it.

Meanwhile, millions of professionals use desktop applications daily: creative tools (Photoshop, After Effects, Houdini, TouchDesigner), business software (Excel, 1C, SAP), engineering tools (AutoCAD, SolidWorks), and countless niche apps that will never have a web version.

If your AI agent can't see these applications, it can't help with them.

## The Solution: 4 Commands

```bash
# What's running?
h2t-snap list --filter "Photoshop"
# → [{"hwnd": 12345, "title": "Adobe Photoshop 2025 — portrait.psd", ...}]

# Take a screenshot
h2t-snap capture --hwnd 12345 --json
# → {"path": "C:\\...\\snap_20260328.png", "width": 2560, "height": 1440}

# Click where the model says
h2t-snap click --hwnd 12345 --x 450 --y 320

# Verify the result
h2t-snap capture --hwnd 12345
```

That's it. The agent sees the screenshot (any multimodal model — Claude, GPT-4o, Gemini), decides where to click, and verifies the result. The loop:

```
capture → model sees → click/type → capture (verify) → repeat
```

## What Makes It Different

**Background capture.** h2t-snap uses the Windows PrintWindow API to capture windows even when they're behind other windows. No need to bring the app to the foreground, no need to clear the screen. Your agent works silently.

**Works with GPU-rendered applications.** Unlike screen-region capture tools that struggle with OpenGL and Vulkan surfaces, PrintWindow with `PW_RENDERFULLCONTENT` correctly captures hardware-accelerated content — 3D viewports in Houdini, real-time rendering in TouchDesigner and Unreal Engine, GPU-composited UI in DaVinci Resolve. If the app renders it, h2t-snap captures it.

**<100ms latency.** Screenshot to disk in under 100 milliseconds. No network round-trip, no API call, no VM spin-up. The bottleneck is your model's inference time, not the tool.

**17 MB, zero dependencies.** Single `.exe` compiled with PyInstaller. No Python runtime, no Node.js, no Docker. Download and run.

**Structured output.** `--json` flag returns machine-readable metadata. Exit codes (0-4) let agents handle errors programmatically. `list` outputs a JSON array of all windows with handles and coordinates.

**Auto-cleanup.** Screenshots are ephemeral — saved to `%TEMP%/h2t-snap/` and automatically deleted after 30 minutes. Your disk won't fill up.

## Real-World Use Case: DCC Automation

I built h2t-snap because I needed AI agents to automate TouchDesigner and Houdini — professional creative software with complex UIs that have no web interface and limited scripting APIs for UI interaction.

The workflow:

```bash
# Agent creates a node via TD's Python API
h2t td eval "op('/project1').create(noiseTOP, 'noise1')"

# Agent checks what happened visually
h2t-snap capture --title "TouchDesigner" --json

# Agent sees nodes are overlapping, clicks to reposition
h2t-snap click --title "TouchDesigner" --x 300 --y 200 --ctrl  # Ctrl+click to select

# Agent verifies the layout
h2t-snap capture --title "TouchDesigner"
```

This works for any desktop application. Replace "TouchDesigner" with "Excel", "Photoshop", or "1C Accounting" — the workflow is the same.

## Full Interaction Toolkit

Beyond basic clicks, h2t-snap supports the interactions agents actually need:

| Command | What it does | Focus mode |
|---------|-------------|------------|
| `click` | Left click | Background |
| `dclick` | Double click | Background |
| `rclick` | Right click (context menus) | Background |
| `mclick` | Middle click (pan in 3D viewports) | Background |
| `type` | Click + type text | Foreground |
| `hover` | Mouse hover (tooltips) | Background |

Modifier keys `--ctrl` and `--shift` work with any click command — essential for professional software where Ctrl+click means "add to selection" and Shift+click means "range select".

## Integration with AI Agents

### Claude Code

```json
// .claude/settings.json
{
  "permissions": {
    "allowedTools": ["Bash(h2t-snap*)"]
  }
}
```

One line — and your Claude Code agent can capture and interact with any desktop app without permission prompts.

### Any Agent Framework

h2t-snap is a CLI tool. If your agent can run a shell command, it can use h2t-snap:

```python
import subprocess, json

# Capture
result = subprocess.run(
    ["h2t-snap", "capture", "--title", "Photoshop", "--json"],
    capture_output=True, text=True
)
screenshot = json.loads(result.stdout)["path"]

# Send to vision model, get coordinates back, then:
subprocess.run(["h2t-snap", "click", "--title", "Photoshop", "--x", "450", "--y", "320"])
```

Works with LangChain, CrewAI, AutoGen, custom agents — anything that can call `subprocess.run`.

## Comparison

| | h2t-snap | Playwright | Computer Use |
|---|---|---|---|
| **Target** | Desktop apps | Browsers | Full desktop |
| **Install** | Download 17 MB .exe | npm + browsers (~200 MB) | Cloud API |
| **Latency** | <100ms | ~500ms | seconds |
| **Cost** | Free | Free | API tokens per action |
| **Background capture** | Yes | N/A | No |
| **OS** | Windows (macOS planned) | Cross-platform | Linux VM |
| **Dependencies** | None | Node.js | API key + VM |

## Get Started

```bash
# 1. Download from GitHub Releases
# https://github.com/lichtpfad/h2t-snap/releases

# 2. Add to PATH

# 3. Try it
h2t-snap list
h2t-snap capture --screen --json
```

30 seconds from download to first screenshot.

**GitHub:** [github.com/lichtpfad/h2t-snap](https://github.com/lichtpfad/h2t-snap)

---

*h2t-snap is part of the [Hou2Touch AI](https://github.com/lichtpfad) platform — tools for AI-driven automation of creative software. Built by a solo developer + Claude Code.*
