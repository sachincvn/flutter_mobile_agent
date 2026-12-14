# muso_copilot: guide for AI coding agents

Read this before changing the package. `README.md` says what the package does and
supports, `docs/ARCHITECTURE.md` how it works; this file says how to work on it.

## What it is

A Flutter package that lets a user run an app by voice or chat. It does **not** decide
anything itself: it reads the screen into a snapshot, sends it to a backend, runs the
commands the backend returns, and reports what happened. The backend (reference:
`../../../muso-copilot-server`) holds the AI logic and checks every command.

```
user → session (conversation/) → reader (screen/) → snapshot JSON → backend
backend → commands → executor (actions/) → outcome JSON → backend → reply → user
```

## Rules

1. **Generic only.** No app names, app widgets, colours, languages or units in the
   package. App-specific things go through `MusoCopilot.init` (settings, `theme`),
   adapters, or the backend's `_app.md` notes.
2. **No narrating comments.** Short `///` docs on public API; a one-line "why" only
   where code would surprise. Explanations go in `README.md`, `docs/` or this file.
3. **One job per file**, in the folder for its layer (below). Add a file rather than
   growing an unrelated one.
4. **Act like a person.** Use the widget's own callbacks (`onChanged`, `onTap`) or a
   real gesture (`actions/gestures.dart`); never set app state directly.
5. **Never guess.** If a control cannot be read reliably, skip it or report a problem
   string; the backend then asks the user.
6. **Keep the wire format stable.** Snapshot and command shapes are shared with the
   backend (`src/muso_server/screen/model.py`) and the drafts' naming rules
   (`.claude/skills/voice-drafts/references/naming-rules.md`). Change all three together.
7. **No secrets in logs.** Debug logs carry control ids and counts, never what the user
   said, field values or keys.

## Layers

| Folder | Job | Main entry |
|---|---|---|
| `src/copilot.dart` | settings from the app | `MusoCopilot.init` |
| `src/core/` | the control model, route tracking, where it acts | `CopilotControl`, `CopilotRouteObserver`, `pointer` |
| `src/screen/` | reading the widget tree | `discover()` in `reader.dart` |
| `src/screen/controls/` | one builder per widget family | `fields.dart`, `buttons.dart`, `dialogs.dart` |
| `src/actions/` | running commands, waiting for the app | `run()` in `executor.dart` |
| `src/data/` | JSON the open page loaded, read on request | `PageData` |
| `src/conversation/` | the conversation and backend client | `CopilotSession`, `Backend` |
| `src/voice/` | live call and phone speech | `LiveCall`, `PhoneSpeech` |
| `src/ui/` | floating launcher, panel, cursor | `CopilotFloater`, `CopilotTheme`, `CopilotCursor` |

Dependencies point downward only: `ui → conversation → actions → screen → core`.
`voice/` is used only by `conversation/session.dart`.
`data/` is used only by `screen/snapshot.dart` and `actions/executor.dart`.

## Wire format

Snapshot element (`screen/snapshot.dart`):

```json
{"id": "text:name", "kind": "text|choice|toggle|button|item", "label": "Name",
 "section": "Contact", "value": "…", "enabled": true,
 "required": true, "gestures": ["long_press", "swipe_left"],
 "options": ["…"], "multi": false, "truncated": false}
```

`required`, `gestures` appear only when set; `options`, `multi`, `truncated` only for
`choice`. The snapshot's `data` lists what the open page loaded from the app's server
(`data/page_data.dart`): `{id, source, items?, tokens, fields}`; a `read` command puts
each body, shrunk, in its result as `data`. Ids: `kind:label`, toggles `toggle:section/label`; repeats get `@section`,
then `#2`, `#3`.

Reply from the backend: `{say, commands, end, wait, follow}`. `wait`: the user does a
step by hand; watch the screen. `follow`: more steps follow; wait for what the commands
bring up and report back.

Commands (`actions/executor.dart`): `{op: set, id, value}`, `{op: press, id, how?}`,
`{op: open, screen}`, `{op: read, ids}`. Outcome (`actions/outcome.dart`): `results`, `appeared`,
`screen_changed`, `still_loading`.

Turn request (`POST /v1/turn`): `session_id`, `snapshot`, `text` or `event`, `now`
(the phone's local time, ISO 8601 with offset) and optional `stream`. Streamed (voice turns):
server-sent events `{say: words}` as Claude writes, then `{reply, timing}` or
`{error, detail}`; whole sentences are spoken as they arrive.

Headers (`MusoCopilot.headers`): `X-Voice-Token`, optional `X-Llm-Api-Key`.

## Common tasks

**Support a new widget** (e.g. `Slider`):
1. Write a builder in `src/screen/controls/` returning a `CopilotControl` (pick an
   existing kind; a new kind needs the backend and naming rules too).
2. Add one `case` in `_Reader.walk` (`reader.dart`), before the generic tappable rule.
3. Test it in `test/controls_test.dart`: discovered id, value, and acting on it.
4. Move it from "Not supported" to the table in `README.md`; update the naming rules.

**Add a gesture**: add the callback to `control.gestures` where the control is built,
handle nothing else in the executor (it looks gestures up by name), allow the name in
the backend (`GESTURES`, the `press` tool's `how` enum), test both sides.

**Add a setting**: a named parameter on `MusoCopilot.init` with a generic default,
a getter, a line in the README options table, a test in `test/config_test.dart`.

**Change how the panel looks**: only through `CopilotTheme` fields; never a colour
literal in `ui/floater.dart`.

## Checking work

```
flutter analyze          # must say: No issues found
flutter test             # all must pass
```

Run from `packages/muso_copilot` with the project's Flutter
(`~/development/flutter-3.38.10/bin/flutter`). Widget tests drive the executor with a
`drive()` helper that pumps until it finishes; the phone's TTS channel is mocked with
`setMockMethodCallHandler(const MethodChannel('flutter_tts'), …)` where a session runs.
Backend changes: `cd ../../../muso-copilot-server && .venv/bin/python -m pytest`.

## Known limits

See "Not supported" in `README.md`. Swipes assume left-to-right layouts; long lists only
expose built rows; icon-only controls need an accessibility label.
