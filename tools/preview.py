"""横から見た絵を並べる。python tools/preview.py <出力.png> 名前[:コマ,コマ...] ..."""
import sys

from PIL import Image, ImageDraw

import motions
from pose import figure

S, W, H = 118, 190, 270
LIMBS = [("L_UpperArm", "L_Forearm", 9, 0), ("L_Forearm", "L_Hand", 7, 0), ("L_Hand", "L_Finger22", 9, 0), ("L_Thigh", "L_Calf", 15, 0), ("L_Calf", "L_Foot", 11, 0), ("L_Foot", "L_Toe0", 8, 0),
         ("R_UpperArm", "R_Forearm", 9, 1), ("R_Forearm", "R_Hand", 7, 1), ("R_Hand", "R_Finger22", 9, 1), ("R_Thigh", "R_Calf", 15, 1), ("R_Calf", "R_Foot", 11, 1), ("R_Foot", "R_Toe0", 8, 1),
         ("Pelvis", "Spine2", 25, 2), ("Spine2", "Neck_1", 27, 2)]
COL = [(214, 120, 60), (60, 110, 200), (90, 96, 110)]


def draw(im, ox, name, f, mirror=False):
    d = ImageDraw.Draw(im)
    B = figure(motions.sample(name, f), mirror)
    p = lambda n: (ox + W / 2 - 16 + B.at("SKEL_" + n)[1] * S, H - 28 - B.at("SKEL_" + n)[2] * S)  # noqa: E731
    depth = lambda l: B.at("SKEL_" + l[0])[0] + B.at("SKEL_" + l[1])[0]  # noqa: E731
    d.line((ox, H - 28, ox + W, H - 28), fill=(120, 120, 120))
    for a, b, w, c in sorted(LIMBS, key=depth):
        q, r = p(a), p(b)
        d.line((*q, *r), fill=COL[c], width=int(w * S / 118))
        for x, y in (q, r):
            d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=COL[c])
    x, y = p("Head")
    d.ellipse((x - 12, y - 24, x + 13, y + 5), fill=(225, 180, 150))
    d.text((ox + 4, 4), f"{name} {f}", fill=(0, 0, 0))


if __name__ == "__main__":
    rows = []
    for a in sys.argv[2:]:
        n, _, fs = a.partition(":")
        rows.append((n, [int(f) for f in fs.split(",")] if fs else [k[0] for k in motions.MOTIONS[n][1]]))
    cells = [(n, f) for n, fs in rows for f in fs]
    cols = 11
    im = Image.new("RGB", (W * cols, H * ((len(cells) + cols - 1) // cols)), (240, 240, 236))
    for i, (n, f) in enumerate(cells):
        t = Image.new("RGB", (W, H), (240, 240, 236))
        draw(t, 0, n, f)
        im.paste(t, (W * (i % cols), H * (i // cols)))
    im.save(sys.argv[1])
