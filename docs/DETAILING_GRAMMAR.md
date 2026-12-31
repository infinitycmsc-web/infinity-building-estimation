# Detailing sheet grammar — from ECP 203 detailing guide pages 50, 51, 55 (his reference)

A sheet is one DETAILING CASE from the code, not a beam type. Our project's beams are
grouped onto the cases. Each sheet carries, in this order, top to bottom:

1. The case drawing: elevation along the span at scale, supports as hatched columns, stirrups
   as dense ticks, section cut marks, and bar lines with leaders carrying callouts (2Ø16, 4Ø16,
   lap lengths, curtailment points). Below it, the separated bar layout: each bar drawn on its
   own line with its callout, its lap and its cut point.
2. The section beside the elevation, titled قطاع (س - س), with top steel labelled
   التسليح العلوي للكمرة, bottom steel التسليح السفلي للكمرة and كانات on the ties. Where the
   case needs one, a vertical section قطاع رأسي and a column-tie continuation detail
   (تفصيلة توضح استمرار كانات الأعمدة داخل عمق الكمرات).
3. The TYPE | Length rule table (the heart of the sheet). Letters a, b, d, e, f, h, k, m, n
   with the rule for each, one row per letter.
4. Beams' Table: Beam Type | Bot. Rft. Long, Short | Top Rft. Right, Mid., Left |
   Stirrups/m Right, Mid., Left | Remarks.
5. ملاحظات notes block.
6. Title in the code's form: شكل رقم (3-4) تفاصيل تسليح ... and the page number as -50-.

## Rule tables (as printed)

Case 3-4 — simple beam with cantilevers (page 50):
  a = Max. 0.10 Ln1
  b = Max. 0.125 Ln1
  d = Min. 1.00 Ln2
  e = Bigger of (12Ø or 25 cm)

Case 3-9 — simple beam, vertical loads only (page 51):
  a = Min. 0.15 Ln
  b = Max. 0.10 Ln
  e = Bigger of (12Ø or 25 cm)

Case 5-6 — continuous beam, adjacent spans within 20 percent (page 55):
  d = Min. 0.10 Ln1
  e = Min. 0.10 Ln2
  f = Min. 0.10 Ln3
  h = Max. 0.10 Ln1
  k = Min. 0.15 Ln2
  m = Min. 0.15 Ln3
  n = Bigger of (12Ø or 25 cm)

Notes block, repeated on all three pages:
  - يراعى دراسة اجهادات القص لتحديد كمية و مسافة توزيع الكانات المقاومة للقص
  - يراعى حساب الكانات الاضافية الخاصة بإمكان توقيع الأبعاد طبقا للبند (4-1-5-3)

## What this means for our sheets

- Group the project's beams onto the three cases by topology: simply supported (no cantilever),
  simple with a cantilever, continuous (more than one span). A beam's type label becomes the
  case plus its section, not a serial number.
- Every sheet prints its case rule table, computed from the actual spans of the beams in that
  case, with the letter shown on the drawing at the place it governs.
- Bar callouts belong on the drawing with leaders, not only in the table.
- Beams' Table carries Stirrups/m for Right, Mid. and Left separately.
- Arabic throughout, drawn with pw.Text + Amiri + textDirection.rtl (verified shaping), never
  through the raw canvas drawString until that path is proven to shape.
- Sheet title in the code's form and the page number as -NN-.
