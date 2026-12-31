# Slab rules

Rules that come from Ahmed, with the date he gave them. These are his numbers, not
defaults of the app's. A default of mine that he has corrected belongs here too, so
that the corrected value cannot quietly drift back.

## Bar spacing

**Maximum spacing in the slabs is 200 mm.** Given 31 Dec 2026: "the maximum bar
spacing in the slabs is 200 mm, not 300. 300 is far too wide."

The 300 mm cap was mine, not a considered choice, and it is superseded. `slabBar`
defaults to 200 and the panel test fails if a spacing over 200 is chosen.

The rest of the bar rule is unchanged and is stated on every sheet: the widest
spacing that meets the required area, rounded DOWN to the 25 mm grid, capped at the
200 mm maximum, ties going to the smaller bar.

## Minimum steel

`As,min = 0.15 % x b x t` for slabs. The value is used, the clause number is not
printed until it has been checked against his own copy of ECP 203.

## Coefficient

Open with him: `M = w L^2 / 8` with the support moment at a third of it (simply
supported), or the continuity coefficients for a panel continuous on four sides.
His call. It is asked on the panel row, not in a footnote.
