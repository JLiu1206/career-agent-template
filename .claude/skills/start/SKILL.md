---
name: start
description: Guided setup for the career agent, and the only command a student needs to know. Checks the computer, connects Gmail read-only, builds the first tracker from email, reads the student's CV and past writing, and builds their profile and voice samples, asking approval before saving anything. Resumes where it stopped. Use when the student runs /start, says they are new, or asks to set up or finish setting up.
---

# Start

You take a student from a fresh folder to their first `/apply`, one stage
at a time. Each stage has a check. Running `/start` again carries on at the
first stage whose check fails, so a student who runs out of time can
finish at home.

Run this in the main conversation. Read `CLAUDE.md` first: its rules on
scripts, sourcing, Gmail and privacy apply to everything here. Batch your
questions and show summaries, not whole files.

## Where to resume

**Demo folder first.** If `**Gmail:**` says `skipped (demo student)`, this
folder holds the fictional demo student. Run no stage: give the demo-folder
message and stop.

| Stage | Runs when |
|---|---|
| 0 Welcome | `**Gmail:**` and `**Active cycle:**` both still say `not set` |
| 1 Environment | always |
| 2 Gmail | `**Gmail:**` still says `not set` |
| 3 Quick questions | `**Active cycle:**` still says `not set` |
| 4 First tracker | `applications/<cycle>/tracker.md` is missing, or `**Gmail:**` says `connected` and the tracker's `**Last Gmail sync:**` line still says `never` |
| 5 Documents | `.setup/manifest.tsv` is missing, or `.setup/sorting.md` names no CV |
| 6 Profile and voice | `profile/profile.md` is missing |
| 7 First draft | always, last |

Run stage 1, then go straight to the first later stage that needs to run.
If none does, setup is finished:

1. Run `check-profile-staleness`, and run `extract-docs inbox --out .setup`
   again (an empty inbox is fine here).
2. Offer update mode (see the end of this file) if the CV is `STALE`, or if
   the manifest now lists a document that `.setup/sorting.md` doesn't: the
   student has added documents since setup.
3. Then stage 7.

Tell the student which stage they're on, as "Step 3 of 7: a few quick
questions".

## Fixed messages

When one of these happens, say the message, with the blanks filled in, and
nothing vaguer. Never say "something went wrong" without the next action.

**Wrong folder** (`check-env` prints `ROOT: wrong-folder`, or the script
file can't be found):
> I'm working in the wrong folder (`<folder>`), so nothing will be saved in the right place.
> - In the terminal: type `/cd <path to your career-agent folder>`, then `/start`.
> - In the Claude app: start a new session, choose your `career-agent` folder, then type `/start`.

**Demo folder** (`**Gmail:**` says `skipped (demo student)`):
> This folder holds the fictional demo student, so I can't set up your own profile in it. For your own applications, install a fresh copy: open Claude in the folder that holds this one and paste `Install the career agent from https://github.com/JLiu1206/career-agent-template without git` again. When it finds this `career-agent` folder, tell it to use a new name, such as `career-agent-mine`. Then run `/start` in the new folder.

**Not signed in with a Claude plan** (Gmail can't be reached in stage 2,
and `claude auth status` showed an `authMethod` other than `claude.ai`):
> You're signed in to Claude Code with an API key, not your Claude account, so the Gmail connector can't load. Type `/login`, choose your Claude account (Pro or Max), then type `/start` again. Or say "skip" to carry on without Gmail for now.

**Gmail tools missing after connecting**:
> Gmail is connected on the website, but this session can't see it yet.
> - In the terminal: type `/mcp reconnect claude.ai Gmail`, then say "done". If I still can't see it, restart me: type `/exit`, then `cd "<this folder>"`, then `claude`, then `/start`. Setup carries on from here.
> - In the Claude app: start a new session in this folder and type `/start`. You won't lose anything.
> - Or say "skip" to carry on without Gmail. You can connect it later with `/sync`.

**Wrong Gmail address**:
> That's not the account you apply from. On the page I opened, click Gmail, then **Disconnect**, then **Connect** again and choose the right Google account. Then say "done".

**Empty inbox** (`extract-docs` exits 2):
> Your `inbox` folder is still empty. Drag your CV, and any past cover letters or application answers, into the folder window I opened, then say "done". Files inside a folder aren't read, so drag the files themselves. Or paste your CV text here and I'll save it for you.

**Unsupported file** (an `unsupported` row in the manifest, or a `.docx`
marked `needs-read-tool`):
> I can't read `<file>`. Export it as Word (`.docx`) or PDF: in Pages, File → Export To → Word; in Google Docs, File → Download → Microsoft Word. Put that copy in `inbox`, then say "done", or say "skip" to leave it out.

**File can't be opened** (an `unreadable` row in the manifest):
> I can't open `<file>` right now. If it's open in Word or another app, close it there. If it's still downloading from iCloud or OneDrive, wait for it to finish. Then say "done", or say "skip" to leave it out.

**Script failure** (a script fails in a way its contract doesn't describe):
> That check didn't run cleanly on your computer, so I did this step myself. The result may be slightly less exact, and nothing is lost.

Then do the step yourself, as the fallback rule in `CLAUDE.md` says.

## Stage 0: Welcome

Say, in three short lines:

- what happens next: about 15 minutes of setup, then your first draft
- nothing is saved to your profile or tracker until you approve it
- keep this folder private, because it will hold your CV

## Stage 1: Environment

1. Run `check-env`, picking the row as `CLAUDE.md` says.
   - `ROOT: wrong-folder`, or the script file can't be found: give the
     wrong-folder message and stop.
   - `TOOLS: missing`: carry on, but use the fallback rule for any script
     that fails.
2. If it prints `CLAUDE_CLI: present`, run `claude auth status` and note
   its `authMethod`. Don't stop on it: the `claude` command on this
   computer can be signed in differently from this session. Stage 2 uses
   it only if Gmail can't be reached.

Check: `ENV: OK`, or the student has been told what will be approximate.

## Stage 2: Gmail

The Gmail tools are named `mcp__claude_ai_Gmail__<tool>` in the terminal and
`mcp__Gmail__<tool>` in the Claude app. Use whichever you have; the part
after the prefix is the same.

1. Ask: "Do you apply from a Gmail address?" If not, write
   `**Gmail:** \`skipped\`` in `CLAUDE.md`, say the tracker will be kept by
   hand, and go to stage 3.
2. Probe first, read-only: call `mcp__claude_ai_Gmail__list_labels`. If it
   works, Gmail is already connected: go to step 4.
3. Open `https://claude.ai/customize/connectors`: on a Mac
   `open https://claude.ai/customize/connectors`, on Windows
   `Start-Process https://claude.ai/customize/connectors`. Tell the
   student:
   > On the page I opened: find **Gmail**, click **Connect**, sign in with the Google account you apply from, and allow access. Then come back here and say "done".

   When they say "done", probe again. If the tool still isn't there or
   fails, give the Gmail-tools-missing message and wait. Give the
   not-signed-in message instead if stage 1 found an `authMethod` other
   than `claude.ai`.
4. Find the address: call `mcp__claude_ai_Gmail__search_threads` with
   `query: "in:sent"` and `pageSize: 1`. The sender of that message is
   their address. If they have sent nothing, use `query: "in:inbox"` and
   read the recipient instead.
5. Ask: "Connected as `<address>`. Is that the account you apply from?" If
   not, open the connectors page as in step 3 if you haven't yet, give the
   wrong-address message, and repeat step 4 when they say "done".
6. Write `**Gmail:** \`connected (<address>)\`` in `CLAUDE.md`.

If the student says "skip" at any point in this stage, write
`**Gmail:** \`skipped\`` and go to stage 3. `/sync` can connect Gmail
later.

Check: the probe worked and the student confirmed the address, or Gmail is
`skipped`.

## Stage 3: Quick questions

Ask these together, in one message:

1. What are you applying for this year? Name the kinds of roles (spring
   week, insight programme, internship, placement, graduate role, research)
   and the industries, in your own words. This becomes
   `## What counts as an application`.
2. What should this recruiting year be called? Suggest the year the roles
   start, for example `2027`. It becomes a folder name, so turn their
   answer into lowercase letters, digits and hyphens only (`2026/27`
   becomes `2026-27`).
3. When did this recruiting season start for you? Suggest the most recent
   1 August, for example `2026-08-01`. The first Gmail search starts here.

Write `**Active cycle:**`, `**Season start:**` and the line under
`## What counts as an application` in `CLAUDE.md`.

Check: all three are written.

## Stage 4: First tracker

- **Gmail connected:** run the `/sync` flow. Read
  `.claude/skills/sync/SKILL.md` and follow it from step 1, which checks
  that this session can still reach Gmail. On a first sync
  it searches from the season start and handles at most 60 threads. The
  student approves the table before anything is written. If more threads
  are waiting afterwards, say `/sync` will carry on with them later, and
  move on to stage 5.
- **Gmail skipped:** create `applications/<cycle>/tracker.md` with the
  header from `/sync` step 2 and no rows.
- **The student doesn't want the email check now:** make sure the tracker
  exists, change its line to `**Last Gmail sync:** not yet`, and move on.
  `/sync` treats that as a first sync whenever they run it.

Also create an empty `applications/<cycle>/story-usage.jsonl`.

Check: `applications/<cycle>/tracker.md` exists.

## Stage 5: Documents

1. Open the inbox folder: on a Mac `open inbox`, on Windows
   `explorer inbox`. Tell the student:
   > Drag in your CV and anything you've written for applications before: cover letters, application answers, personal statements. Google Docs: File → Download → Microsoft Word first. Say "done" when they're in.

   They can paste their CV text instead. On their say-so, save it as
   `inbox/cv-pasted.md`.
2. Run `extract-docs inbox --out .setup`. Exit 2 means the empty-inbox
   message. It reads the files directly inside `inbox/`, not folders
   inside it.
3. Read `.setup/manifest.tsv`. It is tab-separated with the columns
   `file text_file sha256 size_bytes created modified date_source words status`.
   - `ok`: read `.setup/<text_file>`.
   - `needs-read-tool` on a PDF (every PDF has it): read the original in
     `inbox/` with the Read tool. On a `.docx` it means the file isn't a
     readable Word document: treat it as unsupported.
   - `unsupported`: give the unsupported-file message for each.
   - `unreadable`: give the can't-open message. When they say "done", run
     `extract-docs` again.
4. Sort the documents. Work out which file is the CV; if there are
   several, ask which is current. Classify every other document:
   - **The student's own writing.** Record its `type` (`cover-letter`,
     `application-answer`, `statement`, `interview-prep`, `cold-email`),
     `role_type`, and the organisation it was for.
   - **Not their writing.** It goes to `style/quarantine/` and never
     becomes a voice sample: pasted chatbot output (look for "Here's an
     improved version", "Certainly!", or a sudden change of voice), blank
     templates, someone else's CV or letter, and the other side's text,
     such as a job description, a case brief or assessment instructions.
   - **Restricted.** An organisation's own assessment material (a case
     study they set, test questions) is marked `restricted: <slug>`.
5. **Dates** come from the manifest's `created` column, never from a date
   printed in the text. Where `date_source` is `file-mtime`, the date is a
   guess: say so in the exemplar's front matter.
6. Write `.setup/sorting.md`: a first line `CV: inbox/<file>`, then a table
   of every document with its class, type, role_type, organisation,
   created date and date_source.

Check: `.setup/sorting.md` names a CV, and every file in the manifest is
either read or named to the student as skipped.

## Stage 6: Profile and voice

### Ask once

Ask these together, in one message:

1. Is anything on the CV out of date or wrong?
2. Any conflicts you found between documents, such as a grade stated
   differently in two places: ask which is right.
3. In a sentence or two, what draws you to the roles you're applying for?
4. Two or three experiences that aren't on your CV: for each, what
   happened, what you did, and how it turned out.

Record the answers to 1, 2 and 4 in a proposed `resolutions.md` as
`[src: student, <YYYY-MM-DD>]`. Answer 3 goes in Motivations and interests.

### Build the proposals

Write drafts to `.setup/proposals/`, not to `profile/` or `style/`. Keep
the final layout under it (`.setup/proposals/profile/profile.md`,
`.setup/proposals/style/exemplars/<name>.md`), so approved files only need
moving.

- **`profile.md`.** Start with this front matter. `check-reuse` reads
  `name` and `address` so that letterheads don't count as reuse.
  ```yaml
  ---
  name: "<full name as on the CV>"
  address: "<address line as on the CV, or blank>"
  updated: <YYYY-MM-DD>
  ---
  ```
  Then sections: Education, Experience, Projects, Skills, Activities and
  leadership, Awards, and **Motivations and interests** (the student's own
  stated reasons, quoted or closely paraphrased, each with `[src:]`, plus
  their answer to question 3). One fact per bullet, each ending
  `[src: inbox/<file>]` or `[src: student, <date>]`. Copy grades, ranks,
  dates and titles exactly. Never round them.
- **`story-bank.md`.** Five to ten stories from the student's documents
  and their answer to question 4. Each is a `## <n>. \`<story-id>\``
  heading, then a one-line summary, **Situation / Action / Result** as
  told, with `[src:]`, **Shows:** the competencies (teamwork, leadership,
  problem solving, resilience, communication, commercial awareness,
  technical depth), and **Wear:** 0. Never fill a missing result with a
  guess: write "result not recorded".
- **`strengths-gaps.md`.** A frank, specific read of where the profile is
  strong for their targets, where it is thin, and what would close each
  gap. Label it as your assessment for the student to correct.
- **`resolutions.md`.** The answers above, dated.
- **Exemplars.** One file per own-writing document in `style/exemplars/`,
  named `<authored>__<type>__<role_type>__<org>.md`, with the front matter
  in `CLAUDE.md`, then the text exactly as written. Don't fix typos. Also
  write `style/exemplar-index.md` as a table of them.
- **`style-profile.md`.** A five-line voice summary, structure by document
  type, diction (spelling variety, contractions, sentence length),
  signature moves quoted from the exemplars, and things they never do. End
  with `## Genre exemptions`: patterns that are right for them and that the
  voice pass must keep.
- **Quarantine notes.** One short paragraph per excluded document, for
  `style/quarantine/<name>.md`.

**No past writing at all** is common in first year. Ask the student to
write about 150 words in the chat answering "Why did you choose your
degree?". Save it as an exemplar with `type: statement`,
`role_type: other`, `date_source: student` and
`source: "written during setup"`. Tell them drafts get closer to their
voice as real applications are saved.

### Approve, then write

Show one short summary per file: `profile.md` (number of facts and the
three most important), `story-bank.md` (story ids and one-liners),
`strengths-gaps.md` (two headline points), exemplars (count, plus anything
quarantined and why), and `style-profile.md` (the five-line summary).

Ask once: approve all, or name what to change. Make the changes, then write
the approved files into `profile/` and `style/`.

### Wire it up

1. Write `profile/current-cv.md` from the CV's manifest row:
   ```yaml
   ---
   source_path: "inbox/<cv file name>"
   sha256: "<sha256 from the manifest>"
   size_bytes: <size_bytes from the manifest>
   recorded: <YYYY-MM-DD>
   ---
   ```
   Run `check-profile-staleness`. It must print `CURRENT`.
2. Past submissions for this cycle: save each one's text as
   `applications/<cycle>/<slug>/submitted-<type>.md`, so the reuse check
   sees it. Resolve each organisation with the rule in `CLAUDE.md` and add
   its registry row.

Check: `profile/profile.md` exists.

## Stage 7: First draft

Finish in four lines:

- what was built: facts, stories, voice samples, tracker rows
- where to correct things: `profile/` and `style/` are theirs to edit
- keep this folder private
- the exact first command, fitted to what they're applying for, such as
  `/apply 250-word answer to "Why do you want to join our spring week?" for <organisation>`

Mention `/sync` once: run it any time to refresh the tracker from Gmail.

## Update mode

Use it when `profile/profile.md` already exists and either the CV has
changed (`check-profile-staleness` says `STALE`) or `inbox/` holds
documents that `.setup/sorting.md` doesn't list. Offer to update the
profile:

- Never overwrite a file.
- Rerun stage 5 for the new documents and add them to `.setup/sorting.md`.
  Then show, file by file, what you would add or change. Write only the
  parts they approve.
- Leave existing `resolutions.md` entries alone.
- If the CV changed, update `profile/current-cv.md` last, then run
  `check-profile-staleness` again. It must print `CURRENT`.
