---
name: Smart Home Control System
description: Android control panel for household switches that separates what was asked from what the controller confirmed.
colors:
  primary: "#1E6B56"
  on-primary: "#FFFFFF"
  primary-container: "#CDE8DB"
  on-primary-container: "#0B3A2C"
  secondary: "#4B6359"
  secondary-container: "#D7E6DE"
  on-secondary-container: "#12302A"
  error: "#B3261E"
  error-container: "#F9DEDC"
  sage-ground: "#F1F4F0"
  surface: "#FFFFFF"
  surface-container-low: "#F7F9F6"
  surface-container: "#EDF1EE"
  surface-container-high: "#E3E9E5"
  surface-container-highest: "#DAE2DD"
  on-surface: "#15211C"
  on-surface-variant: "#4B5B54"
  outline: "#7D8E86"
  outline-variant: "#D5DED8"
  inverse-surface: "#233029"
  inverse-primary: "#84D3B5"
  status-pending: "#8A5300"
  status-pending-bg: "#FCEBCB"
  status-confirmed: "#1E6B56"
  status-confirmed-bg: "#D7EDE2"
  status-failed: "#B3261E"
  status-failed-bg: "#F9DEDC"
  status-unconfirmed: "#4D5870"
  status-unconfirmed-bg: "#E4E8F0"
  dark-primary: "#84D3B5"
  dark-on-primary: "#003828"
  dark-primary-container: "#1D4B3D"
  dark-on-primary-container: "#C9EEDD"
  dark-secondary-container: "#24423A"
  dark-error: "#F2B8B5"
  dark-ground: "#0E1412"
  dark-surface: "#161E1B"
  dark-surface-container: "#1B2420"
  dark-on-surface: "#E2EAE6"
  dark-on-surface-variant: "#A6B5AE"
  dark-outline-variant: "#2E3A35"
  dark-status-pending: "#F3C46B"
  dark-status-pending-bg: "#3A2C10"
  dark-status-confirmed: "#84D3B5"
  dark-status-confirmed-bg: "#173A2F"
  dark-status-failed: "#F2B8B5"
  dark-status-failed-bg: "#4A1714"
  dark-status-unconfirmed: "#B7C2D8"
  dark-status-unconfirmed-bg: "#262D3B"
typography:
  headline-medium:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "30px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.4px"
  title-large:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "22px"
    fontWeight: 700
    lineHeight: 1.27
    letterSpacing: "-0.2px"
  title-medium:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "17px"
    fontWeight: 700
    lineHeight: 1.41
    letterSpacing: "0px"
  title-small:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "15px"
    fontWeight: 600
    lineHeight: 1.33
    letterSpacing: "0px"
  body-large:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0px"
  body-medium:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.47
    letterSpacing: "0px"
  body-small:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "13px"
    fontWeight: 400
    lineHeight: 1.38
    letterSpacing: "0px"
  label-large:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "15px"
    fontWeight: 700
    lineHeight: 1.33
    letterSpacing: "0.1px"
  label-medium:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "13px"
    fontWeight: 700
    lineHeight: 1.23
    letterSpacing: "0.1px"
  label-small:
    fontFamily: "Atkinson Hyperlegible Next, sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.33
    letterSpacing: "0.2px"
  mono-data:
    fontFamily: "Atkinson Hyperlegible Mono, monospace"
    fontSize: "13px"
    fontWeight: 500
    fontFeature: "tnum"
rounded:
  field: "10px"
  button: "12px"
  panel: "14px"
  tile: "16px"
  dialog: "20px"
  sheet: "24px"
  pill: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  page: "20px"
  xl: "24px"
  xxl: "32px"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    typography: "{typography.label-large}"
    rounded: "{rounded.button}"
    height: "52px"
  button-secondary:
    backgroundColor: "transparent"
    textColor: "{colors.primary}"
    typography: "{typography.label-large}"
    rounded: "{rounded.button}"
    height: "52px"
  button-destructive:
    backgroundColor: "transparent"
    textColor: "{colors.error}"
    typography: "{typography.label-large}"
    rounded: "{rounded.button}"
    height: "52px"
  button-text:
    textColor: "{colors.primary}"
    typography: "{typography.label-large}"
    height: "48px"
  input-field:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body-large}"
    rounded: "{rounded.field}"
    padding: "14px"
  field-label:
    textColor: "{colors.on-surface}"
    typography: "{typography.label-medium}"
  read-only-field:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface}"
    typography: "{typography.body-large}"
    rounded: "{rounded.field}"
    padding: "12px 14px"
    height: "52px"
  panel:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.panel}"
  row-tile:
    textColor: "{colors.on-surface}"
    typography: "{typography.title-small}"
    padding: "12px 16px"
    height: "60px"
  row-tile-selected:
    backgroundColor: "{colors.secondary-container}"
  tag:
    backgroundColor: "{colors.secondary-container}"
    textColor: "{colors.on-secondary-container}"
    typography: "{typography.label-small}"
    rounded: "{rounded.pill}"
    padding: "3px 8px"
  tag-admin:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
  tag-general:
    backgroundColor: "{colors.surface-container-high}"
    textColor: "{colors.on-surface-variant}"
  status-tag-pending:
    backgroundColor: "{colors.status-pending-bg}"
    textColor: "{colors.status-pending}"
    rounded: "{rounded.pill}"
  status-tag-confirmed:
    backgroundColor: "{colors.status-confirmed-bg}"
    textColor: "{colors.status-confirmed}"
    rounded: "{rounded.pill}"
  status-tag-failed:
    backgroundColor: "{colors.status-failed-bg}"
    textColor: "{colors.status-failed}"
    rounded: "{rounded.pill}"
  status-tag-unconfirmed:
    backgroundColor: "{colors.status-unconfirmed-bg}"
    textColor: "{colors.status-unconfirmed}"
    rounded: "{rounded.pill}"
  control-tile-off:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.tile}"
    padding: "12px 10px 10px 14px"
  control-tile-pending:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.status-pending}"
    rounded: "{rounded.tile}"
  control-tile-on:
    backgroundColor: "{colors.primary-container}"
    textColor: "{colors.on-primary-container}"
    rounded: "{rounded.tile}"
  control-tile-inactive:
    backgroundColor: "{colors.surface-container}"
    textColor: "{colors.on-surface-variant}"
    rounded: "{rounded.tile}"
  nav-bar:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.on-surface-variant}"
    typography: "{typography.label-small}"
    height: "68px"
  nav-indicator:
    backgroundColor: "{colors.secondary-container}"
    textColor: "{colors.on-secondary-container}"
  app-bar:
    backgroundColor: "{colors.sage-ground}"
    textColor: "{colors.on-surface}"
    typography: "{typography.title-large}"
  snackbar:
    backgroundColor: "{colors.inverse-surface}"
    rounded: "{rounded.field}"
---

# Design System: Smart Home Control System

## Overview

**Creative North Star: "The Honest Switchboard"**

The app is a wall panel that tells the truth. A switch shows the last state the controller confirmed. A command in flight looks different from a command that landed, and a missing acknowledgment never passes for success. Every visual decision serves that separation: restrained sage and green, one amber voice for waiting, status always spoken as an icon plus a word.

The world comes from the submitted proposal and ERD wireframes and is refined through Material 3. A light sage ground holds white surfaces with hairline borders. Deep green fills the primary action. Secondary actions are outlined in the same green. Bold labels sit above every form control. Navigation is a four-tab bottom bar: Homes, Rooms, Activity, Setup. Density is comfortable and phone-first, with 52dp buttons and fields and 60dp list rows. The whole UI sets in Atkinson Hyperlegible Next. Atkinson Hyperlegible Mono appears only where the text is data.

Depth is flat. Nothing floats. Hierarchy comes from ground versus surface, hairline outlines, and tonal containers. Motion is short and functional: a 220ms ease-out-cubic state change on the control tile, a fade-forwards page transition, a skeleton pulse. All three respect the reduce-motion setting.

**Key Characteristics:**
- Sage ground (#F1F4F0) under white panels with 1px outline-variant hairlines.
- One deep green primary for filled actions, outlined secondaries in the same green.
- Status is always icon + word + color, never color alone.
- Pending is an amber outline and spinner. Confirmed ON is a green container fill.
- Atkinson Hyperlegible Next for all UI text. Atkinson Hyperlegible Mono for codes only.
- Zero elevation everywhere. Light and dark schemes share every rule.

## Colors

A restrained green-sage palette with one accent family and a separate four-state status set that never doubles as decoration.

### Primary
- **Switchboard Green** (primary): filled primary buttons, outlined button strokes and text, text buttons, focus borders on fields, the cursor, progress indicators, selected radios, the Open link on list rows, and the sign-in brand tile. In dark theme it becomes Mint Signal (dark-primary).
- **Pale Leaf** (primary-container): the fill of a control tile whose switch is confirmed ON, and the Admin level tag. Its text is Deep Forest (on-primary-container).

### Secondary
- **Muted Sage Green** (secondary-container): the bottom-nav selection pill, selected segmented buttons, selected row tint (at 60% alpha), selected channel tile, and the default Tag fill. Text on it is on-secondary-container.

### Neutral
- **Sage Ground** (sage-ground, the Material surfaceDim slot): scaffold background, app bar, and the pinned bottom action area. Dark: dark-ground.
- **Paper White** (surface): panels, fields, dropdown menus, dialogs, bottom sheets, nav bar, and resting control tiles. Dark: dark-surface.
- **Mist Containers** (surface-container-low through highest): read-only field fill (surface-container), disabled or unassigned tiles (surface-container), skeleton blocks and the General tag (surface-container-high).
- **Ink Green** (on-surface): all primary text. **Moss Grey** (on-surface-variant) carries secondary text, body-small, helpers, hints, inactive nav labels, and the default mono color.
- **Hairline Sage** (outline-variant): every panel border, field border, divider, and resting tile border. **Lichen** (outline) is for empty-state icons, unselected radios, and segmented button strokes.
- **Night Panel** (inverse-surface): snackbars, with inverse-primary for the snackbar action.

### Status
- **Amber Wait** (status-pending on status-pending-bg): Pending and Sending.
- **Confirmed Green** (status-confirmed on status-confirmed-bg): Confirmed. It shares the primary hue on purpose.
- **Fault Red** (status-failed on status-failed-bg): Failed. Same values as error.
- **Slate Unknown** (status-unconfirmed on status-unconfirmed-bg): Unconfirmed. A cool blue-grey, so it reads as neither success nor failure.

### Named Rules
**The Never Color Alone Rule.** Every status carries an icon and a word as well as a color: hourglass for Pending, check-circle for Confirmed, error for Failed, question for Unconfirmed. Switch thumbs show a check when ON and a cross when OFF.

**The Status Is Not Decoration Rule.** The four status pairs appear only on status. Amber never marks emphasis, and Slate never styles a neutral chip.

**The Confirmed Fill Rule.** A green container fill means the controller confirmed ON. Requested-but-unconfirmed states never get that fill.

## Typography

**Display Font:** none. The largest role is headline-medium.
**Body Font:** Atkinson Hyperlegible Next (Flutter family `Atkinson`, 400/500/600/700, bundled, OFL)
**Label/Mono Font:** Atkinson Hyperlegible Mono (Flutter family `AtkinsonMono`, 400/500, tabular figures)

**Character:** A legibility-first humanist sans with unambiguous letterforms, set bold for every heading and label. Its mono sibling shares the same skeleton, so codes sit next to names without a style clash.

### Hierarchy
- **Headline Medium** (700, 30/36, -0.4): the app name on sign-in only.
- **Title Large** (700, 22/28, -0.2): app bar titles and dialog titles.
- **Title Medium** (700, 17/24): section titles above panels and grids, and empty-state titles.
- **Title Small** (600, 15/20): row tile titles. Control tiles raise it to 700 for the appliance name.
- **Body Large** (400, 16/24): field input text, hints, read-only values, and dropdown text.
- **Body Medium** (400, 15/22): running text, snackbar and dialog content, and KeyValue values.
- **Body Small** (400, 13/18, Moss Grey): row subtitles, helpers, errors, and footnotes.
- **Label Large** (700, 15/20, +0.1): button text and the control tile state word (ON, OFF, Pending ON).
- **Label Medium** (700, 13/16, +0.1): bold field labels above controls, KeyValue labels, and the Open link.
- **Label Small** (600, 12/16, +0.2): tags and nav labels. The selected nav label is 700.
- **Mono Data** (500, 13 by default, tabular): hardware codes (DEMO-01), switch channels (S1..Sn), and request numbers. It is 12 in tile headers and section trailers, 14 in KeyValue, and 16 in a mono ReadOnlyField.

### Named Rules
**The Data In Mono Rule.** Mono marks machine identifiers only: hardware codes, channel codes, and request numbers. Names, states, times, and prose stay in Atkinson Hyperlegible Next.

**The Label Above Rule.** Every form control gets a bold label-medium label 6dp above it, as in the wireframes. Floating Material labels are not used.

## Layout

Single column, phone-first. Content sits in a centered column capped at 600dp wide, with a 20dp page gutter (spacing.page). Lists use 8dp top and 32dp bottom padding. A pinned bottom action area on the sage ground holds the primary action, padded 8dp top, 20dp sides, 12dp bottom. Section titles open with 24dp above and 8dp below. Fields stack with 16dp between them. Screens use the Gap scale (4, 8, 12, 16, 20, 24, 32) instead of ad hoc numbers.

The room control panel is a grid of 2 columns, or 3 above 520dp width. Tiles have a 1.3 aspect ratio and 12dp gaps. The tap target policy is Material padded: buttons are 52dp, text buttons 48dp, rows at least 60dp, and the nav bar 68dp. The layout holds at 360dp (verified in 18_small_room_control).

## Elevation & Depth

Flat by construction. App bar elevation and scrolled-under elevation are 0. The nav bar is at 0 and surfaceTint is transparent, so Material 3 never tints a surface. There are no shadows anywhere. Depth comes from three moves: sage ground under white surfaces, 1px outline-variant hairlines around panels and tiles, and tonal container fills for state. Dialogs (20dp) and bottom sheets (24dp top corners, drag handle) separate by surface color and scrim, not by shadow.

### Named Rules
**The Flat Ground Rule.** No surface casts a shadow. To separate something, use ground versus surface, a hairline, or a tonal container.

## Shapes

Soft, consistent rounded rectangles that step up with size: fields and snackbars 10dp, buttons, dropdown menus, and skeleton blocks 12dp, panels and channel tiles 14dp, control tiles 16dp, dialogs 20dp, sheet tops 24dp. Tags and the nav indicator are full pills. Borders are 1px hairlines at rest. Emphasis borders are 1.5dp (outlined buttons, the pending tile, error fields) or 2dp (focused field, selected channel tile). No sharp corners, no clipping shapes, no decorative geometry.

## Components

### Buttons
Confident and large, in the green of the wireframes.
- **Shape:** gently rounded (12dp), minimum height 52dp, label-large text.
- **Primary:** filled Switchboard Green with white text. Full width in pinned areas and forms.
- **Secondary:** outlined, a 1.5dp primary stroke with primary text, same size.
- **Destructive:** outlined in error red. The stroke is error at 70% alpha.
- **Text:** primary-colored and 48dp. Used for tertiary links and dialog actions. A destructive dialog action recolors to error.
- **Busy state:** BusyButton swaps the icon for an 18dp spinner (2.2 stroke) in the label color and disables itself until the action resolves.

### Chips / Tags
- **Style:** a pill (999 radius) with 3dp by 8dp padding, label-small text, and an optional 14dp leading icon.
- **Variants:** the default tag is secondary-container. The Admin level tag is primary-container with a shield icon. Power uses the default fill with a bolt icon. General uses surface-container-high with Moss Grey text.
- **Status tags:** each of the four status pairs, always with its status icon and word.

### Cards / Containers (Panel + RowTile)
- **Corner Style:** 14dp, clipped.
- **Background:** Paper White on the sage ground.
- **Shadow Strategy:** none (see Elevation & Depth).
- **Border:** 1px Hairline Sage. Rows are separated by 1px dividers inset 16dp from the start.
- **Rows:** 60dp minimum height, 16dp horizontal by 12dp vertical padding, title-small title, and a body-small subtitle 2dp below. An optional leading item sits 12dp from the text and a trailing item 8dp from it. The trailing item is often the Open link (label-medium primary text plus a 20dp chevron). A selected row tints to secondary-container at 60%.

### Inputs / Fields
- **Style:** filled Paper White with a 1px Hairline Sage border, a 10dp radius, 14dp padding, and body-large text. Hints are Moss Grey.
- **Focus:** the border becomes 2dp Switchboard Green. No glow.
- **Error / Disabled:** error border at 1.5dp (2dp focused), with error text in body-small error red, up to 3 lines. The disabled border is outline-variant at 60%.
- **Read-only:** ReadOnlyField is a surface-container fill with no border, a 10dp radius, and a 52dp minimum height. It uses mono at 16 when the value is a code.
- **Dropdown (Choice):** a full-width field look with an expand-more chevron, and a 12dp menu on Paper White.
- **Record details (KeyValue):** a 120dp label column in Moss Grey label-medium with a right-aligned value. Mono at 14 when the value is a code.

### Navigation
- **Bottom bar:** Homes, Rooms, Activity, Setup. Paper White, 68dp, elevation 0. The selected item sits on a Muted Sage Green pill indicator with a filled icon and 700 label. Unselected items are outlined icons with Moss Grey 600 labels.
- **App bar:** sage ground, no elevation, left-aligned title-large title. Title spacing is 4dp beside a back arrow and 20dp at a root.
- **Feedback:** floating snackbars on Night Panel with a 10dp radius. Dialogs are Paper White with a 20dp radius and title-large titles.
- **Loading and empty:** skeleton blocks in surface-container-high at 12dp radius, pulsing between 55% and 90% opacity over 1100ms (static at 80% under reduce motion). Empty states use a 40dp outline-colored icon, a title-medium title, and a Moss Grey body-medium line, centered.

### Room Control Tile (signature)
The control tile is where the honesty shows. It is a 16dp rounded tile in a 2-up grid. The top row holds the mono channel code (12, at 80% of the tile's text color) and an appliance icon (20dp, 85%). Below sit the appliance name in title-small 700 (up to 2 lines) and a 40dp state row with the label-large state word on the left and a control on the right.
- **OFF (confirmed):** Paper White, 1px Hairline Sage border, Moss Grey "OFF", and a Material switch with a cross thumb.
- **Pending / Sending:** Paper White, a 1.5dp Amber Wait border, the amber word "Pending ON" or "Sending", and a 20dp amber spinner (2.4 stroke) in place of the switch. The tile is locked. A tap explains that it is waiting for the controller.
- **ON (confirmed):** a Pale Leaf fill with a matching border, Deep Forest text, and the switch with a check thumb.
- **Unassigned / Disabled:** a surface-container fill with a matching border, Moss Grey text, the word "Unassigned" or "Disabled", and no switch.
- **Motion:** colors and borders animate over 220ms ease-out-cubic, and instantly under reduce motion.

The Setup channel picker reuses this language with a 14dp tile, a 2dp primary border when selected, and a status word with an icon (link, block, open circle).

## Do's and Don'ts

### Do:
- **Do** put screens on the sage ground (#F1F4F0) and group content in white 14dp panels with 1px outline-variant borders.
- **Do** give each form control a bold label-medium label above it, with helper text in body-small below.
- **Do** pair every status color with its icon and its word: Pending, Confirmed, Failed, Unconfirmed.
- **Do** show a switch as Pending (amber 1.5dp border, spinner, locked) until the controller acknowledges, and fill it Pale Leaf only on confirmed ON.
- **Do** set hardware codes, channel codes, and request numbers in Atkinson Hyperlegible Mono with tabular figures.
- **Do** use the Gap scale (4, 8, 12, 16, 20, 24, 32) and keep buttons and fields at 52dp.
- **Do** keep dark theme on the same rules, swapping only to the dark-* tokens.

### Don't:
- **Don't** add shadows or elevation. Depth is ground, hairline, and tonal fill.
- **Don't** show a requested state as if it were confirmed, or color a Pending tile with the ON fill.
- **Don't** use the status colors (amber, slate, the failed red) for emphasis or decoration.
- **Don't** use mono for names, labels, times, or prose.
- **Don't** use floating Material labels inside fields. The label sits above.
- **Don't** introduce a second accent hue beside Switchboard Green.
