#!/usr/bin/env python3
import io
import json
import math
import random
import struct
import sys

import numpy as np
from PIL import Image


def needle_texture(size=256):
    u, v = np.meshgrid(np.linspace(0, 1, size), np.linspace(0, 1, size))
    rng = np.random.default_rng(7)
    noise = rng.random((size // 4, size // 4))
    noise = np.kron(noise, np.ones((4, 4)))
    width = 0.46 * np.sin(math.pi * (0.12 + 0.82 * u)) ** 0.7
    side = np.abs(v - 0.5)
    tuft = 0.78 + 0.22 * np.sin(u * 61 + 7 * noise) + 0.12 * (noise - 0.5)
    alpha = side < width * tuft
    alpha &= ~((side > 0.05) & (rng.random((size, size)) > 0.82))
    shade = 0.55 + 0.45 * (1 - side / np.maximum(width, 0.01))
                                                                          
                                                               
    srgb = np.stack([0.14 * shade, 0.31 * shade, 0.11 * shade], -1).clip(0, 1)
    twig = side < 0.018
    srgb[twig] = [0.35, 0.30, 0.22]
    rgba = np.concatenate([srgb, (alpha | twig)[..., None].astype(float)], -1)
    buf = io.BytesIO()
    Image.fromarray((rgba * 255).astype(np.uint8), "RGBA").save(buf, "PNG")
    return buf.getvalue()


def build():
    random.seed(3)
    leaves = {"p": [], "n": [], "uv": [], "c": [], "i": []}
    bark = {"p": [], "n": [], "uv": [], "c": [], "i": []}

    def quad(g, pts, n, uvs, shade):
        base = len(g["p"])
        g["p"] += pts
        g["n"] += [n] * 4
        g["uv"] += uvs
        g["c"] += [[shade, shade, shade, 1.0]] * 4
        g["i"] += [base, base + 1, base + 2, base, base + 2, base + 3]

    def norm(a):
        l = math.sqrt(sum(x * x for x in a))
        return [x / l for x in a]

    height, radius = 12.0, 3.0
    tiers = 19
    for tier in range(tiers):
        t = tier / (tiers - 1)
        y = height * (0.16 + 0.78 * t)
        r = radius * (1 - t) ** 0.95 + 0.35
        branches = 9 + int(7 * (1 - t))
        offset = random.random() * 6.28
        for i in range(branches):
            a = offset + i / branches * 6.2831853 + (random.random() - 0.5) * 0.5
            d = [math.cos(a), 0, math.sin(a)]
            reach = r * (0.8 + 0.35 * random.random())
            droop = reach * (0.28 + 0.2 * random.random())
            p0 = [d[0] * 0.08, y, d[2] * 0.08]
            p1 = [d[0] * reach, y - droop, d[2] * reach]
            roll = (random.random() - 0.5) * 0.7
            s = [-d[2] * math.cos(roll), math.sin(roll), d[0] * math.cos(roll)]
            w = reach * 0.56
            c = lambda p, k: [p[j] + s[j] * k for j in range(3)]
                                                                             
                                                     
            shade = (0.55 + 0.45 * t) * (0.85 + 0.3 * random.random())
            quad(leaves, [c(p0, -w * 0.5), c(p1, -w), c(p1, w), c(p0, w * 0.5)],
                 norm([d[0], 0.7, d[2]]), [[0, 0], [1, 0], [1, 1], [0, 1]], min(shade, 1.0))

                                                         
    for i in range(2):
        a = i * 1.5708
        s = [math.cos(a), 0, math.sin(a)]
        top, base, w = [0, height * 1.04, 0], [0, height * 0.86, 0], radius * 0.18
        c = lambda p, k: [p[j] + s[j] * k for j in range(3)]
        quad(leaves, [c(base, -w), c(top, -w * 0.2), c(top, w * 0.2), c(base, w)],
             norm([s[2], 0.5, -s[0]]), [[0, 0], [1, 0], [1, 1], [0, 1]], 1.0)

    sides, rings = 8, 6
    for ring in range(rings + 1):
        t = ring / rings
        rr = 0.28 * (1 - 0.65 * t)
        for side in range(sides + 1):
            a = side / sides * 6.2831853
            n = norm([math.cos(a), 0.15, math.sin(a)])
            bark["p"].append([n[0] * rr, 12.2 * t, n[2] * rr])
            bark["n"].append(n)
            bark["uv"].append([side / sides, t * 3])
            bark["c"].append([1.0, 1.0, 1.0, 1.0])
    for ring in range(rings):
        for side in range(sides):
            a = ring * (sides + 1) + side
            c = a + sides + 1
            bark["i"] += [a, c, a + 1, a + 1, c, c + 1]
    return leaves, bark


def write_glb(path):
    leaves, bark = build()
    blob = bytearray()
    views, accessors = [], []

    def add(data, fmt, comp, typ, count, target=None, minmax=None):
        while len(blob) % 4:
            blob.append(0)
        off = len(blob)
        blob.extend(struct.pack("<" + fmt * (len(data)), *data))
        view = {"buffer": 0, "byteOffset": off, "byteLength": len(blob) - off}
        if target:
            view["target"] = target
        views.append(view)
        acc = {"bufferView": len(views) - 1, "componentType": comp, "count": count, "type": typ}
        if minmax:
            acc["min"], acc["max"] = minmax
        accessors.append(acc)
        return len(accessors) - 1

    prims = []
    for g, mat in ((bark, 0), (leaves, 1)):
        flat = [x for p in g["p"] for x in p]
        mins = [min(p[j] for p in g["p"]) for j in range(3)]
        maxs = [max(p[j] for p in g["p"]) for j in range(3)]
        pos = add(flat, "f", 5126, "VEC3", len(g["p"]), 34962, (mins, maxs))
        nrm = add([x for n in g["n"] for x in n], "f", 5126, "VEC3", len(g["n"]), 34962)
        uv = add([x for t in g["uv"] for x in t], "f", 5126, "VEC2", len(g["uv"]), 34962)
        col = add([x for c in g["c"] for x in c], "f", 5126, "VEC4", len(g["c"]), 34962)
        idx = add(g["i"], "I", 5125, "SCALAR", len(g["i"]), 34963)
        prims.append({"attributes": {"POSITION": pos, "NORMAL": nrm, "TEXCOORD_0": uv, "COLOR_0": col},
                      "indices": idx, "material": mat})

    png = needle_texture()
    while len(blob) % 4:
        blob.append(0)
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(png)})
    blob.extend(png)
    while len(blob) % 4:
        blob.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "kinemium make_conifer_gltf.py"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": "Conifer"}],
        "meshes": [{"primitives": prims}],
        "materials": [
            {"name": "Bark", "pbrMetallicRoughness": {
                "baseColorFactor": [0.10, 0.07, 0.05, 1], "metallicFactor": 0, "roughnessFactor": 0.9}},
            {"name": "Needles", "alphaMode": "MASK", "alphaCutoff": 0.5, "doubleSided": True,
             "pbrMetallicRoughness": {"baseColorTexture": {"index": 0},
                                      "metallicFactor": 0, "roughnessFactor": 0.8}},
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987}],
        "images": [{"bufferView": len(views) - 1, "mimeType": "image/png"}],
        "bufferViews": views,
        "accessors": accessors,
        "buffers": [{"byteLength": len(blob)}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


if __name__ == "__main__":
    write_glb(sys.argv[1] if len(sys.argv) > 1 else "conifer.glb")
