# Career agent

Write applications for spring weeks, insight programmes, internships,
placements, graduate roles and research positions, in any industry, with
Claude. It works from your own facts and in your own voice, keeps your
application tracker up to date from Gmail, and needs nothing installed but
Claude (Claude Code in the terminal, or the Code tab in the Claude app).

## Install with Claude

Open Claude Code (or a new session in the Code tab of the Claude app) in
your home folder, or any folder you like, and paste this one line:

```
Follow the "Instructions for Claude" at https://raw.githubusercontent.com/JLiu1206/career-agent-template/main/README.md to install the career agent into this folder. Don't use git.
```

Claude reads the instructions below, installs it into a folder called
`career-agent` inside the folder you opened, and tells you what to type
next. It asks your permission a few times while it downloads and unpacks:
choose **Yes** each time.

## Instructions for Claude

You are installing this template for a student. Follow these steps exactly.

1. Don't use git or the GitHub CLI (`gh`), not even to look at the
   repository, and don't run anything else from it during the install.
   Many students' computers have neither.
2. Install into a folder named `career-agent` inside the current folder.
   Don't ask where else to put it: the student chose this folder.
   If `career-agent` already exists, stop and ask the student what to do.
   If they choose another folder name, use it in place of `career-agent`
   in steps 5 and 6.
3. Download the ZIP of the `main` branch:
   - Mac or Linux:
     `curl -fsSL -o career-agent.zip https://github.com/JLiu1206/career-agent-template/archive/refs/heads/main.zip`
   - Windows (PowerShell):
     `$ProgressPreference='SilentlyContinue'; Invoke-WebRequest -UseBasicParsing -Uri https://github.com/JLiu1206/career-agent-template/archive/refs/heads/main.zip -OutFile career-agent.zip`
4. Unpack it:
   - Mac or Linux: `unzip -q career-agent.zip`
   - Windows: `Expand-Archive -Path career-agent.zip -DestinationPath .`
5. Rename `career-agent-template-main` to `career-agent`, then delete
   `career-agent.zip`:
   - Mac or Linux: `mv career-agent-template-main career-agent && rm career-agent.zip`
   - Windows: `Rename-Item career-agent-template-main career-agent; Remove-Item career-agent.zip`
6. Tell the student the next step, word for word:
   - In the terminal: "Type `/cd career-agent`, accept the prompt that asks
     whether you trust the folder, then type `/start`."
   - In the Claude app: "Start a new session, choose the `career-agent`
     folder, then type `/start`."

If the download fails, tell the student to use **Install by ZIP** below.

## Install by ZIP

1. On this page, click **Code**, then **Download ZIP**.
2. Unzip it (double-click on a Mac; right-click, then **Extract All** on
   Windows). Rename the folder to `career-agent` and move it to your home
   folder. On Windows, **Extract All** puts the real folder inside another
   one with the same name: the inner folder, the one that holds
   `README.md`, is the one to rename and move.
3. Open Claude in that folder: in the terminal, `cd career-agent` then
   `claude`; in the Claude app, start a new session and choose the folder.
4. Type `/start`.

## First run: `/start`

`/start` walks you through seven short steps, about 15 minutes in all, and
asks before it saves anything:

1. **Your computer.** Checks Claude is in the right folder.
2. **Gmail.** Opens Claude's connectors page so you can connect Gmail
   (read-only), then checks it's the account you apply from.
3. **Quick questions.** What you're applying for, and when your season
   started.
4. **Your tracker.** Finds your application emails and proposes a tracker.
   You approve it.
5. **Your documents.** Opens the `inbox` folder. Drag in your CV and
   anything you've written for applications before.
6. **Your profile and voice.** A few questions, then summaries of your
   profile, stories and writing style to approve.
7. **Your first draft.** The exact `/apply` command to try.

If you stop halfway, type `/start` again later. It carries on where you
left off.

## Commands

| Command | What it does |
|---|---|
| `/start` | Setup, or carry on with setup. Also offers to update your profile when your CV changes. |
| `/sync` | Refresh your tracker from Gmail. Shows the changes and asks before writing them. |
| `/apply` | Draft one application: an answer, cover letter, statement, interview prep or cold email. |

For example:

- `/apply 250-word answer to "Why this programme?" for <organisation>`
- `/apply cover letter for the <organisation> summer internship`
- `/apply cold email to the Vantmoor Lab asking about a summer research placement`

## Troubleshooting

| Problem | Fix |
|---|---|
| `/start` isn't recognised | Claude is open in the wrong folder. In the terminal, type `/cd career-agent`. In the Claude app, start a new session and choose the `career-agent` folder. |
| "I'm working in the wrong folder" | The same fix: `/cd career-agent` in the terminal, or a new session in that folder in the app. Then `/start`. |
| "You're signed in to Claude Code with an API key" | Type `/login`, choose your Claude account (Pro or Max), then `/start`. |
| Gmail is connected on the website but Claude can't see it | In the terminal, type `/mcp reconnect claude.ai Gmail`. If that doesn't help, type `/exit` and open Claude again in the folder. In the Claude app, start a new session in the folder. Then `/start` or `/sync`. Or say "skip" and connect Gmail later with `/sync`. |
| Claude connected the wrong Gmail address | On https://claude.ai/customize/connectors, click Gmail, **Disconnect**, then **Connect** with the right Google account. |
| "Your inbox folder is still empty" | Drag your CV into the `inbox` folder inside `career-agent`, then say "done". Drag files, not a folder of files. Or paste your CV text into the chat. |
| A file can't be read (Pages, Google Docs, `.doc`) | Export it as Word (`.docx`) or PDF, put the copy in `inbox`, and say "done". |
| "I can't open `<file>` right now" | Close the file in Word or any other app, or wait for it to finish downloading from iCloud or OneDrive. Then say "done". |
| "This folder holds the fictional demo student" | The demo can't be turned into your own setup. Install a fresh copy under a new folder name, such as `career-agent-mine`, and run `/start` there. |
| "That check didn't run cleanly on your computer" | Nothing to do. Claude did that step itself; the result may be slightly less exact. |
| Claude asks permission for every step | You're outside the `career-agent` folder, or didn't accept the trust prompt. Reopen Claude in the folder and accept it. |
| The reuse check says ERROR | A file under `applications/` couldn't be read. Save its text as `.md`, or move it out of that folder. |
| "CV changed since setup" | Type `/start`. It shows what would change in your profile and asks first. |
| Drafts don't sound like you | Add more of your own past writing to `inbox`, then type `/start`: it offers to add the new documents. Or edit `style/style-profile.md` directly. |

## Privacy

- Everything stays in plain files in your `career-agent` folder. Edit them
  whenever something is wrong.
- When Claude reads a file or an email, its contents are sent to Claude,
  just like pasting them into a chat.
- **Gmail is read-only.** This folder's settings block every Gmail tool
  that could send, draft, label, archive or delete. It searches only for
  application emails and never opens attachments. It saves only your
  tracker rows and the message IDs it has already looked at.
- **Keep the folder private.** It holds your CV. If your home folder,
  Desktop or Documents is synced to iCloud or OneDrive, the folder is
  synced too: that is your own cloud storage, but don't share the folder.
- Research searches only for organisations, never for you.

**Employer AI policies.** Some employers ask applicants not to use AI tools
for written answers. The researcher looks for each organisation's policy,
and `/apply` tells you before drafting if one asks for no AI. Check
yourself too. Treat every draft as a starting point: read it aloud, change
what doesn't sound like you, and only send what you would say in an
interview.

## Try the demo student

To see it work before you set anything up, install a copy just for the
demo and tell Claude "load the demo student". It loads a fictional student,
fully set up. Then try:

```
/apply 200-word answer to "Why do you want to join Corrin Rail's graduate scheme?" for Corrin Rail
```

A folder with the demo loaded stays a demo. For your own applications,
install the template again under a new folder name and run `/start` there.
The demo refuses to load once `/start` has begun in a folder, or if
`profile/`, `inbox/`, `applications/` or `style/` already hold your own
files, so it can't overwrite them.

## How it works

```
inbox/ (your CV + past writing)          Gmail (read-only)
   │  /start  (you approve every file)      │  /sync  (you approve every change)
   ▼                                        ▼
profile/  facts, each with [src: file]   applications/<cycle>/tracker.md
style/    your writing as voice samples
   │
   │  /apply "<question>" for <organisation>
   ▼
org-researcher ──► orgs/<org>.md  (process, what they look for, sources)
application-writer
   1. loads your profile, the org file and two of your own documents
   2. drafts using only facts that have a source
   3. voice pass: make it sound like your samples
   4. word limit
   5. reuse check: no 8 words in a row copied from your earlier writing
   6. returns the draft + a source for every claim
   ▼
you approve ──► tracker row
```

Four things keep it trustworthy:

1. **Facts live in files.** Every claim in a draft maps to a line in your
   profile. If it can't, it's cut. If you ask it to add something that isn't
   there, it asks whether it's true and records your answer first.
2. **Your voice, from your writing.** Drafts are matched to two of your own
   past documents, chosen by document type, role type and date.
3. **You own your profile.** Agents propose changes to `profile/` and
   `style/`. They never apply them without your approval.
4. **A deterministic reuse check.** `scripts/check-reuse` blocks any run of
   8 consecutive words copied from an earlier application or from your past
   writing. Reusing a good story for different organisations is fine.

## What's in the repo

| Path | What |
|---|---|
| `.claude/skills/start/` | `/start`: guided setup |
| `.claude/skills/sync/` | `/sync`: Gmail to tracker |
| `.claude/skills/apply/` | `/apply`: one application from request to tracker row |
| `.claude/skills/voice-check/` | the voice pass |
| `.claude/agents/` | `mail-scanner`, `org-researcher`, `application-writer` |
| `.claude/settings.json` | Gmail read-only, and no permission pop-ups for the safe steps |
| `scripts/` | environment check, document reader, reuse check, CV check, demo loader: each as `.sh` (Mac, Linux) and `.ps1` (Windows) |
| `CLAUDE.md` | the rules every agent follows |
| `examples/demo-student/` | a fictional student, fully set up |

**For developers:** the scripts have a shared test suite. See
`tests/README.md` for how to run it.

## Not included

- CV writing.
- Psychometric test or assessment prep. This one is deliberate: the agent
  never builds a persona for you.

## Credits

Built by Jayden Liu for Claude Builders Club at Imperial College London. It
is adapted from the career agent the author uses for their own
applications. For a stronger general-purpose voice pass, see the
open-source `humanizer` skill for Claude Code.

MIT licence. See `LICENSE`.
