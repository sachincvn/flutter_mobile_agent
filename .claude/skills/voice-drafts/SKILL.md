---
name: voice-drafts
description: Write voice-assistant task drafts for one module of this Flutter app by reading its pages' code. Use when asked to "write voice drafts for <module>", "draft voice tasks", or to update voice drafts after code changes. Writes files into voice-drafts/ only; never changes the app's code and publishes nothing.
---

# Voice drafts

You read this Flutter app's code and write, for each user task in **one
module**, a file the voice assistant works from: a short article plus a
`voice-task` JSON block (examples, slots, steps). The backend
(`../muso-copilot-server/`, a separate folder) loads these as its knowledge; the app's SDK
(`packages/muso_copilot`) carries out the steps on screen.

Drafts do not have to be perfect; they have to be **honest**: labels copied
from the code, real conditions, and a `question` wherever you are not sure.

Read both references before writing:

- `references/naming-rules.md`: how a widget is named (kind, label, section).
  The SDK finds widgets by these exact rules, so a wrong label is a step that
  cannot run.
- `references/task-format.md`: the file format and the check.

## Hard rules

- **Never change the app's code.** Write only inside `voice-drafts/`.
- **Never open** `.env*`, keystores (`*.jks`, `*.keystore`), `keystore.properties`,
  `google-services.json`, `GoogleService-Info.plist`, credential or secret
  files. If a fact seems to live only there, ask.
- **Never copy real data** (names, phones, emails, ids) into a draft, even from
  hint texts or fixtures. Invented examples only.
- **Never guess a label.** Copy it from the code; if it is built at runtime or
  you cannot find it, write your best reading and add a `question`.

## Workflow

1. **Scope.** If no module was named, list the app's modules (from the home
   menu / bottom navigation and `lib/features/*`), one line each with how many
   drafts `voice-drafts/<module>/` has, and ask which one. One module at a time.
2. **List the tasks** of the module (add, edit, filter, change status…), one
   line each with its page class, and ask which to draft. Wait for the choice.
   Existing drafts → propose updates, never duplicates.
3. **Research** each approved task: the page widget, its `build` and helper
   methods in order, the bloc events its controls send, conditions
   (`if (state.x)`, permission checks such as `checkHasPermission`), and how the
   page is reached (who pushes it). Note each control's file and line.
4. **Write** `voice-drafts/<module>/<task-slug>.md` per `task-format.md`.
   Long forms with many optional fields: **one** draft for the whole form, each
   commonly used field an `optional` step with its own slot.
   Fields shown only after a choice → `when`. Save/send/delete → `confirm: true`.
   Set `drafted:` to `git rev-parse --short=10 HEAD`.
5. **Check** and fix every error:
   `../muso-copilot-server/.venv/bin/python -m muso_server.knowledge.drafts voice-drafts/<module>`
6. **Hand over**: a table (task, file, steps, open questions), the check
   result, questions you could not answer from the code, tasks skipped and why.
