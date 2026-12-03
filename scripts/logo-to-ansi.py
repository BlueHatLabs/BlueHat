#!/usr/bin/env python3
import sys
from PIL import Image
src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
im.thumbnail((38, 20), Image.Resampling.LANCZOS)
colors=[(0,0,0),(170,0,0),(0,170,0),(170,85,0),(0,0,170),(170,0,170),(0,170,170),(170,170,170),(85,85,85),(255,85,85),(85,255,85),(255,255,85),(85,85,255),(255,85,255),(85,255,255),(255,255,255)]
def nearest(p):
 return min(range(16),key=lambda j:sum((p[c]-colors[j][c])**2 for c in range(3)))
def fg(j): return 30+j if j<8 else 90+j-8
def bg(j): return 40+j if j<8 else 100+j-8
out=[]
px=im.load()
for y in range(0,im.height,2):
 line=[]
 for x in range(im.width):
  a=nearest(px[x,y]); b=nearest(px[x,min(y+1,im.height-1)])
  line.append(f"\033[{fg(a)};{bg(b)}m▀")
 out.append("".join(line)+"\033[0m")
with open(dst,"w",encoding="utf-8") as f: f.write("\n".join(out)+"\n")
