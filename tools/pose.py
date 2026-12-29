"""人の骨組みから、格闘の姿勢を計算する。環境変数 FIGHT_SKELETON = mp_m_freemode_01.yft.xml(同梱していない)
座標: 前 = +Y・右 = +X・上 = +Z・地面 = 0。立っているときの骨盤の高さ = 1.0"""
import math
import os
import re
from pathlib import Path

import numpy as np

SKIP = re.compile(r"^(FB_|FACIAL|MH_|RB_|SM_|SPR_|EO_|PH_|IK_)")
rad = math.radians


def mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array((aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz))


def conj(q):
    return np.array((-q[0], -q[1], -q[2], q[3]))


def rotate(q, v):
    u = q[:3]
    t = 2 * np.array((u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]))
    return v + q[3] * t + np.array((u[1] * t[2] - u[2] * t[1], u[2] * t[0] - u[0] * t[2], u[0] * t[1] - u[1] * t[0]))


def turn(axis, degrees):
    axis = np.array(axis, float)
    a = rad(degrees) / 2
    return np.array((*(axis / np.linalg.norm(axis) * math.sin(a)), math.cos(a)))


def swing(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    if a @ b < -.9999:
        return turn(np.cross(a, (.3, .5, .8)), 180)
    q = np.array((*np.cross(a, b), 1 + a @ b))
    return q / np.linalg.norm(q)


def load(path):
    text = Path(path).read_text(encoding="utf-8")
    text = text[text.index("<Bones"):text.index("</Bones>")]
    num = lambda s: np.array([float(v) for v in re.findall(r'"([^"]*)"', s)])  # noqa: E731
    raw = [(m[1], int(m[2]), int(m[3]), num(m[4]), num(m[5])) for m in re.finditer(
        r'<Item>\s*<Name>(.*?)</Name>\s*<Tag value="(\d+)" />.*?<ParentIndex value="(-?\d+)" />.*?<Translation (.*?) />\s*<Rotation (.*?) />', text, re.S)]
    keep = [i for i, b in enumerate(raw) if not SKIP.match(b[0])]
    new = {i: k for k, i in enumerate(keep)}
    return [(raw[i][0], raw[i][1], new.get(raw[i][2], -1), raw[i][3], raw[i][4]) for i in keep]


BONES = load(os.environ["FIGHT_SKELETON"])
INDEX = {b[0]: i for i, b in enumerate(BONES)}
KIDS = {i: [k for k, b in enumerate(BONES) if b[2] == i] for i in range(len(BONES))}


class Body:
    def __init__(self, root, q):
        self.local = [b[4].copy() for b in BONES]
        self.local[0], self.root = q, np.array(root, float)
        self.pos, self.rot = [None] * len(BONES), [None] * len(BONES)
        self.solve(0)

    def solve(self, i):
        _, _, parent, t, _ = BONES[i]
        self.pos[i] = self.root if parent < 0 else self.pos[parent] + rotate(self.rot[parent], t)
        self.rot[i] = self.local[i] if parent < 0 else mul(self.rot[parent], self.local[i])
        for k in KIDS[i]:
            self.solve(k)

    def at(self, n):
        return self.pos[INDEX[n]]

    def turn(self, name, q):
        i = INDEX[name]
        self.local[i] = mul(conj(self.rot[BONES[i][2]]), mul(q, self.rot[i]))
        self.solve(i)

    def aim(self, name, child, target):
        self.turn(name, swing(self.at(child) - self.at(name), np.array(target, float)))

    def reach(self, upper, fore, hand, goal, pole):
        a, b, c = self.at(upper), self.at(fore), self.at(hand)
        l1, l2, d = np.linalg.norm(b - a), np.linalg.norm(c - b), np.array(goal) - a
        n = np.clip(np.linalg.norm(d), abs(l1 - l2) + .02, (l1 + l2) * .998)
        d = d / np.linalg.norm(d)
        x = (l1**2 - l2**2 + n**2) / (2 * n)
        side = np.array(pole, float) - (np.array(pole) @ d) * d
        mid = a + d * x + side / np.linalg.norm(side) * math.sqrt(max(0, l1**2 - x**2))
        self.aim(upper, fore, mid - a)
        self.aim(fore, hand, a + d * n - self.at(fore))


# 既定の構え(左が前)。値は「足の裏の高さ = 0」の座標
BASE = dict(hx=0, hy=0, hz=.90, pitch=0, yaw=-42, roll=0, lean=10, twist=8, side=0, look=0, headp=0,
            lf=(-.10, .27, 0), lfp=0, lfy=-6, rf=(.14, -.27, 0), rfp=0, rfy=-48, lk=(-.15, 1, .1), rk=(.55, 1, .1),
            lh=(-.02, .40, 1.36), rh=(.10, .20, 1.32), le=(-.55, -.1, -1), re=(.55, -.25, -1), fist=1)
ANKLE = .092


def figure(P, mirror=False):
    """P = 姿勢の値 → Body。mirror = 左右を入れ替えた姿勢(胸が必ずカメラを向くように使う)"""
    P = {**BASE, **P}
    m = -1 if mirror else 1
    flip = lambda v: (v[0] * m, *v[1:])  # noqa: E731
    L, R = ("R", "L") if mirror else ("L", "R")
    q = mul(turn((0, 0, 1), P["yaw"] * m), mul(turn((0, 1, 0), P["roll"] * m), turn((1, 0, 0), -P["pitch"])))
    B = Body((P["hx"] * m, P["hy"], P["hz"]), q)
    across, fwd, up = rotate(q, np.array((1., 0, 0))), rotate(q, np.array((0, 1., 0))), rotate(q, np.array((0, 0, 1.)))
    for n, k in (("SKEL_Spine0", .25), ("SKEL_Spine1", .3), ("SKEL_Spine2", .25), ("SKEL_Spine3", .2)):
        B.turn(n, mul(turn(across, -P["lean"] * k), mul(turn(up, P["twist"] * m * k), turn(fwd, P["side"] * m * k))))
    if P["look"] is not None:                                              # 顔は相手(+Y)を向く
        chest = P["yaw"] + P["twist"]
        tilt = P["pitch"] + P["lean"]
        for n, k in (("SKEL_Neck_1", .4), ("SKEL_Head", .5)):
            B.turn(n, mul(turn((0, 0, 1), (P["look"] - chest) * m * k), turn((1, 0, 0), (tilt * .8 - P["headp"]) * k)))
    for s, side, foot, pitch, yaw, pole in ((-1, L, P["lf"], P["lfp"], P["lfy"], P["lk"]), (1, R, P["rf"], P["rfp"], P["rfy"], P["rk"])):
        p = foot
        rise = .162 * (math.sin(rad(18 - pitch)) - math.sin(rad(18))) if pitch < 0 and p[2] < .06 else 0      # かかとが上がった分、足首も上げる
        B.reach(f"SKEL_{side}_Thigh", f"SKEL_{side}_Calf", f"SKEL_{side}_Foot", flip((p[0], p[1], p[2] + ANKLE + rise)), flip(pole))
        a, y = rad(-18 + pitch), rad(-yaw * m)
        B.aim(f"SKEL_{side}_Foot", f"SKEL_{side}_Toe0", (math.sin(y) * math.cos(a), math.cos(y) * math.cos(a), math.sin(a)))
    for side, hand, pole in ((L, P["lh"], P["le"]), (R, P["rh"], P["re"])):
        B.reach(f"SKEL_{side}_UpperArm", f"SKEL_{side}_Forearm", f"SKEL_{side}_Hand", flip(hand), flip(pole))
        B.aim(f"SKEL_{side}_Hand", f"SKEL_{side}_Finger20", B.at(f"SKEL_{side}_Hand") - B.at(f"SKEL_{side}_Forearm"))
        if P["fist"] > 0:
            for f in range(1, 5):
                names = [f"SKEL_{side}_Finger{f}{j}" for j in range(3)]
                axis = B.at(f"SKEL_{side}_Finger10") - B.at(f"SKEL_{side}_Finger40")
                hand_at, tip = B.at(f"SKEL_{side}_Hand"), B.at(names[2])
                trial = [np.linalg.norm(rotate(turn(axis, g), tip - B.at(names[0])) + B.at(names[0]) - hand_at) for g in (40, -40)]
                g = 1 if trial[0] < trial[1] else -1
                for n, deg in zip(names, (72, 88, 60)):
                    B.turn(n, turn(axis, g * deg * P["fist"]))
    return B
