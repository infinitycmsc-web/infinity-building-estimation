# -*- coding: utf-8 -*-
"""Render the beam reinforcement DXF the way a CAD program opens it: lines, text,
circles and polylines, coloured by layer, at a page size and optionally zoomed."""
import os, sys
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
import ezdxf

COLOUR = {'INF-BEAM-TOP': '#b00020', 'INF-BEAM-BOTTOM': '#0b6e0b',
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
            txt = ax.text(p.x, p.y, e.dxf.text, fontsize=1.0,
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
    fig.savefig(out_png, facecolor='white', bbox_inches='tight')
    print('saved', out_png)


if __name__ == '__main__':
    src = sys.argv[1]
    out = sys.argv[2]
    render(src, out, (16, 11), 120)
