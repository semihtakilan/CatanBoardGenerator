#!/usr/bin/env python3
"""Stages the six App Store pictures as one game night, shot by shot, and writes them to
../../marketing/<store locale>/.

The games are the heroes: the island rises out of the phone, the cards fan out of it, a
forest grows on the table. The phone's screens are the app's own (../../screenshots).

    python3 art/scenes.py [folder]     (after art/panorama.py; needs Pillow, numpy)
"""
import glob, os, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image, ImageDraw
from lino import *

ROOT=Path(__file__).resolve().parent.parent
REPO=ROOT.parent.parent
OUT=Path(sys.argv[1]) if len(sys.argv)>1 else ROOT.parent/'marketing'
SHELL=sorted(glob.glob(os.path.expanduser('~/Library/Caches/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell')))[-1]
S,H=1320,2868
D=f'file://{REPO}/Design'
WORDS={
 'tr':[('Bu akşam','ne oynuyoruz?'),('Adil ada.','Kavga yok.'),('Yedi kart açtın.','Kaç puan?'),('Ormanı sen kur,','puanı biz sayalım.'),('Güzel geceler','unutulmasın.'),('Rövanş','haftaya!')],
 'en':[('What are we','playing tonight?'),('A fair island.','No arguments.'),('Seven cards.','How many points?'),('You grow the forest,','we count it.'),('Good nights','are worth keeping.'),('Rematch','next week!')]}
NIGHTS={'tr':('Tek puanla!','Ateş başında','Kerem’in gecesi'),'en':('By one point!','By the fire','Kerem’s night')}
PROMISE={'tr':'Reklam yok. Üyelik yok.','en':'No ads. No sign-up.'}
NAMES=('game-night','island','cards','forest','memories','rematch')

def at(i,x,y,w,html,rot=0,extra=''):
    return f'<div style="position:absolute;left:{i*S+x}px;top:{y}px;width:{w}px;transform:rotate({rot}deg);{extra}">{html}</div>'
def img(src,css=''): return f'<img src="{src}" style="width:100%;display:block;{css}">'
SH='filter:drop-shadow(0 26px 14px rgba(20,10,4,.5));'
def art(i,name,x,y,w,rot=0,css=''): return at(i,x,y,w,img(f'{D}/{name}.png',SH+css),rot)
def phone(shot,css=''):
    # the frame's opening, as shares of its picture
    return (f'<div style="position:relative;{css}"><img src="{shot}" style="position:absolute;left:{FX}%;top:{FY}%;width:{FW}%;height:{FHH}%;object-fit:cover;object-position:top;border-radius:{FR}">'
            f'<img src="file://{ROOT}/public/frames/iphone-portrait.png" style="position:relative;width:100%;display:block"></div>')
f=Image.open(ROOT/'public/frames/iphone-portrait.png').convert('RGBA');a=f.getchannel('A');fw,fh=f.size
cx,cy=fw//2,fh//2
l=next(x for x in range(cx,0,-1) if a.getpixel((x,cy))>20);r=next(x for x in range(cx,fw) if a.getpixel((x,cy))>20)
t=next(y for y in range(cy,0,-1) if a.getpixel((cx//2+40,y))>20);b=next(y for y in range(cy,fh) if a.getpixel((cx,y))>20)
FX,FY,FW,FHH=(l-3)/fw*100,(t-3)/fh*100,(r-l+6)/fw*100,(b-t+6)/fh*100
FR='13%/6.2%'
def svg(body,css=''): return f'<svg width="{6*S}" height="{H}" style="position:absolute;left:0;top:0;{css}">{FILTERS}<g filter="url(#r)">{body}</g></svg>'
def glow(i,x,y,r,o=.55): return f'<div style="position:absolute;left:{i*S+x-r}px;top:{y-r}px;width:{2*r}px;height:{2*r}px;background:radial-gradient(circle,rgba(234,178,67,{o}),rgba(234,178,67,0) 68%)"></div>'

def page(lang,tmp):
    shot=lambda n:f'file://{ROOT.parent}/screenshots/{"en-US" if lang=="en" else "tr"}/{n}.png'
    o=''.join(f'<img src="file://{ROOT}/public/pano/bg-{i+1}.jpg" style="position:absolute;left:{i*S}px;top:0">' for i in range(6))
    # the land steps back, so what is on the table comes forward
    o+=f'<div style="position:absolute;inset:700px 0 520px;background:linear-gradient(rgba(13,33,54,0),rgba(13,33,54,.5) 40%,rgba(13,33,54,.32))"></div>'
    # 1. The owl asks.
    o+=glow(0,660,1250,900,.4)
    o+=at(0,350,1130,620,phone(shot('01-board')),0,SH)
    o+=at(0,300,612,720,img(f'file://{ROOT}/public/owl.png'))
    o+=art(0,'Emblems/flip7',-60,1700,800,-6)
    o+=art(0,'Emblems/harmonies',600,1810,820,2)
    # 2. The island rises out of the phone.
    o+=glow(1,660,1500,1000,.55)
    lie='transform:perspective(3600px) rotateX(52deg) rotateZ(-24deg);transform-style:preserve-3d;'
    o+=at(1,185,1230,790,f'<div style="{lie}">{phone(tmp+"/sea.png","filter:brightness(.72) drop-shadow(-30px 50px 30px rgba(20,10,4,.6))")}</div>')
    deck=''.join(f'<img src="{tmp}/island.png" style="position:absolute;left:0;top:0;width:100%;transform:translateZ({z}px);{"filter:brightness(.38) sepia(.5)" if z<70 else ""}">' for z in range(0,71,5))
    o+=at(1,20,900,1280,f'<div style="position:relative;height:1190px;{lie}">{deck}</div>',0,'filter:drop-shadow(0 150px 50px rgba(8,14,26,.62));')
    # 3. Seven cards, fanned.
    o+=glow(2,660,1500,1050,.5)
    for k,n in enumerate((1,3,5,8,9,11,12)):
        o+=f'<img src="{D}/Flip7/{n}.png" style="position:absolute;left:{2*S+660-158}px;top:830px;width:316px;transform-origin:50% 770px;transform:rotate({(k-3)*22.5}deg);{SH}">'
    o+=at(2,340,1330,640,phone(shot('02-hand')),0,SH)
    o+=art(2,'Flip7/Double',60,2180,340,-14)
    o+=at(2,835,2170,455,f'<div style="position:relative">{img(D+"/World/WorldToken.png",SH)}<b style="position:absolute;inset:0;display:grid;place-items:center;font-size:186px;color:#aa502f;padding-bottom:22px">113</b></div>',7)
    # 4. A forest on the table.
    o+=glow(3,660,1500,1000,.4)
    o+=art(3,'Harmonies/TallTree',850,1010,480)+art(3,'Harmonies/Mountain3',30,1130,430)
    o+=at(3,340,860,680,phone(shot('03-sheet')),4,SH)
    o+=art(3,'Harmonies/Tree',-20,1590,430)+art(3,'Harmonies/Building',930,1610,370)
    o+=art(3,'Emblems/harmonies',90,1880,1060)+art(3,'Harmonies/Field',830,2480,440,4)
    # 5. The phone hangs on the line with the other nights.
    posts=''.join(shape(f'M{x-34} 700Q{x} 676 {x+34} 700L{x+40} 2520H{x-40}Z','#8a5229',cuts(x-34,700,x+34,2500,46,'#4d2914',90,150,9,x)+cuts(x-34,700,x+10,2500,16,'#c07a3c',90,120,8,x+1),20) for x in (4*S+62,5*S-62))
    line=f'M{4*S+62} 830Q{4*S+660} 1010 {5*S-62} 830'
    ropes=f'<path d="{line}" fill="none" stroke="{K}" stroke-width="40"/><path d="{line}" fill="none" stroke="#dcb36a" stroke-width="22"/><path d="{line}" fill="none" stroke="#8d5c2a" stroke-width="22" stroke-dasharray="7 20"/>'
    o+=glow(4,660,1500,950,.4)+svg(posts+ropes)
    def polaroid(n,words,x,y,w,rot,pegs):
        return at(4,x,y,w,f'<div style="position:relative;background:#fffbf3;border:9px solid {K};border-radius:10px;padding:26px 26px 20px;{SH}"><img src="file://{ROOT.parent}/screenshots/photos/photo-{n}.jpg" style="width:100%;height:{int(w*.72)}px;object-fit:cover;display:block"><div style="font-size:{int(w*.098)}px;color:#2b1d14;text-align:center;padding-top:18px;white-space:nowrap">{words}</div></div>'+(f'<img src="{D}/World/WorldPeg3.png" style="position:absolute;left:46%;top:-88px;width:52px">' if pegs else ''),rot)
    a1,a2,a3=NIGHTS[lang]
    o+=at(4,345,935,640,phone(shot('04-memories')),2.5,'transform-origin:50% 0;'+SH)
    o+=''.join(f'<img src="{D}/World/WorldPeg3.png" style="position:absolute;left:{4*S+x}px;top:840px;width:64px;transform:rotate({q}deg)">' for x,q in((470,-3),(800,5)))
    o+=polaroid(2,a2,50,2060,540,-8,0)+polaroid(1,a1,600,1970,650,6,0)
    # 6. The winner's stump.
    o+=glow(5,660,1450,1100,.6)
    o+=svg(''.join(star(5*S+x,y,q,'#f0c25e') for x,y,q in((130,820,34),(1190,900,40),(90,1330,26),(1240,1420,30),(230,1650,22),(1130,1720,24))))
    o+=art(5,'World/WorldStumpThirdTop',-60,2290,560)+art(5,'World/WorldStumpThirdTop',820,2350,560,0,'transform:scaleX(-1);')
    o+=art(5,'World/WorldStumpThirdTop',270,2140,800)
    o+=at(5,345,1010,630,phone(shot('05-players')),0,SH)
    crown=shape(f'M{5*S+500} 1010L{5*S+470} 800L{5*S+580} 890L{5*S+660} 740L{5*S+740} 890L{5*S+850} 800L{5*S+820} 1010Z','#eab243',cuts(5*S+490,860,5*S+830,1000,16,'#fbdc8c',0,90,9,3)+cuts(5*S+490,930,5*S+830,1010,9,'#b97b20',0,90,8,5),20)
    o+=svg(crown+pawn(5*S+215,2170,1.05,'#2f6a9e','#6fa3cb','#1b4469')+pawn(5*S+1105,2225,1.05,'#d2603a','#ee9468','#8c3218'))
    for i,(q,p) in enumerate(WORDS[lang]):
        o+=f'<h1 style="position:absolute;left:{i*S}px;top:150px;width:{S}px;margin:0;text-align:center;font-size:168px;line-height:1.24;color:#fff6e3;white-space:nowrap"><span>{q}<br><i>{p}</i></span></h1>'
    o+=f'<div style="position:absolute;left:{5*S}px;top:598px;width:{S}px;text-align:center;line-height:1;font-size:66px;color:#fff6e3">{PROMISE[lang]}</div>'
    # every headline as large as its longer line allows
    o+=f'<script>document.fonts.ready.then(()=>document.querySelectorAll("h1").forEach(h=>{{const w=h.firstChild.getBoundingClientRect().width;if(w>{S-130})h.style.fontSize=168*{S-130}/w+"px"}}))</script>'
    font=f'file://{ROOT}/public/fonts/imported/tablefolkcarved.woff2'
    return f'<meta charset="utf-8"><style>@font-face{{font-family:C;src:url({font})}}body{{margin:0;width:{6*S}px;height:{H}px;overflow:hidden;position:relative;font-family:C;background:#0d2136}}b,h1{{font-weight:400}}h1 span{{display:inline-block}}i{{font-style:normal;color:#eab243}}</style>{o}'

if __name__=='__main__':
    with tempfile.TemporaryDirectory() as tmp:
        for lang in WORDS:
            folder='en-US' if lang=='en' else 'tr'
            # the island alone, cut out of the app's own screen along its six corners
            isl=Image.open(ROOT.parent/'screenshots'/folder/'01-board.png').convert('RGB').crop((0,770,S,1940));m=Image.new('L',isl.size,0)
            ImageDraw.Draw(m).polygon([(312,14),(1008,14),(1319,568),(1008,1146),(312,1146),(0,568)],fill=255)
            # and the screen it left behind
            sea=Image.open(ROOT.parent/'screenshots'/folder/'01-board.png').convert('RGB');sea.paste((9,28,48),(0,770),m);sea.save(f'{tmp}/sea.png')
            isl.putalpha(m);isl.save(f'{tmp}/island.png')
            Path(tmp,'p.html').write_text(page(lang,tmp))
            subprocess.run([SHELL,'--disable-gpu','--hide-scrollbars','--allow-file-access-from-files',f'--window-size={6*S},{H}',f'--user-data-dir={tmp}/u',f'--screenshot={tmp}/p.png',f'file://{tmp}/p.html'],stderr=subprocess.DEVNULL,timeout=170,check=True)
            whole=Image.open(f'{tmp}/p.png').convert('RGB');(OUT/folder).mkdir(parents=True,exist_ok=True)
            for old in (OUT/folder).glob('*.png'): old.unlink()
            for i,n in enumerate(NAMES): whole.crop((i*S,0,(i+1)*S,H)).save(OUT/folder/f'{i+1:02d}-{n}.png')
            print(folder)
