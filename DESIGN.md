---
name: PMA Internal Tools
version: 1.0
source: Landed (formalitygroup/Landed) desktop theme, Dec 2026
colors:
  ink: "#0F1B3D"          # headings, primary text
  ink-2: "#56607D"        # secondary text, table headers
  ink-3: "#8D95AE"        # hints, disabled, metadata
  page: "#F3F5F9"         # app background
  surface: "#FFFFFF"      # cards, tables, panels
  line: "#E1E5EE"         # borders, dividers
  line-2: "#ECEFF5"       # inner cell dividers
  header-row: "#F7F9FC"   # table header background
  hover: "#F5F8FD"
  selected: "#EAF3FC"
  primary: "#1475B0"      # the ONE accent: links, primary button, focus, selection
  success: "#248A3D"
  warning: "#B25000"
  danger: "#D70015"
typography:
  family: '"Plus Jakarta Sans Variable", "Plus Jakarta Sans", Inter, -apple-system, "Segoe UI", Roboto, sans-serif'
  mono: 'ui-monospace, "SF Mono", Menlo, monospace'
  load: 'https://cdn.jsdelivr.net/npm/@fontsource-variable/plus-jakarta-sans@5/index.css'
  scale: { xs: 11px, sm: 12px, body: 13.5px, md: 15px, lg: 17px, xl: 20px, h2: 24px, h1: 28px }
  weights: { body: 500, label: 600, heading: 700 }
  tracking: { headings: -0.02em, body: 0 }
radius: { control: 8px, card: 12px, modal: 16px }
shadow:
  card: "0 1px 2px rgba(15,27,61,.05), 0 1px 3px rgba(15,27,61,.04)"
spacing: { unit: 4px, card-padding: 20px, grid-gap: 16px, card-header-height: 56px, table-row-height: 44px, table-header-height: 40px }
---

# PMA Internal Tools: design rules

The house style for every internal PMA tool (Onsite, Site Shop, Stocktake, Landed, dashboards).
Agents building or restyling any of these tools read this file first and follow it.

## Feel

Industrial but clean. It should read like a well-run control room, not a startup landing page.
People in the warehouse, accounts, management and sales all use these tools, so keep the design
plain but don't make it so simple it talks down to them.
White surfaces on a cool grey page, with navy text and one blue accent. Show real data in dense
layouts with calm spacing. Neutral is the default, and colour is only used when it means something.

## Hard no's

These are why output looks "AI-generated". Never use them:

- Coloured tiles or KPI cards with tinted backgrounds
- Coloured accent stripes or left borders on cards, and tinted card headers
- Rounded pill/badge labels with pastel fills. Show status as text, with a 6px square or dot in the status colour if needed
- Muted pastel "AI" palettes, purple-to-blue gradients, glow effects
- Emoji or decorative icons in headings
- Filler copy: taglines, "Welcome back!", motivational lines, explanations nobody asked for
- Big hero sections on internal tools. Open straight on the data

## Colour use

- Neutrals do 95% of the work: ink, ink-2 and ink-3 on surface and page.
- `primary` is the only accent. Use it for the primary button, links, the selected row, the focus ring and the active nav item.
- `success`, `warning` and `danger` are text colours for status and variances (for example a negative stock variance in danger). Never fill a whole card or tile with them.
- Charts use ink-2 or primary for the main series and line for gridlines. Use a status colour only when the data means good or bad.

## Layout

- Desktop first and phone safe. Put a sticky top bar (white at 92% with backdrop blur and a bottom border) over the content.
- Main column plus an optional right rail (about 340 to 430px) for summary and activity.
- Cards are white with a 1px `line` border, 12px radius and the `card` shadow. The header row is 56px high with a title in 15px/700 ink, and actions sit on the right.
- KPI rows use a 4-column grid with a 16px gap. Each KPI shows a 12px/600 ink-2 label, a 24–28px/700 ink value and an optional delta in a status colour. Keep the card background white.

## Tables (the core component)

- Use 13.5px body text and 44px rows with `line-2` cell dividers.
- Header cells are 12px/700 ink-2 on `header-row`, 40px high, with a `line` bottom border.
- Right-align numbers and use tabular figures (`font-variant-numeric: tabular-nums`).
- Rows use the `hover` colour on hover and the `selected` colour when selected.
- Sticky headers for long tables. Show money as NZD, e.g. $1,234.50.

## Controls

- Primary button: `primary` fill, white text, 8px radius, 36px high on desktop (44px on touch), 600 weight.
- Secondary button: white fill, 1px `line` border, ink text.
- Inputs: white, 1px `line` border, 8px radius, 36px high, with a 2px `primary` focus ring.
- Wording: say exactly what the button does ("Upload stocktake", "Approve"), never "Get started".

## Copy

- NZ English spelling. Dates as 10 Dec 2026, with 24-hour or am/pm times kept consistent within each tool.
- Labels are short nouns and give no explanation unless the user asked for one.
- Empty states use one line, e.g. "No variances over 2%."

## Phone

On phones, follow iOS conventions: 44px minimum tap targets, bottom sheets with a 28px top radius,
and 17px body text. Keep the same colours. Landed's mobile view is the reference.
