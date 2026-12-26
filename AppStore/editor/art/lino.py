"""The hand the Tablefolk owl and the table are drawn in: thick walnut lines, flat colour
and short knife cuts, as SVG. The icon and the banner are drawn with the same pieces."""
import math, random

K, W = "#331b10", 30
n = [0]

def P(d,f,s=20,x=''): return f'<path d="{d}" fill="{f}" stroke="{K}" stroke-width="{s}" stroke-linejoin="round" stroke-linecap="round" {x}/>'

def C(x,y,r,f,s=20,ry=None): return f'<ellipse cx="{x}" cy="{y}" rx="{r}" ry="{ry or r}" fill="{f}" stroke="{K}" stroke-width="{s}"/>'

def g(x,y,l,w,a,c,o=1):
    return f'<path transform="translate({x:.0f} {y:.0f}) rotate({a:.0f})" d="M{-l/2:.0f} 0Q0 {-w:.0f} {l/2:.0f} 0Q0 {w:.0f} {-l/2:.0f} 0Z" fill="{c}" opacity="{o}"/>'

def inside(d,body):
    n[0]+=1;i=f'c{n[0]}'
    return f'<clipPath id="{i}"><path d="{d}"/></clipPath><g clip-path="url(#{i})">{body}</g>'

def cuts(x0,y0,x1,y1,k,c,a=0,l=70,w=9,seed=1,j=14,o=1):
    r=random.Random(seed);return ''.join(g(r.uniform(x0,x1),r.uniform(y0,y1),l*r.uniform(.6,1.4),w*r.uniform(.6,1.3),a+r.uniform(-j,j),c,o) for _ in range(k))

def shape(d,f,cut='',s=20): return P(d,f,0)+inside(d,cut)+P(d,'none',s)

def star(x,y,r,c='#f3d9a0'):
    p=[];
    for i in range(8):
        a=i*math.pi/4;q=r if i%2==0 else r*.28;p.append(f'{x+q*math.sin(a):.0f} {y-q*math.cos(a):.0f}')
    return f'<path d="M{"L".join(p)}Z" fill="{c}"/>'

def moon(x,y,r,f='#f0c25e',s=18):
    d=f'M{x+r*.35:.0f} {y-r*.94:.0f}A{r} {r} 0 1 0 {x+r*.94:.0f} {y+r*.35:.0f}A{r*.78:.0f} {r*.78:.0f} 0 1 1 {x+r*.35:.0f} {y-r*.94:.0f}Z'
    return shape(d,f,cuts(x-r,y-r,x+r,y+r,16,'#fbe3a0',55,r*.5,r*.05,3),s)

def hexp(x,y,r,sq=1,flat=True):
    o=0 if flat else 30
    return 'M'+'L'.join(f'{x+r*math.cos(math.radians(60*i+o)):.0f} {y+sq*r*math.sin(math.radians(60*i+o)):.0f}' for i in range(6))+'Z'

def pawn(x,y,s,c,hi,lo,w=20):
    T=lambda a,b:f'{x+a*s:.0f} {y+b*s:.0f}'
    d=f'M{T(-105,210)}Q{T(-108,20)} {T(-46,-60)}L{T(46,-60)}Q{T(108,20)} {T(105,210)}Q{T(0,240)} {T(-105,210)}Z'
    b=cuts(x-95*s,y-40*s,x-35*s,y+200*s,9,hi,96,90*s,9*s,5)+cuts(x+45*s,y-20*s,x+105*s,y+210*s,16,lo,84,110*s,12*s,6)
    h=f'M{T(-74,-118)}A{74*s:.0f} {74*s:.0f} 0 1 1 {T(74,-118)}A{74*s:.0f} {74*s:.0f} 0 1 1 {T(-74,-118)}Z'
    return shape(d,c,b,w)+shape(h,c,cuts(x-60*s,y-180*s,x-10*s,y-110*s,6,hi,-45,60*s,9*s,8)+cuts(x+20*s,y-110*s,x+70*s,y-50*s,8,lo,-45,60*s,10*s,9),w)

def pine(x,y,s,w=14,c='#47662a'):
    o=P(f'M{x-10*s} {y}L{x-10*s} {y-40*s}L{x+10*s} {y-40*s}L{x+10*s} {y}Z','#7b4a26',w*.7)
    for k,(yy,ww) in enumerate(((-25,70),(-85,56),(-140,40))):
        d=f'M{x-ww*s} {y+yy*s}Q{x-ww*s*.4} {y+(yy-45)*s} {x} {y+(yy-105)*s}Q{x+ww*s*.4} {y+(yy-45)*s} {x+ww*s} {y+yy*s}Q{x} {y+(yy+16)*s} {x-ww*s} {y+yy*s}Z'
        o+=shape(d,c,cuts(x-ww*s,y+(yy-80)*s,x,y+yy*s,6,'#8aa347',110,42*s,6*s,k+2),w)
    return o

def house(x,y,s,roof='#b8452c',w=14):
    q=lambda a,b:f'{x+a*s:.0f} {y+b*s:.0f}'
    return P(f'M{q(-45,0)}L{q(-45,-60)}L{q(0,-105)}L{q(45,-60)}L{q(45,0)}Z','#f3e0b4',w)+P(f'M{q(-62,-48)}L{q(0,-118)}L{q(62,-48)}L{q(48,-34)}L{q(0,-84)}L{q(-48,-34)}Z',roof,w)+P(f'M{q(-13,0)}L{q(-13,-38)}L{q(13,-38)}L{q(13,0)}Z','#f0b63e',w*.7)

def rays(x,y,r0,r1,c,k=36,o=1):
    r=random.Random(4);return ''.join(g(x+math.cos(a)*(m:=r.uniform(r0,r1)),y+math.sin(a)*m,r.uniform(70,130),11,math.degrees(a),c,o) for a in [2*math.pi*i/k for i in range(k)] for _ in range(2))

def slab(x,y,rx,ry,h,c,hi,lo):
    top=[(x+rx*a,y+ry*b) for a,b in((-1,0),(-.52,-1),(.52,-1),(1,0),(.52,1),(-.52,1))]
    t='M'+'L'.join(f'{a:.0f} {b:.0f}' for a,b in top)+'Z'
    side=f'M{x-rx} {y}L{x-.52*rx:.0f} {y+ry}L{x+.52*rx:.0f} {y+ry}L{x+rx} {y}L{x+rx-12} {y+h}L{x+.52*rx:.0f} {y+ry+h}L{x-.52*rx:.0f} {y+ry+h}L{x-rx+12} {y+h}Z'
    return shape(side,lo,cuts(x-rx,y,x+rx,y+ry+h,22,K,90,60,8,int(y),8,.55),W)+shape(t,c,cuts(x-rx,y-ry,x+rx,y+ry,16,hi,0,120,9,int(y)+1),W)

def owl():
    o='<g>'
    o+=C(512,500,452,'#eab243',0)+rays(512,500,380,440,'#fbdc8c',40)
    b='M210 150Q330 170 400 236Q512 200 624 236Q694 170 814 150Q800 270 812 380Q900 560 870 800L890 1064H134L154 800Q124 560 212 380Q224 270 210 150Z'
    o+=shape(b,'#8a5229',cuts(170,560,330,1040,26,'#4d2914',80,130,13,3)+cuts(700,560,860,1040,26,'#4d2914',100,130,13,4)+cuts(230,170,800,330,20,'#c07a3c',60,80,10,6),W+4)
    o+=shape('M310 1064Q290 700 512 630Q734 700 714 1064Z','#efcf8c',''.join(g(512+(i-(1.5 if j%2 else 2))*92,725+j*70,66,18,90,'#a8632c') for j in range(5) for i in range(5)),W-4)
    for x in(352,672): o+=shape(hexp(x,440,176,1,False),'#f8ebca',rays(x,440,120,150,'#d9ab5c',22),W)+C(x,440,86,'#331b10',0)+C(x+26,410,26,'#fff6e8',0)
    o+=shape('M512 470L578 556L512 672L446 556Z','#d2603a',cuts(460,480,512,650,5,'#ee9468',90,80,9,2),W-4)+'</g>'
    return o

def wings():
    return ''.join(shape(f'M{512+q*330} 560Q{512+q*238} 640 {512+q*226} 800Q{512+q*228} 868 {512+q*284} 850Q{512+q*316} 884 {512+q*350} 850Q{512+q*396} 874 {512+q*412} 820Q{512+q*424} 660 {512+q*330} 560Z','#6d3d1b',cuts(512+q*320-95,600,512+q*320+95,860,18,'#a8632c',90,120,11,5),18) for q in(-1,1))

# Uneven edges, and the grain of the paper.
FILTERS = '<defs><filter id="r" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".022" numOctaves="3" seed="3"/><feDisplacementMap in="SourceGraphic" scale="15" xChannelSelector="R" yChannelSelector="G"/></filter><filter id="n" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".75" numOctaves="2" seed="8"/><feColorMatrix values="0 0 0 0 .2 0 0 0 0 .1 0 0 0 0 .05 0 0 0 -2.6 1.45"/></filter></defs>'
