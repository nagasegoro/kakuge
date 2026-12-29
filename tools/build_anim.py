"""格闘の動き(stream/kakuge@moves1.ycd)を書き出す。各動きに、左右を入れ替えた「名前_m」も作る
環境変数: FIGHT_SKELETON・FIGHT_XML2BIN。中身を変えて配るときは、名前の数字を増やす(入り直していないゲームに古い動きが残るため)"""
import os
import subprocess
import sys
from pathlib import Path

import numpy as np

import motions
from pose import BONES, INDEX, figure

ROOT = Path(__file__).resolve().parents[1]
WORK, NAME, FPS = ROOT / "work", "kakuge@moves1", 60
STREAM = Path(os.environ.get("FIGHT_STREAM", ROOT / "stream"))
KEEP = sorted(range(len(BONES)), key=lambda n: BONES[n][1])
fmt = lambda v: f"{v:.5g}"  # noqa: E731
item = lambda kind, body: f'<Item><Type value="{kind}" />{body}</Item>'  # noqa: E731


def channels(v, kinds):
    if np.ptp(v, axis=0).max() < 1e-5:
        return item(kinds[0], "<Value " + " ".join(f'{a}="{fmt(x)}"' for a, x in zip("xyzw", v[0])) + " />")
    return "".join(item("RawFloat", f'<Values>{" ".join(map(fmt, v[:, c]))}</Values>') for c in range(v.shape[1]))


def animation(name, mirror, number):
    count = motions.length(name) + 1
    bodies = [figure(motions.sample(name, k), mirror) for k in range(count)]
    q = np.array([b.local for b in bodies])
    q /= np.linalg.norm(q, axis=2, keepdims=True)
    for k in range(1, count):
        q[k] *= np.where((q[k] * q[k - 1]).sum(1, keepdims=True) < 0, -1, 1)
    root = np.array([b.root for b in bodies]) - (0, 0, 1)
    ids = f'<Item><BoneId value="{BONES[0][1]}" /><Track value="0" /><Unk0 value="0" /></Item>'
    data = f'<Item><Channels>{channels(root, ("StaticVector3",))}</Channels></Item>'
    for i in KEEP:
        ids += f'<Item><BoneId value="{BONES[i][1]}" /><Track value="1" /><Unk0 value="1" /></Item>'
        data += f'<Item><Channels>{channels(q[:, i], ("StaticQuaternion",))}</Channels></Item>'
    if mirror:
        name += "_m"
    length = fmt((count - 1) / FPS)
    clip = (f'<Item><Hash>{name}</Hash><Name>pack:/{name}.clip</Name><Type value="Animation" /><Unknown30 value="0" /><Tags /><Properties />'
            f'<AnimationHash>{name}</AnimationHash><StartTime value="0" /><EndTime value="{length}" /><Rate value="1" /></Item>')
    anim = (f'<Item><Hash>{name}</Hash><Unknown10 value="1" /><FrameCount value="{count}" /><SequenceFrameLimit value="{count + 30}" /><Duration value="{length}" />'
            f'<Unknown1C>hash_{0x4E354600 + number:08X}</Unknown1C><BoneIds>{ids}</BoneIds><Sequences><Item><Hash>hash_00000000</Hash>'
            f'<FrameCount value="{count}" /><SequenceData>{data}</SequenceData></Item></Sequences></Item>')
    return clip, anim


if __name__ == "__main__":
    WORK.mkdir(exist_ok=True)
    STREAM.mkdir(exist_ok=True)
    parts = [animation(n, m, k * 2 + m) for k, n in enumerate(motions.MOTIONS) for m in (0, 1)]
    xml = WORK / f"{NAME}.ycd.xml"
    xml.write_text('<?xml version="1.0" encoding="UTF-8"?>\n<ClipDictionary><Clips>' + "".join(p[0] for p in parts) + "</Clips><Animations>" + "".join(p[1] for p in parts) + "</Animations></ClipDictionary>\n", encoding="utf-8")
    lua = ROOT / "shared" / "clips.lua"
    lua.write_text("-- tools/build_anim.py が書き出す。動きの長さ(1/60 秒)と、くり返すか\nClips = {\n" + "".join(f"    {n} = {{ {motions.length(n)}, {'true' if motions.MOTIONS[n][0] else 'false'} }},\n" for n in motions.MOTIONS) + "}\nClipDict = '" + NAME + "'\n", encoding="utf-8")
    sys.exit(subprocess.run([os.environ["FIGHT_XML2BIN"], "xml2bin", str(xml), str(STREAM / f"{NAME}.ycd")]).returncode)
