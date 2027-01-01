import os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.environ.get('PLAN_DOCS') or os.path.join(ROOT, 'docs')
OUT = os.environ.get('PLAN_OUT') or '/downloads'
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.path import Path
import matplotlib.patches as mpatches
import ezdxf

COLOURS = {'COLUMNS': '#1565c0', 'BEAMS': '#c62828', 'SLABS': '#2e7d32',
           'FOOTINGS': '#757575', 'NOTES': '#212121', '0': '#212121',
           'AXIS': '#00acc1', 'DIM': '#8e24aa'}


def draw(path, out_png, figsize, dpi, zoom=None, pad=0.6):
    doc = ezdxf.readfile(path)
    msp = doc.modelspace()
    xs, ys = [], []
    for e in msp:
        if e.dxftype() == 'POLYLINE':
            for v in e.vertices:
                xs.append(v.dxf.location.x)
                ys.append(v.dxf.location.y)
        elif e.dxftype() == 'TEXT':
            p = e.dxf.insert
            xs.append(p.x)
            ys.append(p.y)
            xs.append(p.x + len(e.dxf.text) * e.dxf.height * 0.62)
    x0, x1 = min(xs) - pad, max(xs) + pad
    y0, y1 = min(ys) - pad, max(ys) + pad
    if zoom:
        x0, x1, y0, y1 = zoom
    fig = plt.figure(figsize=figsize, dpi=dpi)
    ax = fig.add_axes([0.01, 0.01, 0.98, 0.98])
    ax.set_xlim(x0, x1)
    ax.set_ylim(y0, y1)
    ax.set_aspect('equal')
    ax.axis('off')
    ax.set_facecolor('white')
    # points per drawing metre, so the text comes out at its own height
    ppdu = (fig.get_size_inches()[1] * 72.0 * 0.98) / (y1 - y0)
    for e in msp:
        layer = e.dxf.layer
        col = COLOURS.get(layer, '#212121')
        t = e.dxftype()
        if t == 'LINE':
            p1, p2 = e.dxf.start, e.dxf.end
            ax.plot([p1.x, p2.x], [p1.y, p2.y], color=col, lw=0.7,
                    ls='--' if layer == 'AXIS' else '-')
        elif t == 'POLYLINE':
            pts = [(v.dxf.location.x, v.dxf.location.y) for v in e.vertices]
            if e.is_closed:
                pts = pts + [pts[0]]
            ax.add_patch(mpatches.Polygon(pts, closed=False, fill=False, edgecolor=col, lw=0.9))
        elif t == 'TEXT':
            p = e.dxf.insert
            ax.text(p.x, p.y, e.dxf.text, fontsize=e.dxf.height * ppdu,
                    rotation=e.dxf.rotation, color=col, family='DejaVu Sans',
                    ha='left', va='baseline', rotation_mode='anchor')
    fig.savefig(out_png, facecolor='white')
    print('saved', out_png)


if __name__ == '__main__':
    draw('/downloads/infinity-floor.dxf', os.path.join(OUT, 'infinity-floor-opened.png'), (8.27, 11.69), 170)
    draw('/downloads/infinity-floor.dxf', os.path.join(OUT, 'infinity-floor-zoom.png'), (9, 6.5), 200,
         zoom=(27.0, 35.5, 14.0, 20.0), pad=0)
