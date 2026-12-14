# muso_copilot

A voice and chat copilot for Flutter apps. The user says or types what they want
("add a lead Rahul, phone 9000000001"); the copilot **reads the screen**, sends it to
its **backend** (which decides what to do), then **fills and taps the app's own
widgets** as a person would. The app's pages are not changed: every save goes through
the app's own validation, permissions and APIs.

All decisions are made by a backend (reference implementation:
`muso-copilot-server`). AI keys are the backend's own, or the app's (see Keys).

How it works, with flowcharts: `docs/ARCHITECTURE.md`. Working on the code: `AGENTS.md`.

## Setup

```dart
final navigatorKey = GlobalKey<NavigatorState>();

MusoCopilot.init(
  serverUrl: 'https://copilot.example.com',
  token: '<access token>',
  navigatorKey: navigatorKey,
  llmApiKey: '<optional: your Claude key>',
  routes: {'AddLeadPage': (_) => const AddLeadPage()},   // pages it may open directly
  tabs: {'OrdersPage': () => homeTabs.select(1)},        // bottom-navigation tabs
  adapters: [myPickerAdapter],                            // your own widgets, if needed
  title: 'Assistant',
  hint: 'Ask anything',
  theme: CopilotTheme.fromColorScheme(myColorScheme).copyWith(panelRadius: 12),
  speechLocale: 'en_IN',
);

MaterialApp(
  navigatorKey: navigatorKey,
  navigatorObservers: [MusoCopilot.observer],
  builder: (context, child) => Stack(children: [child!, const CopilotFloater()]),
);
```

| Option | Meaning | Default |
|---|---|---|
| `serverUrl`, `token` | Backend address and access token | required; empty URL turns the copilot off |
| `navigatorKey` | The app's root navigator | required |
| `llmApiKey` | The app's own Claude key, sent to the backend with each request | the backend's key |
| `routes` | Pages the copilot may open, by page class name; pushed as a new page | none |
| `tabs` | Pages that are tabs of the first page; opening one goes back to the first page and calls the app's tab switch, so the bottom navigation stays | none |
| `adapters` | Readers for the app's own widgets (see below) | none |
| `chipSelected` | Tells if a chip is selected when the app shows it only by colour | `RawChip.selected` |
| `isPage` | Tells which widget is a page | class name ends in `Page` or `Screen` |
| `title`, `hint` | Launcher's accessibility name; the empty field's text (short) | `Assistant`, `Ask anything` |
| `theme` | `CopilotTheme`: colours, corner radius, launcher icon, size and start position | the app's `ThemeData.colorScheme` |
| `speechLocale` | Language of the phone's own speech engines (fallback) | `en_US` |

## Theme

The panel (a small header with minimise and close, the last request and answer as two
bubbles, and a text field whose one button is the mic, or send once you type) opens only when the copilot needs you: a question, a step to do by
hand, or a problem. While it works, a small pointer-arrow cursor glides to each control
with a tag saying what it does ("Tapping Search"), then presses it (a dip, a ring and a
light haptic tap). A short answer that ends the task ("Calling Rahul.") shows on the
tag, and the panel closes to the launcher. Drag the panel anywhere; it stays above the
keyboard. The field's placeholder shows the state (Listening…, Working…).

Without a `theme`, the panel follows the app's `ThemeData.colorScheme` (primary for
actions, surface tones for the panel), so it matches light and dark themes. To set it:

```dart
theme: const CopilotTheme(
  accent: Color(0xFF2F9E86),   // launcher, send, user's messages
  onAccent: Colors.white,
  surface: Colors.white,       // panel
  text: Color(0xFF1D2330),
  mutedText: Color(0xFF667085),
  subtle: Color(0xFFF2F4F7),   // copilot's messages, text box
  border: Color(0xFFD0D5DD),
  error: Color(0xFFD64545),    // problems, mic while listening
  speaking: Color(0xFF3B6FD8), // mic while speaking
  panelRadius: 20,
  launcherSize: 52,
  launcherIcon: Icons.auto_awesome,
  launcherInset: Offset(16, 160), // from the bottom-right corner
),
```

Fonts come from the app's theme.

## Keys

| Header | Sent when | Backend uses it for |
|---|---|---|
| `X-Voice-Token` | always | access to the backend |
| `X-Llm-Api-Key` | `llmApiKey` is set | Claude, instead of its own key |

With the app's own key, the backend's spending cap and usage record do not apply
(the cost is the app owner's). Live calls always use the backend's speech key. Keys built into an app can be extracted from the app
file by anyone: use keys with a spending limit, and always HTTPS in production.

## Folder structure

```
lib/
  muso_copilot.dart            public API: MusoCopilot, CopilotFloater, CopilotControl, CopilotAdapter
  src/
    copilot.dart               setup and settings
    core/
      control.dart             CopilotControl: one thing on screen, and how to act on it
      route_observer.dart      which pages, sheets and dialogs are open
    screen/                    reading the screen
      reader.dart              walks the widget tree → ScreenSnapshot
      snapshot.dart            the snapshot sent to the backend, ids, name normalising
      tree.dart                widget-tree helpers (texts, labels, tap handlers)
      controls/
        fields.dart            text fields, chips, checkboxes, switches, radios, dropdowns
        buttons.dart           buttons, list rows, swipes
        dialogs.dart           date and time pickers
    actions/                   acting on the screen
      executor.dart            runs commands, waits for the app, reports what happened
      outcome.dart             the report sent back to the backend
      gestures.dart            finger drags (swipe)
    data/
      page_data.dart           JSON each page loaded from the app's server, read on request
    conversation/
      session.dart             the conversation: typed, phone speech or live call
      backend.dart             HTTP client: turns, health check, retry
      echo.dart                ignoring its own voice heard back through the mic
    voice/
      live_call.dart           live call: a LiveKit room with the backend's voice agent
      phone_speech.dart        the phone's own speech recognition and voice (fallback)
    ui/
      floater.dart             floating button and compact panel (last request and answer)
      cursor.dart              cursor drawn where the copilot taps or fills
      copilot_theme.dart       CopilotTheme: colours and launcher
      buttons.dart
test/                          widget tests per feature
```

## What it reads on screen

| Widget | Becomes | Named by |
|---|---|---|
| `TextField`, `TextFormField` | `text` | label, else the heading above, else hint |
| Read-only field that opens a picker on tap | `button` | its label |
| `DropdownButton`, `DropdownButtonFormField` | `choice` with its options | label, else heading |
| `RawChip`, `ChoiceChip`, `FilterChip` | `toggle` (grouped by heading) | its text |
| `Checkbox`, `Switch`, `CheckboxListTile`, `SwitchListTile` | `toggle` | the text beside it |
| `Radio`, `RadioListTile` (with or without `RadioGroup`) | `toggle`; turning one on picks it | the text beside it |
| Material buttons, `IconButton` (tooltip), FAB | `button` | text or tooltip |
| Icon-only tappables | `button` | accessibility label: `Semantics`, `Tooltip`, `Icon.semanticLabel` |
| `InkWell`, `GestureDetector`, `ListTile` with one text | `button` | that text |
| Tappable row with several texts in a list | `item` | its largest text (the person's name) |
| Open `showDatePicker` / `showTimePicker` | `text` | `date (YYYY-MM-DD)`, `time (HH:mm, 24-hour)` |
| Anything else | via an **adapter** | the adapter decides |

Also reported per control:
- **required**: a `*` by the label or heading (validators are never run: an app's may
  have side effects);
- **enabled**: disabled controls are reported, never acted on;
- **gestures**: `long_press` (widgets with `onLongPress`), `swipe_left` / `swipe_right`
  (rows inside a `Dismissible`);
- **errors**: validation messages under fields, sent with the screen.

Rules:
- Only the top layer counts: with a sheet or dialog open, nothing beneath it is listed.
- Hidden widgets (`Offstage`, `Visibility`, inactive tabs, zero opacity) are skipped.
- Pages on inner navigators (tabs with their own navigator) are detected by name.

## What it does

| Command | Effect |
|---|---|
| `{op: set, id, value}` | types, picks an option, ticks or switches |
| `{op: press, id}` | taps a button or list row |
| `{op: press, id, how: long_press \| swipe_left \| swipe_right}` | long-presses or swipes |
| `{op: open, screen}` | opens a registered page |

After each command it scrolls the control into view, then watches the app for up to
10 s: messages that appear (snackbars, errors), the page changing, loading indicators
(up to 5 s more after a page opens). That report goes back to the backend, which
decides the next step (up to 6 steps per user message).

## Page data

The copilot can answer from what a page loaded, not only what is drawn: "summarize
this", "what's his history", "when was the site visit", "why didn't it save".

- `init` hooks `HttpClient` (Dio and `http` go through it); no app code. An app's own
  `HttpOverrides` keeps working: the copilot passes requests through it.
- JSON responses are kept on the phone, per page, the last 12 for each. Nothing is sent
  until the backend asks: each turn lists only their address, size and field names.
- On request the body is shrunk first: keys that look secret (`token`, `password`,
  `otp`…) are hidden, empty values dropped, long text cut at 300 characters, lists
  shortened to fit about 8,000 tokens. Request headers are never read.
- The backend drops page data from the conversation once the user leaves that screen.
- Not captured: the copilot's own backend, non-JSON responses, bodies over 2 MB, and
  apps whose networking does not use `HttpClient`, and the web.

## The launcher

| Gesture | Does |
|---|---|
| Tap | Opens the panel |
| Drag | Moves it |
| Hold, speak, let go | Hold to talk: sent when let go, reply spoken once |

## Talking

| Mode | Hears | Speaks |
|---|---|---|
| Typing | the panel's text box | text only |
| Live call (default) | the backend's speech recognition, continuous | the backend's voice, streamed |
| Fallback | the phone's speech recognition | the phone's voice |

The live call runs over WebRTC, whose echo cancelling lets the user talk over the
copilot on Android and iPhone. It hangs up after 30 seconds with nobody talking
(`CopilotSession.liveQuiet`), except while waiting for a step done by hand. A dropped live call reconnects once; an unreachable server is reported
with the address tried, and a request that never arrived is retried once.

## Adapters

For a widget the rules cannot read (a custom picker, a search bar), return controls:

```dart
List<CopilotControl>? myPickerAdapter(Widget widget, String section) {
  if (widget is! MyPicker) return null;           // not mine
  return [CopilotControl(
    kind: 'choice', label: widget.title, options: widget.names, value: widget.selected,
    act: (value) async { widget.onPick('$value'); return null; },
  )];
}
```

## Not supported

| Not supported | Why / workaround |
|---|---|
| Other apps (WhatsApp, dialer, camera, file picker) | Outside the app; the copilot asks the user and waits |
| Icons with no label at all | Release builds keep no icon names: add a `tooltip` or `Semantics` label |
| Cupertino widgets (`CupertinoTextField`, `CupertinoSwitch`…) | Not read yet |
| `Slider`, `TabBar` tabs as tabs, `DropdownMenu` (Material 3) | Not read yet (tabs with text are read as buttons) |
| Swipe actions from packages (e.g. `flutter_slidable`) | Only `Dismissible`; others need an adapter |
| Drag and drop, pinch, maps, web views, canvas | No widget to read |
| Rows of long lists that are not built yet | The backend searches or filters instead |
| Right-to-left layouts | Swipe directions assume left-to-right |

## Tests

```
flutter test
```

`widgets_test.dart` and `controls_test.dart` cover the widget kinds, required fields,
labels, adapters and gestures; `snapshot_test.dart` ids, JSON and fill order;
`config_test.dart` and `floater_test.dart` settings, keys and theme;
`discovery_test.dart` the naming rules; `save_flow_test.dart` and
`overlay_save_test.dart` waiting for saves; `wait_for_user_test.dart` steps done by
hand; `offline_test.dart` retry and offline messages; `echo_test.dart` the echo filter.
