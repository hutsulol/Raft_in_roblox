"""Локальное оформление звёзд и фонов, стандартная библиотека Python."""
import math
import struct
import zlib
from pathlib import Path

directory = Path(__file__).resolve().parents[3] / "out/gun_range/content/RaftGunsLocal/ui"
directory.mkdir(exist_ok=True, parents=True)


def chunk(tag, data):
    return struct.pack(">I", len(data))+tag+data+struct.pack(">I", zlib.crc32(tag+data))


def png(name, pixel):
    raw = bytearray()
    for j in range(128):
        raw.append(0)
        for i in range(128):
            raw.extend(pixel((i-63.5)/64, (j-63.5)/64))
    header = struct.pack(">2I5B",128,128,8,6,0,0,0)
    (directory/(name+".png")).write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",header)
        +chunk(b"IDAT",zlib.compress(raw))+chunk(b"IEND",b""))


def star(x,y):
    angle = abs((math.atan2(x,-y)+math.pi/5)%(math.tau/5)-math.pi/5)
    inside = math.hypot(x,y)*(math.cos(angle)+2.25*math.sin(angle))
    if inside>.99:
        return (0,0,0,0)
    if inside>.82:
        return (89,48,20,255)
    return (255, round(195-45*y), 49, 255)


png("star",star)
png("half",lambda x,y: star(x,y) if x<=0 else (0,0,0,0))
png("glow",lambda x,y: (255,220,133,int(220*max(0,1-x*x-y*y)**3)))
png("coin",lambda x,y: (255,191,36,255) if x*x+y*y<.9 else (0,0,0,0))
for name,color in dict(gray=(97,123,136),green=(29,146,101),blue=(29,116,186),
                       epic=(151,65,161),legendary=(215,140,33)).items():
    png(name,lambda x,y: [int(c*(1-.41*math.hypot(x,y))) for c in color]+[255])
