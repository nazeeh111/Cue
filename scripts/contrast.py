#!/usr/bin/env python3
"""Check a synthetic reading surface. Uses only the local Cue UI test outputs."""
from pathlib import Path
from PIL import Image
import sys

root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(".work/ui")
def color(image, x, y):
    return image.getpixel((round(x*image.width/484),round(y*image.height/212)))

def contrast(pixel):
    rgb=[channel/255 for channel in pixel[:3]]
    r,g,b=[c/12.92 if c<=0.04045 else ((c+0.055)/1.055)**2.4 for c in rgb]
    return 1.05/(0.05+.2126*r+.7152*g+.0722*b)

for name, background in (("on-light",255),("on-dark",0)):
    img=Image.open(root/(name+".png")).convert("RGB")
    if abs(color(img,8,8)[0]-background)>10:
        raise ValueError("Missing reference background")
    # Sample a blank stretch between title and controls. Test foreground
    # contrast independently so a fully transparent or empty card fails.
    patch=color(img,158,54)
    ratio=contrast(patch)
    body=img.crop((int(img.width*.1),int(img.height*.375),int(img.width*.9),int(img.height*.79)))
    if ratio<7 or sum(body.convert("L").histogram()[218:])<180:
        raise ValueError(f"Low contrast or missing content on {name}")
    print(f"::notice::{name} · white on sampled tint {ratio:.2f} to 1",flush=True)
for name,w,h in [("answer",424,152),("correction",424,152),("conflict",424,152),("long-answer",532,330)]:
    frame=Image.open(root/(name+".png"))
    if frame.width*h != frame.height*w:
        raise ValueError("Unexpected bounds for "+name)
print("PASS · stable compact and expanded bounds")
