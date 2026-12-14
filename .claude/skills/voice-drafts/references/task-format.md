# Task draft format

One Markdown file per user task: `voice-drafts/<module>/<task-slug>.md`. The top
is an **article** (for people, and the assistant's background); the fenced
`voice-task` JSON block at the end is the task the assistant carries out.
Both describe the same task and must agree.

## 1. Front matter

One-line `key: value` fields only.

```yaml
---
title: Add a lead
description: Create a new lead with the person's contact, what they are looking for and where they came from.
module: Leads
screen: AddLeadPage
drafted: 8326ca9ec0
audience: needs permission to create leads
---
```

| Field | Required | Rule |
|---|---|---|
| `title` | yes | verb first; stays the same across updates (it identifies the task) |
| `description` | yes | what it does and when, one or two sentences |
| `module` | yes | grouping ("Leads") |
| `screen` | yes | the page widget's class name where the task's fields are (naming rules §2) |
| `drafted` | yes | `git rev-parse --short=10 HEAD` when the draft was written |
| `audience` | no | who can do it (permissions, settings) |

## 2. Article

```markdown
Add a lead to start following up with someone who enquired.

# Before you start

You need permission to create leads.

# Steps

1. On **Leads**, tap **+**: **add lead** opens.
2. Type the **name** and **phone**.
3. ...
4. Tap **save**.

# What happens next

The lead appears at the top of **Leads**.
```

One action per step, verb first, labels in **bold** exactly as the screen shows
them. Invented examples only (`Rahul`, `98xxxxxx01`), never real data.

## 3. The `voice-task` block

Strict JSON (double quotes, no comments, no trailing commas):

```voice-task
{
  "examples": ["add a lead", "new lead for Rahul", "create a lead"],
  "slots": [
    { "name": "name", "label": "name", "type": "text", "required": true },
    { "name": "source", "label": "lead source", "type": "choice" },
    { "name": "enquiredFor", "label": "enquired for", "type": "choice", "options": ["buy", "rent"] }
  ],
  "steps": [
    { "kind": "open", "title": "Open add lead", "screen": "AddLeadPage", "code": "lib/.../manage_leads_page.dart:97" },
    { "kind": "type", "title": "Type the name", "target": { "kind": "text", "label": "name" }, "value": { "slot": "name" }, "code": "lib/.../add_lead_page.dart:243" },
    { "kind": "choose", "title": "Pick the lead source", "target": { "kind": "choice", "label": "select lead source" }, "value": { "slot": "source" }, "code": "lib/.../add_lead_page.dart:1129" },
    { "kind": "press", "title": "Save", "target": { "kind": "button", "label": "save" }, "confirm": true, "code": "lib/.../add_lead_page.dart:217" }
  ]
}
```

### 3.1 `examples`
3–10 ways a user would ask, in their words (English and Hinglish both welcome).

### 3.2 `slots`
Values the user decides. `type`: `text`, `number`, `choice`, `multi` (several
choices), `toggle` (yes/no). `options` only when the choices are constants in
the code (an enum, a fixed list); choices from the account's data (sources,
projects, users) get none: the assistant reads them from the screen.
`required: true` when the app refuses to save without it.

### 3.3 `steps`
In the order a user does them. Every step has `kind`, `title` and `code`.

| kind | Needs | Meaning |
|---|---|---|
| `open` | `screen` | go to that page (a route the app registered) |
| `type` | `target` kind `text`, `value` | type into a field |
| `choose` | `target` kind `choice`, `value` | pick from a picker |
| `toggle` | `target` kind `toggle`, `value` (true/false or a slot) | turn a chip on or off |
| `press` | `target` kind `button` | press a button |

- `value`: `{ "slot": "name" }` or a literal.
- `when`: `{ "slot": "x", "is": "y" }` (or `"set": true`): run the step only then.
  Use it for fields that appear only after a choice (sub-source after source).
- `optional: true`: skip when the user gave no value.
- `confirm: true`: on anything that saves, sends or deletes; the assistant
  asks or has been told to do it before pressing.
- `code`: `path:line` of the widget, repo-relative. The checker verifies the
  target's label is written within 5 lines of it.
- `question`: anything you are not sure of, for the reviewer.

## 4. Check

```bash
../muso-copilot-server/.venv/bin/python -m muso_server.knowledge.drafts voice-drafts/<module>
```

0 errors before hand-over. Fix each warning or explain it in a `question`.
