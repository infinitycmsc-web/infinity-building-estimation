# -*- coding: utf-8 -*-
"""DXF writer for the structural model: multi-sheet package, layers an Egyptian office recognises.
Text is ASCII on purpose: R12 DXF has no reliable Arabic codepage, so Arabic lives in the PDF set.
"""
import math, sys
sys.path.insert(0, '/workspace/shop')
import sched as S

def p(c, v): return f"{c}\n{v}\n"

# The reinforcement basis, in one place. The design strength is the grade
# divided by 1.15 - the same rule the app and the delivered sheets use
# (B500 -> 435). Nothing below types a grade or a strength of its own.
STEEL_GRADE = 500.0
STEEL_DESIGN = STEEL_GRADE / 1.15
STEEL_LABEL = f'B{STEEL_GRADE:.0f} (fy design {STEEL_DESIGN:.0f} MPa)'
STEEL_SHORT = f'B{STEEL_GRADE:.0f}' 

# ---------- layers ----------
LAYERS = [
    ('0cols', 7), ('0foot', 8), ('0b25', 5), ('0b12', 4), ('0s20', 3), ('0s12', 6),
    ('0s14', 2), ('0voids', 9), ('0wall', 1), ('REBAR', 1), ('MARK', 30), ('DIM', 8),
    ('TEXT', 7), ('TITLE', 7), ('SHEET', 7), ('AXIS', 8), ('HATCH', 253),
]

class DxfWriter:
    def __init__(self, units=6):
        self.units = units
        self.body = []
        self.ox = self.oy = 0.0
        self.sheets = []
    # --- primitives in local sheet coordinates ---
    def line(self, layer, x1, y1, x2, y2):
        x1, y1, x2, y2 = x1+self.ox, y1+self.oy, x2+self.ox, y2+self.oy
        self.body.append(p(0,'LINE')+p(8,layer)+p(10,f"{x1:.4f}")+p(20,f"{y1:.4f}")+p(11,f"{x2:.4f}")+p(21,f"{y2:.4f}"))
    def poly(self, layer, pts, closed=True):
        s = p(0,'LWPOLYLINE')+p(8,layer)+p(90,len(pts))+p(70,1 if closed else 0)
        for x,y in pts: s += p(10,f"{x+self.ox:.4f}")+p(20,f"{y+self.oy:.4f}")
        self.body.append(s)
    def rect(self, layer, x1, y1, x2, y2):
        self.poly(layer, [(x1,y1),(x2,y1),(x2,y2),(x1,y2)], True)
    def circle(self, layer, x, y, r):
        self.body.append(p(0,'CIRCLE')+p(8,layer)+p(10,f"{x+self.ox:.4f}")+p(20,f"{y+self.oy:.4f}")+p(40,f"{r:.4f}"))
    def text(self, layer, x, y, h, txt):
        self.body.append(p(0,'TEXT')+p(8,layer)+p(10,f"{x+self.ox:.4f}")+p(20,f"{y+self.oy:.4f}")+p(40,f"{h:.3f}")+p(1,txt))
    def ctext(self, layer, x, y, h, txt):
        self.text(layer, x-0.5*h*0.55*len(txt), y-h*0.35, h, txt)
    # --- sheet frame ---
    def sheet(self, num, total, title, sub, w=30.0, h=20.0, gap=4.0):
        self.ox, self.oy = 0.0, len(self.sheets)*(h+gap)
        self.sheets.append(num)
        self.rect('SHEET', 0, 0, w, h)
        self.rect('SHEET', 0.6, 0.6, w-0.6, h-0.6)
        # title block bottom-right
        tw, th = 8.2, 3.2
        x0, y0 = w-0.6-tw, 0.6
        self.rect('TITLE', x0, y0, w-0.6, y0+th)
        self.line('TITLE', x0, y0+th-1.0, w-0.6, y0+th-1.0)
        self.line('TITLE', x0, y0+th-2.0, w-0.6, y0+th-2.0)
        self.line('TITLE', x0, y0+th-2.7, w-0.6, y0+th-2.7)
        self.text('TITLE', x0+0.15, y0+th-0.75, 0.30, 'INFINITY  -  STRUCTURAL')
        self.text('TITLE', x0+0.15, y0+th-1.75, 0.26, title)
        self.text('TITLE', x0+0.15, y0+th-2.45, 0.18, sub)
        self.text('TITLE', x0+0.15, y0+0.20, 0.16, f'SCALE 1:50   UNITS: METRES   SHEET {num} OF {total}')
        # one preliminary-result line on every sheet (ASCII: R12 DXF cannot carry Arabic)
        self.text('TEXT', 0.8, 0.85, 0.17,
                  'PRELIMINARY RESULTS FOR REVIEW - FINAL DESIGN IS THE RESPONSIBILITY OF THE STRUCTURAL ENGINEER')
        return w, h
    def save(self, path):
        head  = p(0,'SECTION')+p(2,'HEADER')
        head += p(9,'$ACADVER')+p(1,'AC1009')
        head += p(9,'$INSUNITS')+p(70,self.units)
        head += p(9,'$MEASUREMENT')+p(70,1)
        head += p(9,'$EXTMIN')+p(10,0.0)+p(20,0.0)+p(30,0.0)
        head += p(9,'$EXTMAX')+p(10,30.0)+p(20,float(len(self.sheets))*22.0)+p(30,0.0)
        head += p(0,'ENDSEC')
        # TABLES: layer table so his office sees named layers with colours
        tab  = p(0,'SECTION')+p(2,'TABLES')
        tab += p(0,'TABLE')+p(2,'LAYER')+p(70,len(LAYERS))
        for name, color in LAYERS:
            tab += p(0,'LAYER')+p(2,name)+p(70,0)+p(62,color)+p(6,'CONTINUOUS')
        tab += p(0,'ENDTAB')+p(0,'ENDSEC')
        out = head + tab + p(0,'SECTION')+p(2,'ENTITIES') + "".join(self.body) + p(0,'ENDSEC')+p(0,'EOF')
        open(path,'w').write(out)
        return len(self.body)

# ---------- helpers ----------
def axis_bubbles(w, xs, ys, ox, oy, r=0.45):
    for i, x in enumerate(xs):
        w.circle('AXIS', ox+x, oy-1.5, r)
        w.ctext('AXIS', ox+x, oy-1.5, 0.30, str(i+1))
        w.line('AXIS', ox+x, oy-0.05, ox+x, oy-1.05)
    for j, y in enumerate(ys):
        w.circle('AXIS', ox-1.5, oy+y, r)
        w.ctext('AXIS', ox-1.5, oy+y, 0.30, chr(65+j))
        w.line('AXIS', ox-0.05, oy+y, ox-1.05, oy+y)

def dim_chain(w, xs, y, label=None, vertical=False):
    """dimension string with ticks and span text between consecutive grid lines"""
    for i in range(len(xs)-1):
        a, b = xs[i], xs[i+1]
        if vertical:
            w.line('DIM', y, a, y, b)
            w.line('DIM', y-0.15, a, y+0.15, a)
            w.line('DIM', y-0.15, b, y+0.15, b)
            w.ctext('DIM', y+0.35, (a+b)/2, 0.16, f'{b-a:.2f}')
        else:
            w.line('DIM', a, y, b, y)
            w.line('DIM', a, y-0.15, a, y+0.15)
            w.line('DIM', b, y-0.15, b, y+0.15)
            w.ctext('DIM', (a+b)/2, y+0.30, 0.16, f'{b-a:.2f}')

def table(w, x, y, cols, widths, rows, rh=0.55, hh=0.42, layer='TEXT'):
    """simple ruled table, y is the top edge, rows drawn downward"""
    tw = sum(widths)
    n = len(rows)+1
    w.rect('DIM', x, y-n*rh, x+tw, y)
    w.line('DIM', x, y-rh, x+tw, y-rh)
    cx = x
    for c, wd in zip(cols, widths):
        w.text(layer, cx+0.10, y-rh+0.15, 0.20, c)
        cx += wd
    for i, row in enumerate(rows):
        yy = y - rh*(i+2)
        if i % 2 == 1:
            w.line('DIM', x, yy+rh, x+tw, yy+rh)
        cx = x
        for cell, wd in zip(row, widths):
            w.text(layer, cx+0.10, yy+0.16, 0.18, str(cell))
            cx += wd
    cx = x
    for wd in widths[:-1]:
        cx += wd
        w.line('DIM', cx, y-n*rh, cx, y)
    return y - n*rh

AR2EN = {
 'قاعدة — شبكة سفلية // الطول': 'Footing bottom mesh - long',
 'قاعدة — شبكة سفلية // العرض': 'Footing bottom mesh - short',
 'قاعدة — أشاير العمود': 'Footing - column dowels',
 'عمود — حديد رئيسي': 'Column - main bars',
 'عمود — كانات': 'Column - ties',
 'بلاطة — سفلي // العرض (قطعة 1)': 'Slab bottom - short, piece 1',
 'بلاطة — سفلي // العرض (قطعة 2 + تراكب)': 'Slab bottom - short, piece 2 + lap',
 'بلاطة — سفلي // الطول': 'Slab bottom - long',
 'بلاطة — شريط علوي // العرض': 'Slab top strip - short',
 'بلاطة — شريط علوي // الطول': 'Slab top strip - long',
 'بلاطة سوليد — رئيسي // العرض': 'Solid slab main - short',
 'بلاطة سوليد — توزيع // الطول': 'Solid slab distribution - long',
 'بلاطة سوليد — علوي عند الكمرات': 'Solid slab top at beams',
 'كمرة // الطول — سفلي': 'Beam long - bottom',
 'كمرة // الطول — علوي': 'Beam long - top',
 'كمرة // الطول — كانات': 'Beam long - stirrups',
 'كمرة // العرض — سفلي': 'Beam short - bottom',
 'كمرة — العرض — علوي': 'Beam short - top',
 'كمرة // العرض — علوي': 'Beam short - top',
 'كمرة // العرض — كانات': 'Beam short - stirrups',
}
SHAPE_EN = {'L أفقي': 'L horiz', 'رأسي': 'vert', 'مستقيم + تراكب': 'straight + lap',
            'مغلق 135°': 'closed 135', 'مستقيم': 'straight', 'L 90°': 'L 90'}
def en(s):
    import re as _r
    s = _r.sub(r'قاعدة [0-9.]+ —', 'قاعدة —', s)
    s = AR2EN.get(s, s)
    for k, v in SHAPE_EN.items():
        s = s.replace(k, v)
    return s.encode('ascii', 'replace').decode('ascii')

# ---------- sheet builders ----------
def sheet_footing_plan(w, n, total, xs, ys, feet, foot_types, col_b, col_d, code):
    w.sheet(n, total, 'FOOTING + COLUMN PLAN', f'{code} 203  -  C25/30  -  {STEEL_SHORT}')
    ox, oy = 4.0, 6.5
    for x in xs: w.line('AXIS', ox+x, oy+ys[0]-1.2, ox+x, oy+ys[-1]+1.2)
    for y in ys: w.line('AXIS', ox+xs[0]-1.2, oy+y, ox+xs[-1]+1.2, oy+y)
    axis_bubbles(w, xs, ys, ox, oy)
    by_mark = {t['size']: t['mark'] for t in foot_types}
    for f in feet:
        fs = f['size']
        w.rect('0foot', ox+f['x']-fs/2, oy+f['y']-fs/2, ox+f['x']+fs/2, oy+f['y']+fs/2)
        w.rect('0cols', ox+f['x']-col_b/2, oy+f['y']-col_d/2, ox+f['x']+col_b/2, oy+f['y']+col_d/2)
    # one mark label per type
    for t in foot_types:
        f = next(f for f in feet if f['size'] == t['size'])
        w.text('MARK', ox+f['x']-t['size']/2, oy+f['y']-t['size']/2-0.42, 0.17,
               f"{t['mark']} {t['size']:.2f}")
    w.text('MARK', ox-2.4, oy+ys[-1]-0.9, 0.18, 'C1 30x60')
    dim_chain(w, [ox+x for x in xs], oy+ys[0]-2.4)
    dim_chain(w, [oy+y for y in ys], ox+xs[0]-2.4, vertical=True)
    rows = [[t['mark'], f"{t['size']:.2f}x{t['size']:.2f}", '0.45', str(t['count']),
             f"16 @200 both ways, L={t['bar_len']:.2f} m"] for t in foot_types]
    table(w, 18.2, 18.4, ['MARK','SIZE m','DEPTH','No.','BOTTOM MESH'],
          [1.2, 1.5, 1.1, 0.9, 5.4], rows, rh=0.55)
    w.text('TEXT', 18.2, 19.0, 0.22, 'FOOTING SCHEDULE')
    w.text('TEXT', ox+xs[0], oy+ys[-1]+1.5, 0.24,
           f"{len(feet)} footings, {len(foot_types)} types  -  {len(xs)}x{len(ys)} = {len(xs)*len(ys)} columns C1  -  sizes limited by clear spacing")
    w.text('TEXT', ox, 3.2, 0.17,
           'F2 is smaller because the clear distance between axes B and C is 1.40 m: a 1.80 m footing would run into its neighbour.')

def sheet_footing_detail(w, n, total, foot_h, col_b, col_d, code, C, foot_types, dia=16, sp=0.20):
    w.sheet(n, total, 'FOOTING DETAILS + L-BARS', f'{code} 203  -  cover 50mm  -  bar 16mm')
    bx = 2.6
    for k, t in enumerate(foot_types):
        foot = t['size']; horiz = t['horiz']; vert = t['vert']; nb = t['bars']
        ox, oy = bx + k*9.4, 14.0
        w.rect('0foot', ox, oy, ox+foot, oy+foot)
        for i in range(nb):
            tt = 0.05 + i*(foot-0.10)/(nb-1)
            w.line('REBAR', ox+tt, oy+0.05, ox+tt, oy+foot-0.05)
            w.line('REBAR', ox+0.05, oy+tt, ox+foot-0.05, oy+tt)
        w.rect('0cols', ox+foot/2-col_b/2, oy+foot/2-col_d/2, ox+foot/2+col_b/2, oy+foot/2+col_d/2)
        w.text('MARK', ox, oy+foot+0.30, 0.20, f"{t['mark']}  {foot:.2f} x {foot:.2f} x {foot_h*100:.0f}  -  {nb} T16 each way @200")
        dim_chain(w, [ox, ox+foot], oy-0.35)
        # section through the same footing
        sx, sy = ox, oy-4.6
        w.rect('0foot', sx, sy, sx+foot, sy+foot_h)
        w.rect('0cols', sx+foot/2-col_b/2, sy+foot_h, sx+foot/2+col_b/2, sy+foot_h+0.75)
        for kk in range(3):
            yy = sy + C['c_foot'] + dia/1000/2 + kk*0.09
            leg = foot_h - 2*C['c_foot']
            w.line('REBAR', sx+C['c_foot']+0.05, yy, sx+foot-C['c_foot']-0.05, yy)
            w.line('REBAR', sx+C['c_foot']+0.05, yy, sx+C['c_foot']+0.05, yy+leg)
            w.line('REBAR', sx+foot-C['c_foot']-0.05, yy, sx+foot-C['c_foot']-0.05, yy+leg)
        for dx in (-0.09, 0.09):
            w.line('REBAR', sx+foot/2+dx, sy+foot_h+0.70, sx+foot/2+dx, sy+C['c_foot']+0.10)
        w.text('MARK', sx, sy+foot_h+0.95, 0.18, f"SECTION  {t['mark']}  L-bars {dia} @200")
        # bar shape
        px, py = sx, sy-1.9
        w.line('REBAR', px, py, px+horiz, py)
        w.line('REBAR', px, py, px, py+vert)
        w.line('REBAR', px+horiz, py, px+horiz, py+vert)
        w.text('TEXT', px, py-0.45, 0.15, f"horiz {horiz:.2f} + 2 x {vert:.2f}  -  2 x half dia  =  {t['bar_len']:.2f} m per bar")
        w.text('TEXT', px+horiz/2-0.3, py-0.85, 0.15, f'{horiz:.2f}')
        w.text('TEXT', px+horiz+0.12, py+vert/2, 0.15, f'{vert:.2f}')
    w.text('TEXT', 2.6, 2.6, 0.17,
           f"development from face of column = {C['dev']} db = {C['dev']*C['col_dia']/1000:.2f} m;  cover {C['c_foot']*1000:.0f} mm;  "
           f"bars bent up at both ends into the footing depth")
    w.text('TEXT', 2.6, 2.0, 0.17,
           'L-bar = horizontal run + two vertical legs, cut length per bar as scheduled; laps staggered 50%.')

def sheet_column(w, n, total, xs, ys, col_b, col_d, code, C, story, floors):
    w.sheet(n, total, 'COLUMN PLAN + SCHEDULE', f'{code} 203  -  C25/30  -  {STEEL_SHORT}')
    ox, oy = 4.0, 5.0
    for x in xs: w.line('AXIS', ox+x, oy+ys[0]-0.8, ox+x, oy+ys[-1]+0.8)
    for y in ys: w.line('AXIS', ox+xs[0]-0.8, oy+y, ox+xs[-1]+0.8, oy+y)
    for x in xs:
        for y in ys:
            w.rect('0cols', ox+x-col_b/2, oy+y-col_d/2, ox+x+col_b/2, oy+y+col_d/2)
    w.text('MARK', ox-2.6, oy+ys[-1]-1.0, 0.20, f'C1  {col_b*100:.0f} x {col_d*100:.0f}')
    # tie detail
    tx, ty = ox+xs[-1]+3.2, oy+ys[-1]-2.2
    w.rect('0cols', tx, ty, tx+col_b, ty+col_d)
    w.rect('REBAR', tx+0.04, ty+0.04, tx+col_b-0.04, ty+col_d-0.04)
    for (px, py) in [(tx+0.04,ty+0.04),(tx+col_b-0.04,ty+0.04),(tx+0.04,ty+col_d-0.04),(tx+col_b-0.04,ty+col_d-0.04)]:
        w.circle('REBAR', px, py, 0.035)
    w.text('MARK', tx, ty+col_d+0.30, 0.20, 'TIE 10 @150  closed 135 hooks')
    w.text('TEXT', tx, ty-0.40, 0.16, f'tie length = {2*((col_b-2*C["c_col"])+(col_d-2*C["c_col"]))+0.20:.2f} m')
    # schedule table
    ncol = len(xs)*len(ys)
    rows = [
        ['C1', f'{col_b*100:.0f}x{col_d*100:.0f}', f'8 T{C["col_dia"]}', 'T10 @150', f'{floors}', f'{ncol}'],
    ]
    table(w, 1.2, 18.8, ['MARK','SIZE cm','MAIN','TIES','STOREYS','No.'], [1.6,1.8,2.0,2.2,2.0,1.4], rows, rh=0.62)
    w.text('TEXT', 1.2, 19.4, 0.22, 'COLUMN SCHEDULE')
    w.text('TEXT', 1.2, 3.2, 0.17, f'main bars 8 T{C["col_dia"]}, lap {C["lap"]}db, story height {story:.2f} m, cover {C["c_col"]*1000:.0f} mm')
    w.text('TEXT', 1.2, 2.6, 0.17, f'column length per storey = {story:.2f} + lap {C["lap"]*C["col_dia"]/1000:.2f} = {story+C["lap"]*C["col_dia"]/1000:.2f} m')

def sheet_slab(w, n, total, xs, ys, slab, slab_t, code, C, L, W, beam_b=0.25, beam_h=0.60):
    ttl = 'FLAT SLAB REINFORCEMENT PLAN' if slab == 'flat' else 'SOLID SLAB + BEAM PLAN'
    w.sheet(n, total, ttl, f'{code} 203  -  slab {slab_t*100:.0f} cm  -  cover {C["c_slab"]*1000:.0f} mm')
    ox, oy = 4.0, 6.5
    slayer = f'0s{int(round(slab_t*100)):02d}'
    w.rect(slayer, ox+xs[0], oy+ys[0], ox+xs[-1], oy+ys[-1])
    if slab == 'solid':
        for y in ys: w.line('0b25', ox+xs[0], oy+y, ox+xs[-1], oy+y)
        for x in xs: w.line('0b25', ox+x, oy+ys[0], ox+x, oy+ys[-1])
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]-0.7, 0.18, f'beams 25x60  ({len(ys)} long + {len(xs)} short)')
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]-1.2, 0.18, 'S2-01 T12 @125 main short / S2-02 T10 @200 dist long')
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]-1.7, 0.18, 'S2-03 T12 top L=1.20 at beams')
    else:
        for x in xs:
            for y in ys:
                w.rect('0cols', ox+x-0.15, oy+y-0.30, ox+x+0.15, oy+y+0.30)
        # top reinforcement over each column: 1.70 x 1.70 mat
        for x in xs:
            for y in ys:
                w.rect('0s12', ox+x-0.85, oy+y-0.85, ox+x+0.85, oy+y+0.85)
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]+0.55, 0.18, 'S1-01/02 T12 @150 bottom short (2 pieces + lap)')
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]+1.05, 0.18, 'S1-03 T12 @150 bottom long')
        w.text('MARK', ox+xs[0]+0.3, oy+ys[-1]+1.55, 0.18, 'S1-04/05 T12 @150 top mats 1.70 x 1.70 over every column')
    axis_bubbles(w, xs, ys, ox, oy)
    dim_chain(w, [ox+x for x in xs], oy+ys[0]-2.4)
    dim_chain(w, [oy+y for y in ys], ox+xs[0]-2.4, vertical=True)
    w.text('TEXT', ox+xs[0], oy+ys[-1]+2.2, 0.20, f'slab area {L*W:.2f} m2   thickness {slab_t*100:.0f} cm   {code} 203')

def sheet_section(w, n, total, slab, slab_t, code, C, col_b=0.30, col_d=0.60, beam_b=0.25, beam_h=0.60):
    """Sections drawn at 1:10 (x4 the plan scale) so the bars and covers read on the sheet."""
    w.sheet(n, total, 'SECTIONS 1:10', f'{code} 203  -  slab {slab_t*100:.0f} cm  -  sections at 1:10')
    K = 4.0
    # ---- slab section through a support ----
    ox, oy = 3.0, 15.0
    span = 5.0*K
    w.rect(f'0s{int(round(slab_t*100)):02d}', ox, oy, ox+span, oy+slab_t*K)
    cx = ox + 2.5*K
    w.rect('0cols', cx-col_b*K/2, oy-slab_t*K-0.4, cx+col_b*K/2, oy)
    for k, dy in enumerate([C['c_slab']*K+0.05, C['c_slab']*K+0.16]):
        w.line('REBAR', ox+0.4, oy+dy, ox+span-0.4, oy+dy)
    top = oy+slab_t*K-C['c_slab']*K-0.05
    w.line('REBAR', cx-1.0*K, top, cx+1.0*K, top)
    w.text('MARK', ox, oy+slab_t*K+0.9, 0.24, f'SLAB {slab_t*100:.0f} cm  -  bottom T12 @150  -  top T12 @150 over support, 1.00 m each side')
    w.text('TEXT', ox, oy-slab_t*K-0.9, 0.18, f'cover bottom {C["c_slab"]*1000:.0f} mm, top {C["c_slab"]*1000:.0f} mm  -  support column {col_b*100:.0f} x {col_d*100:.0f}')
    w.line('DIM', ox-0.6, oy, ox-0.6, oy+slab_t*K)
    w.ctext('DIM', ox-1.5, oy+slab_t*K/2, 0.18, f'{slab_t*100:.0f}')
    # ---- column section with ties ----
    cx2, cy2 = 3.0, 7.0
    w.rect('0cols', cx2, cy2, cx2+col_b*K, cy2+col_d*K)
    w.rect('REBAR', cx2+0.2, cy2+0.2, cx2+col_b*K-0.2, cy2+col_d*K-0.2)
    for k in range(6):
        yy = cy2+0.4+k*0.35
        w.line('REBAR', cx2+0.2, yy, cx2+col_b*K-0.2, yy)
    w.text('MARK', cx2, cy2+col_d*K+0.6, 0.22, f'COLUMN {col_b*100:.0f}x{col_d*100:.0f}  8 T{C["col_dia"]}  T10 @150')
    w.text('TEXT', cx2, cy2-0.7, 0.18, f'cover {C["c_col"]*1000:.0f} mm')
    # ---- beam section for solid slabs ----
    if slab == 'solid':
        bx, by = 12.0, 7.0
        w.rect('0b25', bx, by, bx+beam_b*K, by+beam_h*K)
        w.rect(f'0s{int(round(slab_t*100)):02d}', bx, by+beam_h*K, bx+beam_b*K+2.0, by+beam_h*K+slab_t*K)
        for k in range(3):
            w.line('REBAR', bx+0.25, by+C['c_col']*K+0.1+k*0.22, bx+beam_b*K-0.25, by+C['c_col']*K+0.1+k*0.22)
        for k in range(int(beam_b*K/0.4)):
            xx = bx+0.2+k*0.4
            w.line('REBAR', xx, by+0.2, xx, by+beam_h*K+slab_t*K-0.2)
        w.text('MARK', bx, by+beam_h*K+slab_t*K+0.6, 0.22, f'BEAM {beam_b*100:.0f}x{beam_h*100:.0f}  bottom 3T16  stirrups T10 @200')
        w.text('TEXT', bx, by-0.7, 0.18, f'slab {slab_t*100:.0f} cm on top of the beam, beam depth {beam_h*100:.0f} cm')
    else:
        w.text('TEXT', 12.0, 8.0, 0.22, 'FLAT SLAB: no beams. Top reinforcement over columns on sheet 4.')
        w.text('TEXT', 12.0, 7.2, 0.18, f'check punching shear at columns: {col_b*100:.0f}x{col_d*100:.0f} with {slab_t*100:.0f} cm slab.')

def sheet_bbs(w, n, total, res, code, slab):
    w.sheet(n, total, 'BAR BENDING SCHEDULE', f'{code} 203  -  slab type: {slab}')
    rows = []
    for r in res['rows']:
        rows.append([r['mark'], en(r['elem'])[:34], str(r['dia']), en(r['shape'])[:18],
                     f"{r['cnt']}", f"{r['length']:.2f}", f"{r['units']}",
                     f"{r['total']:.1f}", f"{r['kg']:.1f}"])
    rows.append(['', 'TOTAL STEEL', '', '', '', '', '', f"{sum(r['total'] for r in res['rows']):.1f}",
                 f"{res['steel_kg']:.1f}"])
    widths = [1.5, 7.4, 1.1, 3.6, 1.4, 1.8, 1.3, 2.6, 2.4]
    table(w, 1.0, 19.0, ['MARK','ELEMENT','DIA','SHAPE','No.','LENGTH','UNITS','TOTAL m','WEIGHT kg'],
          widths, rows, rh=0.62, hh=0.42)
    y = 19.0 - (len(rows)+1)*0.62
    w.text('TEXT', 1.0, y-0.7, 0.20, f'steel total {res["steel_kg"]:.0f} kg   concrete {res["concrete"]:.2f} m3   '
           f'ratio {res["steel_kg"]/res["total_area"]:.1f} kg/m2 of built area   ({res["floors"]} floors, {res["area"]:.1f} m2/floor)')
    w.text('TEXT', 1.0, y-1.3, 0.17, 'weights per metre: T10 0.617  T12 0.888  T14 1.208  T16 1.578  T18 1.998  T20 2.466 kg/m')
    w.text('TEXT', 1.0, y-1.8, 0.17, 'bar lengths include hooks and laps shown in the shape column; cut lengths are per bar.')

def sheet_notes(w, n, total, code, C, slab, slab_t, foot, foot_h, col_b, col_d, foot_types):
    w.sheet(n, total, 'GENERAL NOTES', f'{code} 203  -  C25/30  -  {STEEL_SHORT}')
    lines = [
        '1.  All dimensions in metres unless noted; levels in metres.',
        f'2.  Design code: {code} 203.  Concrete C25/30.  Reinforcement {STEEL_LABEL}.',
        f'3.  Slab type: {"flat slab" if slab=="flat" else "solid slab with beams"}, thickness {slab_t*100:.0f} cm.',
        f'4.  Footings: ' + ';  '.join(f"{t['mark']} {t['size']:.2f} x {t['size']:.2f} x {foot_h*100:.0f} cm ({t['count']} off)" for t in foot_types) + '.  Bottom 16 mm @200 both ways, L-bars bent up at ends.',
        f'5.  Column C1 {col_b*100:.0f} x {col_d*100:.0f} cm, 8 T{C["col_dia"]}, ties 10 mm @150 with 135 deg hooks.',
        f'6.  Concrete cover: slab {C["c_slab"]*1000:.0f} mm, column {C["c_col"]*1000:.0f} mm, footing {C["c_foot"]*1000:.0f} mm.',
        f'7.  Lap length {C["lap"]} db.  Development length {C["dev"]} db.  Laps staggered 50%.',
        '8.  L-bars in footings: horizontal run + two vertical legs, developed into the footing depth as detailed.',
        '9.  Bar bending schedule on sheet 6 reconciles to the quantities on the same sheet; check line by line.',
        '10. Drawings are generated by INFINITY from the structural model. The engineer of record reviews and signs.',
    ]
    y = 18.6
    for ln in lines:
        w.text('TEXT', 1.2, y, 0.26, ln)
        y -= 1.15
    w.text('TEXT', 1.2, 2.4, 0.20, 'LAYERS: 0cols columns  0foot footings  0b25 / 0b12 beams by width  0s20 / 0s12 slabs by thickness')
    w.text('TEXT', 1.2, 1.8, 0.20, '        0voids openings  0wall walls  REBAR bars  MARK bar marks  DIM dimensions  TEXT notes  TITLE title block')

def package(path, code='ECP', slab='flat', L=15.0, W=10.0, floors=4, xs=None, ys=None,
            foot=1.80, foot_h=0.45, col_b=0.30, col_d=0.60, story=3.00,
            slab_t=0.20, beam_b=0.25, beam_h=0.60, openings=()):
    C = S.CODES[code]
    xs = xs or [0.0, 3.0, 6.25, 9.25, 12.3, 15.0]
    ys = ys or [0.0, 4.3, 5.7, 10.0]
    feet = S.footing_sizes(xs, ys, max_foot=foot)
    res = S.schedule(code=code, slab=slab, L=L, W=W, floors=floors, xs=xs, ys=ys,
                     foot=foot, foot_h=foot_h, col_b=col_b, col_d=col_d, story=story,
                     slab_t=slab_t, beam_b=beam_b, beam_h=beam_h, feet=feet)
    ft = res['foot_types']
    w = DxfWriter(units=6)
    T = 7
    sheet_footing_plan(w, 1, T, xs, ys, feet, ft, col_b, col_d, code)
    sheet_footing_detail(w, 2, T, foot_h, col_b, col_d, code, C, ft)
    sheet_column(w, 3, T, xs, ys, col_b, col_d, code, C, story, floors)
    sheet_slab(w, 4, T, xs, ys, slab, slab_t, code, C, L, W, beam_b, beam_h)
    sheet_section(w, 5, T, slab, slab_t, code, C, col_b, beam_b, beam_h)
    sheet_bbs(w, 6, T, res, code, slab)
    sheet_notes(w, 7, T, code, C, slab, slab_t, foot, foot_h, col_b, col_d, ft)
    n = w.save(path)
    return dict(entities=n, sheets=T, steel_kg=round(res['steel_kg'],1), concrete=round(res['concrete'],2),
                foot_types=[(t['mark'], t['size'], t['count']) for t in ft], rows=len(res['rows']))

if __name__ == '__main__':
    import json
    out = '/workspace/dxf/package.dxf'
    print(json.dumps(package(out), ensure_ascii=False))
