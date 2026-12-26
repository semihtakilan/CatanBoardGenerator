#!/usr/bin/env python3
"""Draws the picture behind the six App Store screenshots and cuts it into public/pano/.

The app's own scenes (Design/World) are joined into one land, each cut along the line where
it differs least from its neighbour. Over it goes an evening sky that turns to night from
left to right, and in front of it one long table with the pieces of a game night on it.
It also draws public/owl.png, the owl that leans on the first phone and on the table.

    python3 art/panorama.py        (macOS; needs Pillow, numpy and playwright's headless shell)
"""
import glob, os, random, subprocess, tempfile
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter
from lino import *

ROOT = Path(__file__).resolve().parent.parent
WORLD = ROOT.parent.parent / "Design" / "World"
SHELL = sorted(glob.glob(os.path.expanduser("~/Library/Caches/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell")))[-1]
W,H,BOT=7920,2868,2420
HH=H
# scene, scale, top edge; one for each screenshot
SCENES=[('WorldScene1',1.50,760),('WorldFlip7',1.62,860),('WorldHarmonies',1.62,1010),('WorldScene2',1.42,960),('WorldPodium',1.42,1000),('WorldValley',1.62,1130)]
DUSK='<linearGradient id="dusk" x1="0" x2="1" y1="0" y2="0"><stop offset="0" stop-color="#0d2136" stop-opacity="0"/><stop offset="1" stop-color="#0d2136" stop-opacity=".42"/></linearGradient>'
wood=('#c98743','#e7ad5b','#8a5229')


def land(tmp):
    out=np.zeros((H,W,4),np.float32); right=None
    for i,(n,s,y) in enumerate(SCENES):
        im=Image.open(f'{tmp}/{n}.png').convert('RGBA'); im=im.resize((round(im.width*s),round(im.height*s)),3).filter(ImageFilter.UnsharpMask(2,60,2))
        a=np.asarray(im).astype(np.float32); x=round(660+1320*i-a.shape[1]/2)
        h=min(a.shape[0],H-y); layer=np.zeros_like(out); 
        x0,x1=max(0,x),min(W,x+a.shape[1]); layer[y:y+h,x0:x1]=a[:h,x0-x:x1-x]
        if y+h<BOT: # short piece: mirror the last rows downwards, the table hides most of it
            k=BOT-(y+h); layer[y+h:BOT,x0:x1]=layer[y+h-k:y+h,x0:x1][::-1]
        if right is None: out=layer
        else:
            o0,o1=x0+12,right-12; w=o1-o0
            A,B=out[:,o0:o1],layer[:,o0:o1]
            pa,pb=A[...,:3]*A[...,3:]/255,B[...,:3]*B[...,3:]/255
            lum=(pa.sum(2)+pb.sum(2))/6
            c=np.abs(pa-pb).sum(2)+.5*lum+np.abs(A[...,3]-B[...,3])*1.2+4
            c+=np.linspace(-1,1,w)[None]**4*60
            D=c.copy()
            for r in range(1,H):
                p=np.pad(D[r-1],2,constant_values=1e12); D[r]+=np.minimum.reduce([p[k:k+w] for k in range(5)])
            cut=np.zeros(H,int); cut[-1]=D[-1].argmin()
            for r in range(H-2,-1,-1):
                j=cut[r+1]; lo=max(0,j-2); cut[r]=lo+D[r,lo:j+3].argmin()
            m=np.clip((np.arange(w)[None]-cut[:,None])/5+.5,0,1)[...,None]
            al=A[...,3:]*(1-m)+B[...,3:]*m
            rgb=(A[...,:3]*A[...,3:]*(1-m)+B[...,:3]*B[...,3:]*m)/np.maximum(al,1)
            # a carved line where one hill lies in front of the next
            line=np.clip(1-np.abs(np.arange(w)[None]-cut[:,None])/7,0,1)[...,None]*.8
            rgb=rgb*(1-line)+np.array([43,24,14])*line
            out[:,o0:o1]=np.concatenate([rgb,al],2); out[:,o1:]=layer[:,o1:]
        right=x1
    out[BOT:]=0
    # far mountains behind the card town: the first scene, turned over, hazy
    im=Image.open(f'{tmp}/WorldScene1.png').convert('RGBA'); im=im.resize((1776,round(im.height*1.5)),3).crop((0,0,1776,1000))
    far=np.zeros_like(out)
    for a,x in ((np.asarray(im),-228),(np.asarray(im)[:,::-1],1548)):
        x0,x1=max(0,x),x+1776; far[760:1760,x0:x1]=a[:,x0-x:]
    far[:,2440:]=0
    far[...,:3]=far[...,:3]*.72+np.array([36,84,124])*.28
    a=out[...,3:]/255; fa=far[...,3:]/255
    al=a+fa*(1-a); out[...,:3]=(out[...,:3]*a+far[...,:3]*fa*(1-a))/np.maximum(al,1e-3); out[...,3:]=al*255
    # evening: the light goes from left to right, yellow lights stay lit
    t=np.linspace(0,1,W)[None,:,None]**1.1
    rgb=out[...,:3]; night=rgb*np.array([.50,.56,.74])
    lit=np.clip((rgb[...,0:1]-rgb[...,2:3]-95)/70,0,1)*np.clip((rgb[...,1:2]-120)/60,0,1)*.45
    k=t*.8*(1-lit); out[...,:3]=rgb*(1-k)+night*k
    return Image.fromarray(np.clip(out,0,255).astype(np.uint8))


def sky():
    o=''
    r=random.Random(8)
    for _ in range(430):
        x,y=r.uniform(0,W),r.uniform(0,1500); c='#3f79a6' if x<2500 else '#2f618b' if x<5000 else '#1f4362'
        o+=g(x,y,r.uniform(70,170),r.uniform(5,10),r.uniform(-9,9),c,.75)
    R=random.Random(21)
    for i in range(34):
        x=(i+R.uniform(.1,.9))*W/34; y=R.choice((R.uniform(50,165),R.uniform(690,900)))
        if y<400 and abs(x%1320-660)<470: y=R.uniform(700,900)
        if R.random()<.35+x/W*.65: o+=star(x,y,R.uniform(12,27))
    return o
def card(x,y,a,face,mark,w=190,h=268):
    d=f'M{-w/2+22} {-h}H{w/2-22}Q{w/2} {-h} {w/2} {-h+22}V-22Q{w/2} 0 {w/2-22} 0H{-w/2+22}Q{-w/2} 0 {-w/2} -22V{-h+22}Q{-w/2} {-h} {-w/2+22} {-h}Z'
    hi='#e2cb97' if face=='#f8ebca' else '#3b719c'
    return f'<g transform="translate({x} {y}) rotate({a})">'+shape(d,face,cuts(-w/2,-h,w/2,0,14,hi,0,80,7,int(x)),15)+star(0,-h/2,52,mark)+'</g>'
def token(x,y,c,hi,lo,r=96):
    d=f'M{x-r} {y}V{y+34}A{r} {r*.42:.0f} 0 0 0 {x+r} {y+34}V{y}Z'
    return shape(d,lo,'',14)+shape(f'M{x-r} {y}A{r} {r*.42:.0f} 0 1 1 {x+r} {y}A{r} {r*.42:.0f} 0 1 1 {x-r} {y}Z',c,cuts(x-r,y-r*.4,x+r,y+r*.4,12,hi,0,70,7,int(y)),14)
RED,GRN,GLD,BLU,CRM=('#d2603a','#ee9468','#8c3218'),('#7d9438','#b3c667','#47662a'),('#eab243','#fbdc8c','#b97b20'),('#2f6a9e','#6fa3cb','#1b4469'),('#e6cd98','#f8ebca','#a98a55')
def tiles(x,y,cs):
    return f'<g transform="translate({x} {y}) scale(.62)">'+''.join(slab((-1)**i*12,-80-i*118,250,84,72,*c) for i,c in enumerate(cs))+'</g>'
def sh(x,y,rx,ry=26): return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="#4d2914" opacity=".5"/>'
def table():
    d='M-300 2352Q900 2322 2300 2350T5000 2338T8300 2350V3100H-300Z'
    o=shape(d,wood[0],cuts(-50,2380,W+50,2868,620,wood[1],0,230,10,4,5)+cuts(-50,2370,W+50,2868,400,wood[2],0,230,9,6,5),26)
    for y in(2520,2705): o+=f'<path d="M-50 {y}Q2000 {y-16} 4000 {y+6}T8000 {y}" fill="none" stroke="#6d3d1b" stroke-width="9"/>'
    return o
def things():
    o=''
    # between 1 and 2: tiles and a piece
    x=1320;o+=sh(x,2700,210)+tiles(x-40,2690,(GRN,GLD,RED))+pawn(x+118,2640,.62,*BLU,14)
    # between 2 and 3: cards
    x=2640;o+=sh(x,2716,190)+card(x-62,2690,-15,'#24557c','#f3d9a0')+card(x+72,2700,13,'#24557c','#f3d9a0')+card(x+4,2716,-1,'#f8ebca','#d2603a')
    # between 3 and 4: stacks of wooden pieces
    x=3960;o+=sh(x,2716,220)
    for i,c in enumerate((BLU,BLU,CRM)): o+=token(x-104,2660-i*44,*c)
    for i,c in enumerate((RED,RED,GRN,GRN)): o+=token(x+98,2676-i*44,*c)
    # between 4 and 5: a memory on the table
    x=5280;pic='M-128 -128H128V92H-128Z'
    sc=f'<rect x="-140" y="-140" width="280" height="250" fill="#163c5e"/>'+moon(62,-72,34,s=8)+star(-70,-88,18)+shape('M-150 40Q-60 -30 30 30T150 10V110H-150Z','#7d9438',cuts(-140,10,140,90,14,'#4c6627',-10,50,6,2),9)+pine(-62,52,.5,7)+house(28,54,.6,w=7)
    o+=sh(x+4,2706,190,34)+f'<g transform="translate({x} 2560) rotate(-8)">'+shape('M-158 -158H158V170H-158Z','#f8ebca',cuts(-150,110,150,165,8,'#e2cb97',0,70,7,3),15)+inside(pic,sc)+P(pic,'none',10)+'</g>'+pawn(x+168,2664,.5,*RED,13)
    # between 5 and 6: the winner
    x=6600;o+=sh(x,2716,220)+pawn(x-112,2640,.6,*GRN,14)+pawn(x+112,2640,.6,*RED,14)+pawn(x,2640,.86,*GLD,16)
    y=2640-.86*232;o+=shape(f'M{x-74} {y+62}L{x-86} {y-30}L{x-38} {y+12}L{x} {y-52}L{x+38} {y+12}L{x+86} {y-30}L{x+74} {y+62}Z','#fbdc8c',cuts(x-70,y,x+70,y+60,6,'#eab243',0,50,6,3),13)
    # both ends
    o+=sh(40,2700,150)+tiles(16,2690,(CRM,GRN))
    o+=sh(7900,2712,170)+token(7880,2660,*GLD,r=120)+token(7892,2612,*BLU,r=120)
    return o


def shot(tmp,name,w,h,html,*extra):
    Path(tmp,name+'.html').write_text(html)
    subprocess.run([SHELL,'--disable-gpu','--hide-scrollbars','--allow-file-access-from-files',f'--window-size={w},{h}',f'--user-data-dir={tmp}/{name}-profile',*extra,f'--screenshot={tmp}/{name}.png',f'file://{tmp}/{name}.html'],stderr=subprocess.DEVNULL,timeout=170,check=True)
    return Image.open(f'{tmp}/{name}.png')

with tempfile.TemporaryDirectory() as tmp:
    for f in WORLD.glob('World*'):
        if f.stem in [s[0] for s in SCENES]:
            subprocess.run(['sips','-s','format','png',str(f),'--out',f'{tmp}/{f.stem}.png'],check=True,capture_output=True)
    land(tmp).save(f'{tmp}/land.png',compress_level=1)
    xs=np.arange(W)/W
    line=np.stack([np.interp(xs,[0,.3,.68,1],c) for c in ((42,36,23,13),(96,85,57,33),(143,124,90,54))],1)
    Image.fromarray(np.clip(line[None]+np.random.default_rng(1).uniform(-1.2,1.2,(H,W,1)),0,255).astype('uint8')).save(f'{tmp}/sky.png',compress_level=1)
    svg=f'<svg width="{W}" height="{H}">'
    filters=FILTERS.replace('</defs>',DUSK+'</defs>')
    page=(f'<style>body{{margin:0}}svg,img{{display:block;position:absolute;left:0;top:0}}</style><img src="sky.png">{svg}{filters}<g filter="url(#r)">{sky()}</g></svg>'
          f'<img src="land.png">{svg}<g filter="url(#r)">{table()}{things()}<path d="M0 2352V2868H{W}V2338Z" fill="url(#dusk)"/></g><rect width="{W}" height="{H}" filter="url(#n)" opacity=".2"/></svg>')
    picture=shot(tmp,'panorama',W,H,page).convert('RGB')
    for i in range(6):
        picture.crop((i*1320,0,(i+1)*1320,H)).save(ROOT/'public'/'pano'/f'bg-{i+1}.jpg',quality=92,subsampling=0)
    bird=(f'<style>body{{margin:0}}svg{{display:block}}</style><svg width="1400" height="1120" viewBox="-60 0 1144 915">{FILTERS}<g filter="url(#r)"><clipPath id="e"><path d="M-60 0H1090V800H-60Z"/></clipPath>'
          f'<g clip-path="url(#e)">{owl()}</g>{wings()}</g></svg>')
    shot(tmp,'owl',1400,1120,bird,'--default-background-color=00000000').save(ROOT/'public'/'owl.png',optimize=True)
print('6 backgrounds and the owl in',ROOT/'public')
