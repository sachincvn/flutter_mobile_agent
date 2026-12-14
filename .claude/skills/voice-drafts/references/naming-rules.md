# Naming rules: how a widget on screen is named

One contract, three readers:

- the **voice-drafts skill** writes step targets with it,
- the **Flutter SDK** (`packages/muso_copilot`, discovery) names what is on screen with it,
- the **checker** (`../muso-copilot-server/src/muso_server/knowledge/drafts.py`) validates drafts with it.

If a draft's target and the SDK's name for a widget differ, the step cannot run.
When this file changes, change `packages/muso_copilot/lib/src/screen/reader.dart` with it.

## 1. Normal form

Every label, section and title is compared in normal form: lower case, runs of
spaces made one, leading/trailing spaces and a trailing `*` or `:` removed.
`"select Buyer "` → `select buyer`; `"property sub-type *"` → `property sub-type`.

## 2. Screen

The page widget of the **current route**: its class name, as written in the
code (`AddLeadPage`, `ManageLeadsPage`). A dialog or bottom sheet does not
change the screen; the route under it does.

## 3. Targets

A target is `{ "kind": ..., "label": ..., "section": ... }`. `section` is
optional; add it only when the label repeats on the screen.

| kind | What it is on screen | `label` is |
|---|---|---|
| `text` | an editable text field (any `TextField` / `TextFormField`, e.g. `LeadratTextFormField`) | its `labelText`; if it has none, the **section** heading above it (the email field under the "email" heading is `email`) |
| `choice` | a picker that opens a list (`SelectableItemBottomSheet`), or a `DropdownButton` / `DropdownButtonFormField` | the picker's `title` (`select lead source`); a dropdown's `labelText`, else the section heading |
| `toggle` | a chip in a group (`RawChip`, `ChoiceChip`, `FilterChip`), a `Checkbox`, `Switch`, `Radio` or their list tiles | the chip's own text (`buy`, `flat`, `2 BHK`); for a checkbox, switch or radio the text beside it |
| `button` | anything tappable with exactly one text in it (`LeadratFormButton`, `LeadingIconWithText`, `TextButton`…) or a `tooltip` (`IconButton`, `FloatingActionButton`), or an icon-only tappable with an accessibility label (`Semantics`, `Icon.semanticLabel`) | that text, tooltip or accessibility label (`save`, `add email`) |

| `item` | a row in a scrolling list (`ListView`): a tappable (`GestureDetector`, `InkWell`, `ListTile`) with two or more texts | its **first** text (a lead card → the lead's name); its other texts are its value. Its inner buttons (`IconButton` with a tooltip) still count as buttons. The row's label usually comes from data → use `labelSlot` |

A `FloatingActionButton` with no tooltip is written `{ "kind": "button", "fab": true }`.

## 4. Section

The **section** of a widget is the nearest heading above it on the same
screen, in reading order: a standalone `Text` (or `Text.rich`) that is not
inside a field, button or chip. On Add Lead, the chips `buy` / `rent` are in
section `enquired for`; `flat` is in section `property type`.

Use `section` in a target when the label alone repeats on the screen:
`{ "kind": "choice", "label": "select user", "section": "assign to" }`.

## 5. What the SDK reads and does

| kind | Value it reports | How it acts |
|---|---|---|
| `text` | the controller's text | sets the controller's text (the page's own listeners run) |
| `choice` | the selected item's title(s); its options | calls the picker's own `onItemSelected` / `onItemsSelected` with the matching item(s) |
| `toggle` | selected or not (from the app's chip style, set once at `MusoCopilot.init`; ticked, on or picked for checkboxes, switches and radios) | calls the chip's `onPressed` / `onSelected`, or the checkbox's, switch's or radio's `onChanged`, when it must change |
| `button` | enabled or not | calls its `onPressed` / `onTap` |
| `item` | its other texts, joined with ` · ` | calls its `onTap` (a `press` step); `onLongPress` for `how: long_press`; a finger swipe for `how: swipe_left` / `swipe_right` inside a `Dismissible` |

Option matching for `choice` and `toggle`: exact normal-form match first, then
the one option that contains the words said. Two or more → the assistant asks.

## 6. Writing labels in drafts

- Copy the label **from the code**, as written: `labelText: "min. budget"` →
  `min. budget`. Never translate or tidy it.
- A label built at runtime (`text: state.isEmailFieldVisible ? "remove email" : "add email"`)
  → use the value the user sees when the step runs, and add a `question` if unsure.
- Chips whose texts come from data (property types, BHK) → the target label is
  the slot's value: `{ "kind": "toggle", "label": "", "labelSlot": "propertyType", "section": "property type" }`.

## 7. Required fields and gestures

- A `text` or `choice` is **required** when its label or the heading above it ends in
  `*`, or its form validator rejects an empty value. The backend refuses save, submit,
  create, update or finish while a required field is empty, unless the user insists.
- A `button` or `item` lists extra **gestures**: `long_press` (it has `onLongPress`),
  `swipe_left` / `swipe_right` (it sits in a `Dismissible`). A press step may name one
  with `"how"`; swipes need the user's yes, except on the page itself.
- A page swiped sideways (a `GestureDetector` with `onHorizontalDragEnd` and no `onTap`,
  most of the screen wide and tall) is a `button` labelled `page` with `swipe_left` /
  `swipe_right`: usually the next and previous record.
