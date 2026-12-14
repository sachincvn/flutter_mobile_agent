# Changelog

## Unreleased

### Fixes
- A lazy list with rows past the screen adds a screen message ("Source: more rows below
  those shown; find one with its search box"): an option further down looked missing,
  so a request like "source Facebook" picked wrongly first.
- Ending the live call releases the audio session: on iOS the mic stayed on. (Muting the
  mic before disconnecting instead left the next call silent.)
- Noise: the mic uses a high-pass filter as well; talking over a reply takes two words,
  so a cough does not cut it off.
- A spoken request never opens the panel, not even for a question: it is answered by
  voice and the note; the panel opens when the user taps.
- A failed request hangs up the live call: the mic stayed on with nothing listening.
- Hold to talk clears old words only on a call already open; on a new call it dropped
  the first words.
- **Hold to talk** ends the turn on the agent when let go and takes its last words
  from it, instead of guessing with a 600 ms wait; words heard late no longer start a
  second request. Letting go before the call opened no longer leaves the mic on.
- Replies with a character outside ASCII (₹, –, Hindi) were dropped by the voice agent:
  `livekit_client`'s `sendText` declares the size in UTF-16 units. Text now goes
  through `streamText` with its UTF-8 size.
- Tap and hold show **Connecting…** until the mic is really on (a tick when held);
  a tap while connecting cancels.
- Reading the screen no longer runs form validators to tell if a field is required.
  An app validator with side effects (one that reports the field invalid to the app)
  undid the value just typed, so a typed phone number failed on save. Required now
  comes only from a `*` by the label or heading.

### Hold to talk, streamed replies
- **Hold to talk.** Hold the launcher, speak, let go: heard through the live call (the
  phone's own engine when there is none); the reply is spoken once.
- **No panel while talking.** On a call the panel stays closed; a small note beside
  the launcher shows what is heard, then the answer in up to three lines (hidden while
  the cursor acts). Tap it, or the launcher, for the panel; the call goes on.
- **Streamed replies.** Voice turns stream the answer; each whole sentence is spoken as
  it arrives instead of after the full reply.

### Page swipes and answers
- A page swiped sideways (next or previous record) is read as a `page` button with
  `swipe_left` / `swipe_right`; the copilot calls its drag-end with a fling.
- Answers show in full (the panel scrolls); lines starting "- " are a list with the
  label before a colon in bold, and are spoken as sentences.

### Page data
- The copilot can read what the open page loaded from the app's server, on request:
  summaries, history, details not on screen, why a save failed. Captured through
  `HttpClient` with no app code, kept on the phone, listed by address and size in each
  snapshot (`data`), and sent shrunk (secrets hidden, lists cut) only for a `read`
  command.

### How it behaves
- **Floating panel, only when needed.** The last request and answer as two bubbles
  under a small header (minimise, close), and a text field whose one button is the
  mic, or send once something is typed. It opens only for a question, a step to
  do by hand, or a problem; otherwise the copilot works with the cursor and a short
  final answer shows on its tag. `hint` is now the field's placeholder (short, default
  `Ask anything`). Drag it anywhere.
- **Cursor and haptics.** A small pointer-arrow cursor glides to each control, with a
  tag saying what comes next ("Typing “Rahul”", "Opening Rahul Sharma"), and presses
  it; the phone gives a light tap on a press and a soft click on a fill. Between the
  steps of one task it stays put with a soft pulse at its tip instead of disappearing.
- **Working in the background.** While the copilot works the launcher stays; tapping it
  opens the panel and the task goes on. A new message, typed or spoken (also while it
  thinks), cancels the task under way and is sent with an `interrupted` report; the
  spinner in the input bar stops it.
- **Reformatting fields.** After typing, a field's `onChanged` gets what the field holds
  once its own listeners ran (a phone field that strips spaces or a country code).
- **Loading placeholders skipped.** Skeleton/shimmer rows (made-up texts) are not read,
  and count as loading.
- **Multi-step tasks carry on.** A reply with `follow` makes the app wait for what its
  commands bring up (search results loading) and report back, so "call Rahul" searches,
  opens the row and calls instead of stopping after the search.
- **Bottom-navigation tabs open in place.** New `tabs` setting: opening a tab goes back
  to the first page and calls the app's tab switch, so the bottom bar stays.

### Faster, timed, dated
- Shorter pauses: the cursor glides in 260 ms, points 380 ms at the first action of a
  reply and 260 ms at the next, and a fill waits 120 ms (was 350). A press that changes
  nothing visible is reported after about 1.8 s (was 3 s).
- Timing in the debug log: each turn's round trip split into server, Claude and network
  (from the backend's `Server-Timing` header), the app's time per action, and speaking.
- Each turn sends `now`, the phone's local time with its offset, so the backend can work
  out "tomorrow at 10".

### Live call
- **Runs over LiveKit (WebRTC).** The phone joins a room the backend hands out
  (`POST /v1/live`) and the backend's voice agent hears and speaks there. WebRTC's echo
  cancelling lets the user talk over a reply on iPhone too (it used to mute the mic), and
  copes with weak networks. Replaces the WebSocket stream, `record`, `flutter_pcm_sound`
  and `audio_session`; adds `livekit_client` (2.11: later ones clash with common app
  packages).
- `speechApiKey` is gone: live calls use the backend's speech key.
- A live call hangs up after 30 seconds with nobody talking (was 60): silence is billed.
- One call at a time: a second start while a call connects waits for it, and a call
  that connects after the user stopped is hung up (it used to stay open, mic on).

### Setup
- Renamed from `mobile_agent` to `muso_copilot`; code split into layers (`core`,
  `screen`, `actions`, `conversation`, `voice`, `ui`).
- `MusoCopilot.init` settings: `title`, `hint`, `isPage`, `speechLocale`, `routes`, `tabs`,
  `adapters`, `chipSelected`.
- `CopilotTheme`: colours, corner radius and launcher; by default the app's own colour scheme.
- Optional `llmApiKey` and `speechApiKey`: the app's own AI keys, sent to the backend.

### Reading the screen
- Icon-only controls named by their accessibility label (`Semantics`, `Tooltip`,
  `Icon.semanticLabel`).
- Required fields: a `*` on the label or heading, or a validator that rejects empty.
- Checkbox, switch, radio (old and new APIs) and their list tiles; dropdowns.
- Long press, and swipes on `Dismissible` rows.

### Docs
- `README.md` (setup, settings, what is supported), `docs/ARCHITECTURE.md` (how it
  works), `AGENTS.md` (guide for AI coding agents).
