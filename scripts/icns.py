"""Assemble the ten original PNG sizes rendered by icon.swift into a macOS icon."""
from pathlib import Path
from struct import pack, unpack
import sys

SIZES = {
    "icp4":(16,1),"ic11":(16,2),"icp5":(32,1),"ic12":(32,2),
    "ic07":(128,1),"ic13":(128,2),"ic08":(256,1),"ic14":(256,2),
    "ic09":(512,1),"ic10":(512,2)
}

def block(tag,data):
    return tag.encode("ascii")+pack(">I",len(data)+8)+data

def check(data):
    if data[:4] != b"icns" or unpack(">I",data[4:8])[0] != len(data):
        raise ValueError("Invalid icon container")
    remaining=set(SIZES)
    pos=8
    while pos < len(data):
        tag=data[pos:pos+4].decode("ascii")
        n=unpack(">I",data[pos+4:pos+8])[0]
        if tag not in remaining or n<36 or pos+n>len(data):
            raise ValueError(f"Invalid icon member {tag}")
        remaining.remove(tag)
        png=data[pos+8:pos+n]
        side,scale=SIZES[tag]
        if not png.startswith(b"\x89PNG\r\n\x1a\n") or unpack(">II",png[16:24])!=(side*scale,)*2:
            raise ValueError(f"Invalid image {tag}")
        pos+=n
    if remaining: raise ValueError("Some icon sizes are missing")

def write(folder,destination):
    payload=b""
    for tag,(side,scale) in SIZES.items():
        suffix="@2x" if scale==2 else ""
        payload+=block(tag,(folder/f"icon_{side}x{side}{suffix}.png").read_bytes())
    icon=block("icns",payload)
    check(icon)
    destination.write_bytes(icon)
    check(destination.read_bytes())

if __name__=="__main__":
    write(Path(sys.argv[1]),Path(sys.argv[2]))
