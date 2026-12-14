# muso_copilot: how it works

The copilot lets a user run a Flutter app by talking or typing. It does the task **the
way a person would**: it reads what is on screen, and fills and taps it. The app's pages
are not changed; every save goes through the app's own screens, validation and
permissions.

The package does not decide anything. A backend (an AI model behind a small server)
decides; the package reads, acts and reports. See `README.md` for setup and what is
supported, `AGENTS.md` for working on the code.

## 1. The parts

| Part | Job |
|---|---|
| **Package** (this folder) | Reads the screen, runs commands, shows the floating panel, handles mic and speaker |
| **Backend** (yours; reference: `muso-copilot-server`) | Asks the AI what to do, checks every command against the screen, streams live voice |
| **App setup** (in the app) | `MusoCopilot.init`: server, pages it may open, adapters for custom widgets, theme |

```text
  ┌────────┐ speaks / types ┌──────────────┐ screen + request ┌──────────┐
  │  User  │ ─────────────► │   Package    │ ───────────────► │ Backend  │ ◄──► AI model
  │        │ ◄───────────── │ muso_copilot │ ◄─────────────── │          │ ◄──► speech AI
  └────────┘  reply         └──┬────────▲──┘ checked commands └──────────┘
                     fills, taps│        │what happened
                                ▼        │
                         ┌──────────────────┐
                         │ The app's screens│
                         │   (unchanged)    │
                         └──────────────────┘
```

## 2. The whole working

```text
```text
                      ┌──────────────────────────────┐
                      │  User opens the assistant    │
                      └──────────────┬───────────────┘
                                     ▼
                           ◆ Types or talks? ◆
                     types ┌─────────┴─────────┐ talks
                           ▼                   ▼
                 ┌──────────────────┐  ┌───────────────────────────────┐
                 │ Typed message    │  │ Live call: mic streams;       │
                 │                  │  │ backend turns speech to words│
                 └────────┬─────────┘  └───────────────┬───────────────┘
                          └──────────────┬─────────────┘
                                         ▼
          ┌──────────────────────────────────────────────────────────┐
   ┌─────►│ 1. APP reads the screen: fields, options, buttons, rows  │
   │      └─────────────────────────────┬────────────────────────────┘
   │                                    ▼
   │      ┌──────────────────────────────────────────────────────────┐
   │      │ 2. APP sends screen + request to the BACKEND             │
   │      └─────────────────────────────┬────────────────────────────┘
   │                                    ▼
   │      ┌──────────────────────────────────────────────────────────┐
   │      │ 3. AI reads screen + request + task notes,              │◄──────┐
   │      │    plans actions (fill these, press that)                │       │
   │      └─────────────────────────────┬────────────────────────────┘       │
   │                                    ▼                                    │
   │                  ◆ 4. BACKEND checks each action ◆ ── not valid ───────►┤
   │                     │                         │                         │
   │                   valid          needs the user's "yes"                 │
   │                     │           (save / send / call / assign)           │
   │                     │                         ▼                         │
   │                     │            "Shall I save?"  ◆ User says yes? ◆ ───┘
   │                     │                         │ yes          no / changes
   │                     ▼                         ▼
   │      ┌──────────────────────────────────────────────────────────┐
   │      │ 5. APP fills, picks and taps, like a person              │
   │      └─────────────────────────────┬────────────────────────────┘
   │                                    ▼
   │      ┌──────────────────────────────────────────────────────────┐
   │      │ 6. APP watches what happened: message, error, new page   │
   │      └─────────────────────────────┬────────────────────────────┘
   │                                    ▼
   │                         ◆ More steps needed? ◆
   │   yes (up to 6 per request) │           │ user must do something by hand:
   └─────────────────────────────┘           │ app waits, watches the screen,
                                             │ then back to 1
                                             │ no
                                             ▼
          ┌──────────────────────────────────────────────────────────┐
          │ 7. Reply shown; in a live call also spoken              │
          └─────────────────────────────┬────────────────────────────┘
                                        ▼
                         ◆ Call still open? ◆ ── yes ──► keep listening (back to "talks")
                                        │ no
                                        ▼
                                      Done
```
```

## 3. One request, step by step

Example: on a form the user says *"add Rahul Demo, phone 9000000001, source Facebook"*.

1. **Read the screen** (`screen/reader.dart`). Everything the user could act on now:
   each field, option and button, by the name shown on screen.
2. **Ask the backend** (`conversation/backend.dart`): the screen and the request.
3. **The AI decides**: *set these fields*, *press that button*.
4. **The backend checks every command** against the screen: does the field exist, is
   "Facebook" an option, does this button need the user's "yes" first, are required
   fields still empty? Anything wrong goes back to the AI. The package only receives
   checked commands.
5. **The package acts** (`actions/executor.dart`), as a person would: scrolls to each
   field, fills it in page order, taps, waits while the app loads.
6. **It reports what happened**: results per command, new messages or field errors,
   whether the page changed. The backend continues or answers.
7. **Save, send, call, assign, delete and swipes always wait for the user's "yes".**

## 4. Tasks with several steps

Some tasks need several screens: a filter (open filter → category → option → apply),
or "call Rahul" when Rahul is not on screen (type in search → open the row → call).
After each step the app sends back what changed, and the AI picks the next step, up
to **6 steps** per request.

The app reports back when a step pressed or opened something, failed, or brought new
controls. A step can also ask for it: a reply with `follow` (the AI acted and has
nothing to say yet) makes the app wait for what the step brings up (search results
loading) and report the new screen, so the task carries on instead of stopping.

```text
   Request ──► the AI picks the next step ──► App does it ──► what changed ──┐
                     ▲                                                       │
                     └───────────────────────────────────────────────────────┘
                     │                         (repeats, up to 6 steps)
                     ├── task done ─────────► reply to the user
                     └── needs the user (e.g. a photo) ──► app waits and watches
                                                           the screen, then continues
```

## 5. How the screen is read

The package walks Flutter's widget tree and turns what is visible into a list. Nothing
has to be added to the app's pages.

| On screen | Becomes | Named by |
|---|---|---|
| Text box | `text` | its label, or the heading above it |
| Dropdown, picker | `choice` (with its options) | its label or title |
| Chip, checkbox, switch, radio | `toggle` | its text, within its section |
| Button, labelled icon, tappable text | `button` | its text or accessibility label |
| Row in a list | `item` | its largest text |
| Date / time picker (when open) | `date` / `time` | fixed names |

- **Only the top layer counts**: with a sheet or dialog open, nothing underneath can be
  used, as for a person.
- **Names come from what the user sees**, so the backend's task notes and the screens
  stay in step.
- Each element also says whether it is **enabled**, **required** (a `*` by its label
  or heading) and which **gestures** it takes (long press, swipe).
- Widgets the rules cannot read are read by the app's **adapters**.

The exact JSON is in `AGENTS.md` → Wire format.

## 6. Talking

| Way | Listening | Speaking |
|---|---|---|
| **Typing** | the text box | text only |
| **Live call** (tap the mic once) | the backend's speech AI, continuous, knows when you stop | the backend's voice |
| Fallback (live call can't start) | the phone's speech recognition | the phone's voice |

```text
```text
   User          App                         Backend                     Speech AI
    │             │                             │                           │
    │ tap mic ───►│ call opens                  │                           │
    │             │═══ mic audio, nonstop ═════►│═══ audio ════════════════►│
    │ talks...    │                             │◄── "user stopped" ────────│
    │             │◄── the words ───────────────│    + the words            │
    │             │── normal request ──────────►│  (AI, as above)           │
    │             │◄── reply + actions ─────────│                           │
    │             │── "speak this" ────────────►│── reply text ────────────►│
    │             │◄══ voice audio ═════════════│◄══ voice audio ═══════════│
    │◄── speaker ─│                             │                           │
    │             │      ... repeats while the call is open ...             │
    │ tap again / │                             │                           │
    │ 60 s quiet ►│ call ends                   │                           │
```

- **Interrupting:** talking over the assistant stops it, on Android and iPhone: the call
  runs over WebRTC (LiveKit), whose echo cancelling keeps it from hearing itself.
- **Language:** replies are spoken in the language the user used (English, Hindi, Hinglish).
```

- **Interrupting:** talking over the copilot stops it on both platforms (WebRTC echo
  cancelling).

## 7. Safety and privacy

| Concern | How it is handled |
|---|---|
| Doing something by mistake | Risky presses need the user's "yes"; the backend enforces it |
| Bypassing rules | Everything goes through the app's own screens and permissions |
| Recording people | The package stores nothing; logs carry ids and counts, never words or values |
| Keys | The backend's own, or the app's (`llmApiKey`); keys in an app can be extracted |

## 8. Where to look in the code

| To understand... | Read |
|---|---|
| Settings | `lib/src/copilot.dart` |
| How the screen is read | `lib/src/screen/reader.dart`, `screen/controls/` |
| How commands are carried out | `lib/src/actions/executor.dart` |
| The conversation (typed, voice, follow-ups, waiting) | `lib/src/conversation/session.dart` |
| Live call audio | `lib/src/voice/live_call.dart` |
| The panel and theme | `lib/src/ui/floater.dart`, `ui/copilot_theme.dart` |
