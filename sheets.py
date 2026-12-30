# -*- coding: utf-8 -*-
"""A4 sheet set rendered from the single schedule engine (sched.py)."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sched import schedule, CODES, footing_sizes

def f(v, d=2): return f"{v:,.{d}f}"
def n0(v): return f"{v:,.0f}"

def build(code='ECP', slab='flat', L=15.0, W=10.0, floors=4,
          xs=None, ys=None, foot=1.80, foot_h=0.45, col_b=0.30, col_d=0.60,
          story=3.00, slab_t=0.20, beam_b=0.25, beam_h=0.60, path='dims'):
    xs = xs or [0.0, 3.0, 6.25, 9.25, 12.3, 15.0]
    ys = ys or [0.0, 4.3, 5.7, 10.0]
    feet = footing_sizes(xs, ys, max_foot=foot)
    S = schedule(code, slab, L, W, floors, xs, ys, foot, foot_h, col_b, col_d, story, slab_t, beam_b, beam_h, feet=feet)
    ftypes = S['foot_types']
    C = CODES[code]
    rows = S['rows']
    total_kg = S['steel_kg']; v = S['concrete']; ncol = S['ncol']
    ratio = S['v_foot']*45 + S['v_col']*120 + S['v_slab']*(120 if slab == 'flat' else 75)
    delta = total_kg - ratio
    SLABNAME = 'فلات سلاب' if slab == 'flat' else 'سوليد سلاب'
    TITLE = 'ECP 203 — الكود المصري' if code == 'ECP' else 'ACI 318 — الكود الأمريكي'
    CONC = 'C25/30' if code == 'ECP' else "f'c = 25 MPa"
    STEEL = 'B400D (400/600)' if code == 'ECP' else 'Grade 60 (420 MPa)'
    cs, cc, cf = C['c_slab'], C['c_col'], C['c_foot']

    def plan_svg():
        PX = 19; ox, oy = 28, 20
        s = [f'<svg viewBox="0 0 {L*PX+70} {W*PX+84}" width="100%" height="200">']
        s.append(f'<rect x="{ox}" y="{oy}" width="{L*PX}" height="{W*PX}" fill="#FBFCFE" stroke="#0B1B33" stroke-width="1.8"/>')
        if slab == 'flat':
            st = 0.25*(xs[1]-xs[0])
            for x in xs:
                s.append(f'<rect x="{ox+max(0,x-st)*PX}" y="{oy}" width="{min(2*st,L-max(0,x-st))*PX}" height="{W*PX}" fill="#F3E3BE" opacity="0.45"/>')
            for y in ys:
                s.append(f'<rect x="{ox}" y="{oy+max(0,y-st)*PX}" width="{L*PX}" height="{min(2*st,W-max(0,y-st))*PX}" fill="#F3E3BE" opacity="0.45"/>')
        else:
            for y in ys:
                s.append(f'<rect x="{ox}" y="{oy+y*PX-0.125*PX}" width="{L*PX}" height="{0.25*PX}" fill="#DCE3EA" stroke="#0B1B33" stroke-width="0.7"/>')
            for x in xs:
                s.append(f'<rect x="{ox+x*PX-0.125*PX}" y="{oy}" width="{0.25*PX}" height="{W*PX}" fill="#DCE3EA" stroke="#0B1B33" stroke-width="0.7"/>')
        for x in xs:
            for y in ys:
                s.append(f'<rect x="{ox+x*PX-4}" y="{oy+y*PX-4}" width="8" height="8" fill="#0B1B33"/>')
        s.append(f'<text x="{ox+L*PX/2}" y="{oy+W*PX+15}" text-anchor="middle" font-size="8" fill="#16233A">'
                 + ('فلات سلاب — شرائح علوية 0.25 البحر (مظلل) + شبكة سفلية Ø12@150' if slab == 'flat'
                    else 'سوليد سلاب — كمرات 0.25×0.60 على المحاور + رئيسي Ø12@125 + توزيع Ø10@200') + '</text>')
        s.append('</svg>')
        return "".join(s)

    def footing_svg(foot=foot, mark='F1'):
        fb_d = 16
        horiz = foot-2*cf-2*(0.5*fb_d/1000); vert = foot_h-2*cf
        PX = 100; ox, oy = 30, 44
        bw = foot*PX; bh = (foot_h+0.35)*PX
        s = [f'<svg viewBox="0 0 {bw+96} {bh+150}" width="100%" height="215">']
        s.append(f'<rect x="{ox}" y="{oy+0.35*PX}" width="{bw}" height="{foot_h*PX}" fill="#EDF1F6" stroke="#0B1B33" stroke-width="1.8"/>')
        s.append(f'<rect x="{ox+0.55*PX}" y="{oy}" width="{0.70*PX}" height="{0.35*PX}" fill="#F3E3BE" stroke="#0B1B33" stroke-width="1.4"/>')
        x1 = ox+cf*PX; x2 = ox+bw-cf*PX
        ytop = oy+0.35*PX+cf*PX; ybot = oy+(0.35+foot_h-cf)*PX
        s.append(f'<path d="M {x1+6} {ytop} L {x1+6} {ybot} L {x2-6} {ybot} L {x2-6} {ytop}" fill="none" stroke="#C0392B" stroke-width="2.6"/>')
        # dimension: width
        dy = oy+(0.35+foot_h)*PX+16
        s.append(f'<line x1="{ox}" y1="{dy}" x2="{ox+bw}" y2="{dy}" stroke="#8A97A8" stroke-width="0.9"/>')
        s.append(f'<line x1="{ox}" y1="{dy-4}" x2="{ox}" y2="{dy+4}" stroke="#8A97A8" stroke-width="0.9"/>')
        s.append(f'<line x1="{ox+bw}" y1="{dy-4}" x2="{ox+bw}" y2="{dy+4}" stroke="#8A97A8" stroke-width="0.9"/>')
        s.append(f'<text x="{ox+bw/2}" y="{dy+13}" text-anchor="middle" font-size="8" fill="#5B6B80">{foot:.2f} م</text>')
        # dimension: depth
        dx = ox+bw+14
        s.append(f'<line x1="{dx}" y1="{oy+0.35*PX}" x2="{dx}" y2="{oy+(0.35+foot_h)*PX}" stroke="#8A97A8" stroke-width="0.9"/>')
        s.append(f'<text x="{dx+6}" y="{oy+(0.35+foot_h/2)*PX}" font-size="8" fill="#5B6B80">{foot_h:.2f} م</text>')
        s.append(f'<text x="{ox+bw/2}" y="{oy+bh+40}" text-anchor="middle" font-size="8.5" fill="#16233A">قطاع {mark} — سيخ L: أفقي {horiz:.2f} + رأسي {vert:.2f}×2</text>')
        s.append('</svg>')
        return "".join(s)

    def footing_plan_svg(foot=foot, mark='F1'):
        fb_d = 16
        n = int((foot-2*cf)/0.20)+1
        PX = 86; ox, oy = 26, 22
        bw = foot*PX
        s = [f'<svg viewBox="0 0 {bw+64} {bw+62}" width="100%" height="205">']
        s.append(f'<rect x="{ox}" y="{oy}" width="{bw}" height="{bw}" fill="#F7F9FC" stroke="#0B1B33" stroke-width="1.8"/>')
        for i in range(n):
            x = ox+cf*PX+i*(bw-2*cf*PX)/(n-1)
            s.append(f'<line x1="{x}" y1="{oy+cf*PX}" x2="{x}" y2="{oy+bw-cf*PX}" stroke="#1F5F8B" stroke-width="1.4"/>')
            y = oy+cf*PX+i*(bw-2*cf*PX)/(n-1)
            s.append(f'<line x1="{ox+cf*PX}" y1="{y}" x2="{ox+bw-cf*PX}" y2="{y}" stroke="#C0392B" stroke-width="1.4"/>')
        s.append(f'<rect x="{ox+(foot-col_b)/2*PX}" y="{oy+(foot-col_d)/2*PX}" width="{col_b*PX}" height="{col_d*PX}" fill="#F3E3BE" stroke="#0B1B33" stroke-width="1.4"/>')
        s.append(f'<text x="{ox+bw/2}" y="{oy+bw+16}" text-anchor="middle" font-size="8.5" fill="#16233A">مسقط {mark} — {n}Ø{fb_d} @200 في الاتجاهين</text>')
        s.append('</svg>')
        return "".join(s)

    def column_svg():
        cl_dia = C['col_dia']
        PX = 150; ox, oy = 22, 20
        bw, bh = col_b*PX, col_d*PX
        s = [f'<svg viewBox="0 0 {bw+100} {bh+64}" width="100%" height="160">']
        s.append(f'<rect x="{ox}" y="{oy}" width="{bw}" height="{bh}" fill="#EDF1F6" stroke="#0B1B33" stroke-width="1.6"/>')
        s.append(f'<rect x="{ox+cc*PX}" y="{oy+cc*PX}" width="{bw-2*cc*PX}" height="{bh-2*cc*PX}" fill="none" stroke="#0B1B33" stroke-width="1.5" rx="4"/>')
        for px in (cc+0.02, col_b/2, col_b-cc-0.02):
            for py in (cc+0.02, col_d/2, col_d-cc-0.02):
                if px == col_b/2 and py == col_d/2: continue
                s.append(f'<circle cx="{ox+px*PX}" cy="{oy+py*PX}" r="4" fill="#C0392B"/>')
        s.append(f'<text x="{ox+bw+6}" y="{oy+14}" font-size="8" fill="#16233A">8Ø{cl_dia}</text>')
        s.append(f'<text x="{ox+bw+6}" y="{oy+28}" font-size="8" fill="#16233A">كانات Ø10</text>')
        s.append('</svg>')
        return "".join(s)

    CSS = """
@page { size: A4; margin: 9mm 8mm; }
body { font-family:'Noto Sans Arabic','Noto Naskh Arabic',sans-serif; color:#16233A; font-size:9pt; margin:0; }
h1 { font-size:17pt; color:#0B1B33; margin:0; }
h2 { font-size:11pt; color:#0B1B33; margin:0 0 5px 0; border-right:5px solid #D4A548; padding-right:8px; }
.head { display:flex; justify-content:space-between; border-bottom:2px solid #D4A548; padding-bottom:6px; margin-bottom:8px; }
.muted { color:#7A869A; font-size:8pt; }
.card { border:1px solid #E2E7EE; border-radius:9px; padding:6px 9px; margin-bottom:7px; }
.grid2 { display:flex; gap:10px; } .grid2 > div { flex:1; }
table { width:100%; border-collapse:collapse; font-size:7.6pt; }
th { background:#0B1B33; color:#fff; padding:3px 4px; text-align:right; }
td { padding:2.5px 4px; border-bottom:1px solid #EDF1F6; }
tr:nth-child(even) td { background:#F7F9FC; }
.tot td { background:#F3E3BE !important; font-weight:700; }
.note { background:#F7F9FC; border:1px solid #E2E7EE; border-radius:8px; padding:5px 7px; font-size:8pt; margin-top:5px; }
.warn { background:#FFF4E5; border:1px solid #F0D3A6; color:#7A5312; border-radius:8px; padding:5px 7px; font-size:8pt; margin-top:5px; }
.kv { display:flex; justify-content:space-between; padding:2px 0; border-bottom:1px dashed #EDF1F6; font-size:8.5pt; }
.pagebreak { page-break-before: always; }
"""
    def head(sub):
        src = 'من الأبعاد' if path == 'dims' else 'من ملف DXF'
        return ('<div class="head"><div><h1>INFINITY</h1><div class="muted">' + sub + f' — {src}</div></div>'
                '<div style="text-align:left" class="muted"><div>29/12/2026</div>'
                f'<div>{TITLE} — {SLABNAME} — {CONC} — {STEEL} — غطاء {cs*1000:.0f}/{cc*1000:.0f}/{cf*1000:.0f} مم</div></div></div>')

    def foot():
        return ('<div style="margin-top:6px;padding:4px 7px;border-top:1px solid #E2E7EE;font-size:7.5pt;color:#5B6B80">'
                'النتائج مبدئية وللمراجعة، والتصميم النهائي مسؤولية مهندس إنشائي — '
                f'الافتراضات: {TITLE}، {CONC}، {STEEL}، الأبعاد بالمتر، الأحمال kN/m²، '
                'معاملات البلاطة حسب موقعها (داخلي/طرفي/ركني) ومعاملات الكمرة حسب استمرارية طرفيها'
                '</div>')
    h = ['<html lang="ar" dir="rtl"><head><meta charset="utf-8"><style>' + CSS + '</style></head><body>']
    h.append(head('لوحة 1 — بيانات وأساس التفصيل'))
    h.append('<div class="card"><h2>بيانات المشروع</h2><div class="grid2"><div>')
    for a, b in [('الأبعاد', f'{L:.2f} × {W:.2f} م'), ('مساحة الدور', f'{L*W:,.0f} م²'),
                 ('عدد الأدوار', str(floors)), ('عدد الأعمدة', str(ncol))]:
        h.append(f'<div class="kv"><span>{a}</span><b>{b}</b></div>')
    h.append('</div><div>')
    for a, b in [('إجمالي المسطح', f'{L*W*floors:,.0f} م²'), ('نوع الأسقف', SLABNAME),
                 ('الخرسانة', f'{f(v)} م³ ({f(v/(L*W*floors),3)} م³/م²)'),
                 ('الحديد', f'{n0(total_kg)} كجم = {f(total_kg/1000,2)} طن ({f(total_kg/(L*W*floors),1)} كجم/م²)')]:
        h.append(f'<div class="kv"><span>{a}</span><b>{b}</b></div>')
    h.append('</div></div></div>')
    h.append('<div class="card"><h2>أساس التفصيل</h2><table><tr><th>البند</th><th>القيمة</th></tr>')
    for a, b in [('الكود', TITLE), ('الخرسانة', CONC), ('الحديد', STEEL),
                 ('الغطاء', f'{cs*1000:.0f} / {cc*1000:.0f} / {cf*1000:.0f} مم'),
                 ('التراكب', f"{C['lap']}Ø"), ('التثبيت في القاعدة', f"{C['dev']}Ø"),
                 ('حد أدنى حديد الأعمدة', f"{C['col_min']}٪")]:
        h.append(f'<tr><td style="width:26%">{a}</td><td><b>{b}</b></td></tr>')
    h.append('</table></div>')

    h.append(foot()); h.append('<div class="pagebreak"></div>')
    h.append(head('لوحة 2 — القواعد ' + ' / '.join(t['mark'] for t in ftypes)))
    per = {}
    for t in ftypes:
        fz = t['size']; mk = t['mark']
        h.append('<div class="card"><h2>'+mk+' — '+f'{fz:.2f} × {fz:.2f} × {foot_h:.2f}'+' م — '+str(t['count'])+' قاعدة</h2><div class="grid2"><div>'+footing_plan_svg(fz, mk)+'</div><div>'+footing_svg(fz, mk)+'</div></div><table>')
        h.append('<tr><th>العلامة</th><th>القطر</th><th>عدد</th><th>الطول المطوّر</th><th>كجم/قاعدة</th></tr>')
        for r in rows:
            if r['mark'].startswith(mk + '-'):
                h.append(f"<tr><td>{r['mark']}</td><td>Ø{r['dia']}</td><td>{r['cnt']}</td><td>{r['length']:.2f} م</td><td>{f(r['kg']/r['units'],1)}</td></tr>")
                per[r['mark']] = r['kg']
        h.append(f'<tr class="tot"><td colspan="4">إجمالي حديد {mk} ({t["count"]} قاعدة)</td><td>{n0(sum(v for k, v in per.items() if k.startswith(mk + "-")))}</td></tr>')
        h.append('</table></div>')
    h.append(f'<div class="note">السيخ السفلي L: أفقي + رأسي عند الطرفين − خصم انحناء 0.5φ لكل انحناءة 90°. الأشاير: تثبيت {C["dev"]}Ø داخل القاعدة + تراكب {C["lap"]}Ø فوقها. '
             + 'مقاس القاعدة محدود بالمسافة الصافية للمحور المجاور، عشان قاعدتين ما يتلاقوش: ' + ' / '.join(f'{t["mark"]} {t["size"]:.2f} م ({t["count"]})' for t in ftypes) + '.</div></div>')

    h.append(foot()); h.append('<div class="pagebreak"></div>')
    h.append(head('لوحة 3 — الأعمدة C1'))
    h.append('<div class="card"><h2>C1 — '+f'{col_b:.2f} × {col_d:.2f}'+' م — '+str(ncol)+' عمودًا × '+str(floors)+' أدوار</h2><div class="grid2"><div>'+column_svg()+'</div><div><table>')
    h.append('<tr><th>العلامة</th><th>القطر</th><th>عدد/عمود</th><th>الطول</th><th>كجم/عمود/دور</th></tr>')
    for r in rows:
        if r['mark'].startswith('C'):
            h.append(f"<tr><td>{r['mark']}</td><td>Ø{r['dia']}</td><td>{r['cnt']}</td><td>{r['length']:.2f} م</td><td>{f(r['kg']/r['units'],1)}</td></tr>")
    h.append(f'<tr class="tot"><td colspan="4">إجمالي حديد الأعمدة</td><td>{n0(sum(r["kg"] for r in rows if r["mark"].startswith("C")))}</td></tr>')
    h.append('</table></div></div></div>')

    h.append(foot()); h.append('<div class="pagebreak"></div>')
    h.append(head(f'لوحة 4 — تسليح البلاطة ({SLABNAME})'))
    h.append('<div class="card"><h2>مسقط التسليح</h2>'+plan_svg()+'</div>')
    h.append('<div class="card"><h2>العلامات</h2><table><tr><th>العلامة</th><th>الوصف</th><th>القطر</th><th>العدد/وحدة</th><th>الطول</th><th>الوحدات</th></tr>')
    for r in rows:
        if r['mark'].startswith(('S', 'B')):
            h.append(f"<tr><td>{r['mark']}</td><td>{r['elem']}</td><td>Ø{r['dia']}</td><td>{r['cnt']}</td><td>{r['length']:.2f}</td><td>{r['units']}</td></tr>")
    h.append('</table></div>')

    h.append(foot()); h.append('<div class="pagebreak"></div>')
    h.append(head('لوحة 5 — جدول الحصر والمطابقة'))
    h.append('<div class="card"><h2>Bar Bending Schedule</h2><table><tr><th>العلامة</th><th>العنصر</th><th>القطر</th><th>الشكل</th><th>عدد</th><th>الطول</th><th>وحدات</th><th>الطول الكلي</th><th>الوزن</th></tr>')
    for r in rows:
        h.append(f"<tr><td>{r['mark']}</td><td>{r['elem']}</td><td>Ø{r['dia']}</td><td>{r['shape']}</td><td>{r['cnt']}</td><td>{r['length']:.2f}</td><td>{r['units']}</td><td>{f(r['total'],0)}</td><td>{n0(r['kg'])}</td></tr>")
    h.append(f'<tr class="tot"><td colspan="8">الإجمالي (هو رقم الكميات)</td><td>{n0(total_kg)}</td></tr></table></div>')
    h.append('<div class="card"><h2>المطابقة</h2><table><tr><th>البند</th><th>كجم</th><th>طن</th><th>كجم/م²</th></tr>')
    h.append(f'<tr><td>الجدول</td><td>{n0(total_kg)}</td><td>{f(total_kg/1000,2)}</td><td>{f(total_kg/(L*W*floors),1)}</td></tr>')
    h.append(f'<tr><td>معاملاتك (45/120/{"120" if slab=="flat" else "75"})</td><td>{n0(ratio)}</td><td>{f(ratio/1000,2)}</td><td>{f(ratio/(L*W*floors),1)}</td></tr>')
    h.append(f'<tr class="tot"><td>الفرق</td><td>{n0(delta)}</td><td>{f(delta/1000,2)}</td><td>{f(100*delta/ratio,1)}٪</td></tr></table></div>')
    h.append(foot())
    h.append('</body></html>')
    out = f'sheets_{code}_{slab}_{path}.html'
    open(out, 'w').write("\n".join(h))
    return out, total_kg, v

if __name__ == '__main__':
    for code in ('ECP', 'ACI'):
        for slab in ('flat', 'solid'):
            out, kg, v = build(code, slab)
            print(out, n0(kg), f(v))
