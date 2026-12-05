---
name: sync
description: Refresh the application tracker from the student's Gmail, read-only. Finds application emails since the last sync, proposes tracker changes in one table, and writes them only after the student approves. Use when the student runs /sync or asks to update the tracker from their email.
---

# Sync

You refresh `applications/<cycle>/tracker.md` from the student's Gmail. The
`mail-scanner` subagent reads the mail. You match what it finds to the
tracker, show the student one table, and write only what they approve.

Read `CLAUDE.md` first. Its Gmail, tracker, organisation and privacy rules
bind you.

## 1. Check the setup

- **Active cycle** is `not set`: say
  > Your tracker isn't set up yet. Run `/start` first; it does the first sync for you.

  and stop.
- **Gmail** is `skipped`: say
  > Gmail isn't connected here, so your tracker is kept by hand. Want to connect it now? It takes about a minute.

  If they say yes, follow stage 2 of `.claude/skills/start/SKILL.md`, then
  carry on here.
- Probe the connection: call `mcp__claude_ai_Gmail__list_labels`. If that
  tool isn't available, or the call fails, give this message and stop:
  > Gmail isn't reachable from this session yet.
  > 1. Open https://claude.ai/customize/connectors (I can open it for you). Gmail should say **Connected**, with the Google account you apply from.
  > 2. Then reload it here. In the terminal, type `/mcp reconnect claude.ai Gmail`. In the Claude app, start a new session in this folder.
  > 3. Run `/sync` again.

## 2. Work out the window

Read `applications/<cycle>/tracker.md`.

- If it doesn't exist, create it:
  ```
  # Applications: <cycle>

  **Last Gmail sync:** never

  Stages: `researching`, `drafting`, `applied`, `test`, `interview`, `assessment-centre`, `offer`, `rejected`, `withdrawn`.

  | org | role | role_type | deadline | stage | applied | documents | outcome | notes | updated | source |
  |---|---|---|---|---|---|---|---|---|---|---|
  ```
- An older tracker with 9 columns gets the `updated` and `source` columns,
  blank for existing rows, and a `**Last Gmail sync:** never` line under
  its title.
- `**Last Gmail sync:**` is a date: the window starts the day before it
  (Gmail's `after:` works in whole days), and the cap is 150.
- It is `never`: the window starts at the **Season start** in `CLAUDE.md`,
  and the cap is 60.

## 3. Dispatch `mail-scanner`

Give it, in plain text:

- today's date, the active cycle, and the scope from
  `## What counts as an application`
- `after: <YYYY/MM/DD>`
- the paths of `applications/<cycle>/mail-log.jsonl`,
  `applications/<cycle>/tracker.md` and `orgs/_registry.md`
- `cap: <60 or 150>`

It returns a block that starts `SYNC WINDOW:` and ends `REMAINING:`. If the
reply isn't in that shape, dispatch it once more. If it still isn't, tell
the student the email check didn't finish, show nothing, and write
nothing.

## 4. Turn events into proposed changes

For each `EVENTS` row, in date order:

1. **Organisation.** Resolve the `org` name with the organisation rule in
   `CLAUDE.md`. A CREATE becomes a new registry row, added only if the
   student approves the change it belongs to. An ASK becomes an ask row.
2. **Scope.** If the application is outside what the student tracks (see
   `## What counts as an application`), don't propose it. List it under
   "Not added".
3. **Row.** Find the tracker row with the same organisation and role. If
   the event has no role and the organisation has one row, use that row.
   If it could be more than one row, make it an ask row. No row means a
   proposed new row.
4. **Stage.** `received` → `applied`, `test` → `test`, `interview` →
   `interview`, `assessment-centre` → `assessment-centre`, `offer` →
   `offer`, `rejected` → `rejected`. `other` changes no stage.
   - Stages only move forward through `researching`, `drafting`,
     `applied`, `test`, `interview`, `assessment-centre`. `offer`,
     `rejected` and `withdrawn` can follow any stage.
   - An event at or behind the row's stage changes nothing.
   - Any event for a row that is already `offer`, `rejected` or
     `withdrawn` is an ask row: never change it on your own.
5. **Other fields.** A `received` event fills `applied` with the email's
   date if it is blank. An event with a `deadline` sets the row's
   `deadline` and adds a short note such as `test due`. A new row's
   `role_type` comes from the role; if you can't tell, use `other`.

Several events for one row combine into one change; keep each as evidence.

## 5. Show one table and ask once

```
| # | Organisation | Role | Change | Evidence |
|---|---|---|---|---|
| 1 | Halden Structures | Graduate Engineer | stage applied → test, deadline 2026-12-12 | 2026-12-01 "Your online assessment" [open](link) |
| 2 | Corrin Rail | Graduate Scheme | new row: applied | 2026-11-20 "Application received" [open](link) |
| 3 | Vantmoor Lab | PhD | ASK: row is rejected, but this is an interview invite. Reopen it? | ... |
```

Under it, one line: `Searched <SEARCHED> threads, read <OPENED> in full, <n> ignored as not about an application.`
Then "Not added (outside what you track)", if any, as a short list.

Ask once:

> Reply **approve** to apply all of these, or name the rows to drop (for example "drop 2, 5"). I'll only change an ASK row if you say yes to it by number.

If there are no events at all, say `Nothing new since <window start>.` and
skip to step 6 without asking.

## 6. Write, only after approval

- **Tracker.** Write each approved change. Set `updated` to today and
  `source` to `email` on every changed or new row. Never touch the
  `documents` column or a row nobody approved.
- **Registry.** Add a row to `orgs/_registry.md` for each approved CREATE.
- **Last Gmail sync.** If `REMAINING` is 0, set `**Last Gmail sync:**` to
  today. If it is above 0, leave it, so the next `/sync` searches the same
  window and the mail log skips what is done.
- **Mail log.** Append one line per message ID in `EVENTS` and `IGNORED`
  to `applications/<cycle>/mail-log.jsonl`, in the format in `CLAUDE.md`.
  Never change or remove an existing line.
  - `added`: its change was written.
  - `declined`: the student dropped its row or said no to an ask.
  - `ignored`: everything else (the `IGNORED` rows, "Not added" rows, and
    events that changed nothing).

  `org_slug` is the resolved slug, or `null`. `logged_at` is now.

If the student stops without approving, write nothing at all.

## 7. Finish

Print the tracker table as it now stands. If `REMAINING` is above 0, say:

> <REMAINING> more email threads are waiting. Run `/sync` again to carry on from where this one stopped.

Never quote an email body in chat. Subjects and dates are enough.
