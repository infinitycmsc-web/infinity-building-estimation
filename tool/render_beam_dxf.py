# -*- coding: utf-8 -*-
"""Render the beam reinforcement DXF the way a CAD program opens it: lines, text,
circles and polylines, coloured by layer, at a page size and optionally zoomed."""
import os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
import ezdxf

COLOUR = {'INF-SLAB': '#d2d6db', 'INF-OUTLINE': '#7d848f', 'INF-COLUMN': '#a7aeb8',
          'INF-BEAM-TOP': '#b00020', 'INF-BEAM-BOTTOM': '#0b6e0b',
          'INF-BEAM-LINKS': '#123a8c', 'INF-BEAM-OUTLINE': '#5b6472',
          'INF-BEAM-TEXT': '#14213d', 'INF-SECTION': '#6a1b9a',
          'INF-SCHEDULE': '#14213d', 'INF-NOTES': '#5b6472'}


def render(path, out_png, figsize, dpi, zoom=None):
    doc = ezdxf.readfile(path)
    msp = doc.modelspace()
    fig, ax = plt.subplots(figsize=figsize, dpi=dpi)
    ax.set_aspect('equal')
    texts = []
    for e in msp:
        t = e.dxftype()
        lay = e.dxf.layer
        col = COLOUR.get(lay, '#212121')
        if t == 'LINE':
            a, b = e.dxf.start, e.dxf.end
            ax.plot([a.x, b.x], [a.y, b.y], color=col, lw=0.6)
        elif t == 'LWPOLYLINE':
            pts = [(p[0], p[1]) for p in e.get_points()]
            if e.closed:
                pts = pts + [pts[0]]
            ax.plot([p[0] for p in pts], [p[1] for p in pts], color=col, lw=0.6)
        elif t == 'CIRCLE':
            c, r = e.dxf.center, e.dxf.radius
            ax.add_patch(mpatches.Circle((c.x, c.y), r, fill=False, edgecolor=col, lw=0.6))
        elif t == 'TEXT':
            p = e.dxf.insert
            # font size in points comes from the drawing's own text height once the
            # scale is known, so a 0.18 m note reads the way it does in CAD
            # clipped to the axes: text is not clipped by default, so a zoomed crop
            # was quietly saving every label on the sheet and bbox_inches='tight'
            # grew the image to include them - the crop showed the whole drawing
            txt = ax.text(p.x, p.y, e.dxf.text, fontsize=1.0, clip_on=True,
                          color=col, family='DejaVu Sans', ha='left', va='baseline')
            texts.append((txt, e.dxf.height))
    if zoom:
        x0, x1, y0, y1 = zoom
        ax.set_xlim(x0, x1); ax.set_ylim(y0, y1)
    else:
        ax.autoscale_view()
    ax.axis('off')
    fig.canvas.draw()
    px_per_unit = ax.transData.transform((1.0, 0.0))[0] - ax.transData.transform((0.0, 0.0))[0]
    for txt, h in texts:
        txt.set_fontsize(max(h * px_per_unit * 72.0 / dpi, 0.6))
    fig.savefig(out_png, facecolor='white', bbox_inches=None if zoom else 'tight')
    # a render is only evidence about the file it came from: record which file, by
    # hash, and the b column it drew, so the image cannot be of a different build
    import hashlib, json as _json
    sha = hashlib.sha256(open(path, 'rb').read()).hexdigest()
    bcol = {}
    for e in msp:
        if e.dxftype() == 'TEXT' and e.dxf.layer == 'INF-SCHEDULE' and e.dxf.text.strip().startswith('B'):
            t = e.dxf.text.strip()
            if t[1:].isdigit():
                bcol[t] = None
    ys = sorted({round(e.dxf.insert.y, 3) for e in msp
                 if e.dxftype() == 'TEXT' and e.dxf.layer == 'INF-SCHEDULE'})
    head = [e for e in msp if e.dxftype() == 'TEXT' and e.dxf.layer == 'INF-SCHEDULE'
            and e.dxf.text.strip() == 'b mm']
    if head:
        bx = head[0].dxf.insert.x
        for m in bcol:
            for e in msp:
                if (e.dxftype() == 'TEXT' and e.dxf.layer == 'INF-SCHEDULE'
                        and e.dxf.text.strip() == m):
                    y = round(e.dxf.insert.y, 3)
                    cell = [c for c in msp if c.dxftype() == 'TEXT' and c.dxf.layer == 'INF-SCHEDULE'
                            and round(c.dxf.insert.y, 3) == y and abs(c.dxf.insert.x - bx) < 0.05]
                    bcol[m] = cell[0].dxf.text.strip() if cell else None
    _json.dump(dict(png=out_png, dxf=path, sha256=sha, bColumn=bcol),
               open(out_png + '.json', 'w'), indent=1)
    print('saved', out_png, 'sha256', sha[:12], 'rows', len(bcol))


if __name__ == '__main__':
    src = sys.argv[1]
    out = sys.argv[2]
    render(src, out, (16, 11), 120)
