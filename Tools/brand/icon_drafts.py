"""Round two: icons with material and light, as SVG. Each function returns the inner SVG of a 1024 square."""
import math, os, subprocess, sys, glob
from PIL import Image, ImageDraw
HERE=os.path.dirname(os.path.abspath(__file__)); OUT=HERE+'/icons'
def hexpts(cx,cy,r,rot=90):
    return [(cx+r*math.cos(math.radians(rot+60*i)), cy-r*math.sin(math.radians(rot+60*i))) for i in range(6)]
def P(pts): return ' '.join(f'{x:.1f},{y:.1f}' for x,y in pts)
DEFS='''<defs>
<linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFF3C4"/><stop offset=".22" stop-color="#EBC869"/><stop offset=".5" stop-color="#C9983A"/><stop offset=".78" stop-color="#9A6A1F"/><stop offset="1" stop-color="#E6C272"/></linearGradient>
<linearGradient id="goldv" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FBE9AE"/><stop offset=".5" stop-color="#D2A248"/><stop offset="1" stop-color="#8F611B"/></linearGradient>
<linearGradient id="goldh" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#A87524"/><stop offset=".5" stop-color="#F4DB8E"/><stop offset="1" stop-color="#B07C28"/></linearGradient>
<radialGradient id="navy" cx=".5" cy=".36" r=".85"><stop offset="0" stop-color="#17426E"/><stop offset=".55" stop-color="#082545"/><stop offset="1" stop-color="#03101F"/></radialGradient>
<radialGradient id="green" cx=".5" cy=".36" r=".85"><stop offset="0" stop-color="#1F5E48"/><stop offset=".55" stop-color="#0D3A2B"/><stop offset="1" stop-color="#051A13"/></radialGradient>
<radialGradient id="wine" cx=".5" cy=".36" r=".85"><stop offset="0" stop-color="#7A1F2E"/><stop offset=".55" stop-color="#4A0F1B"/><stop offset="1" stop-color="#22060C"/></radialGradient>
<radialGradient id="ink" cx=".5" cy=".36" r=".85"><stop offset="0" stop-color="#2B2622"/><stop offset=".6" stop-color="#15110F"/><stop offset="1" stop-color="#080605"/></radialGradient>
<linearGradient id="walnut" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#5A3A26"/><stop offset=".5" stop-color="#3C2417"/><stop offset="1" stop-color="#24140C"/></linearGradient>
<linearGradient id="pearl" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFDF6"/><stop offset=".3" stop-color="#F3E6EC"/><stop offset=".55" stop-color="#DDEFEA"/><stop offset=".8" stop-color="#F7EBD3"/><stop offset="1" stop-color="#E4DCEB"/></linearGradient>
<linearGradient id="ebony" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2A2A30"/><stop offset="1" stop-color="#0B0B0E"/></linearGradient>
<filter id="grain" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.006 0.22" numOctaves="3" seed="7"/><feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .55 -.12"/></filter>
<filter id="paper" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .10 0"/></filter>
<filter id="lift" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity=".45"/></filter>
<filter id="soft" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="5" stdDeviation="6" flood-color="#000" flood-opacity=".4"/></filter>
<filter id="inset" x="-10%" y="-10%" width="120%" height="120%"><feOffset dx="0" dy="6"/><feGaussianBlur stdDeviation="7" result="b"/><feComposite operator="out" in="SourceGraphic" in2="b" result="i"/><feColorMatrix in="i" values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .6 0"/><feBlend in2="SourceGraphic" mode="normal"/></filter>
</defs>'''
def bg(g, texture=True):
    s=f'<rect width="1024" height="1024" fill="url(#{g})"/>'
    if texture: s+='<rect width="1024" height="1024" filter="url(#paper)" opacity=".5"/>'
    return s

def leaf(x,y,ang,L,W):
    return f'<path transform="translate({x:.1f},{y:.1f}) rotate({ang:.1f})" d="M0,0 Q{L*0.45:.1f},{-W:.1f} {L:.1f},0 Q{L*0.45:.1f},{W:.1f} 0,0Z"/>'
def wreath(cx,cy,R,n=9,L=128,W=36,a0=248,a1=112):
    """Two laurel branches from the bottom up to an open top."""
    out=[]
    for side in (1,-1):
        g=[]
        for i in range(n):
            t=i/(n-1); th=math.radians(a0+(a1-a0)*t)
            x=R*math.cos(th); y=-R*math.sin(th)
            dx,dy=math.sin(th),math.cos(th)            # direction of travel, upwards along the left branch
            base=math.degrees(math.atan2(dy,dx))
            k=1-0.34*t                                  # leaves get smaller towards the tip
            g.append(leaf(x,y,base-30,L*k,W*k)); g.append(leaf(x,y,base+24,L*k*0.9,W*k*0.95))
        g.append(leaf(R*math.cos(math.radians(a1-4)),-R*math.sin(math.radians(a1-4)),math.degrees(math.atan2(math.cos(math.radians(a1)),math.sin(math.radians(a1)))),L*0.7,W*0.7))
        out.append(f'<g transform="translate({cx},{cy}) scale({side},1)">{"".join(g)}</g>')
    return ''.join(out)

def gem(cx,cy,R,tones,table=0.52,light=(-0.5,-0.8)):
    """A hexagon cut like a stone, seen from above: a table and twelve facets lit from the upper left."""
    V=hexpts(cx,cy,R); Tb=hexpts(cx,cy,R*table,rot=60)
    lo,mid,hi=tones
    def shade(pts):
        mx=sum(p[0] for p in pts)/len(pts)-cx; my=sum(p[1] for p in pts)/len(pts)-cy
        n=math.hypot(mx,my) or 1; d=(mx*light[0]+my*light[1])/n   # -1..1, 1 = facing the light
        return d
    def mix(a,b,t):
        a=[int(a[i:i+2],16) for i in (1,3,5)]; b=[int(b[i:i+2],16) for i in (1,3,5)]
        return '#%02X%02X%02X'%tuple(round(a[i]+(b[i]-a[i])*t) for i in range(3))
    def tone(d, bias=0):
        d=max(-1,min(1,d+bias))
        return mix(mid,hi,d) if d>=0 else mix(mid,lo,-d)
    s=''
    for i in range(6):
        a,b=V[i],V[(i+1)%6]; t0=Tb[i]; t1=Tb[(i-1)%6]
        # which table vertex lies between V[i] and V[i+1]? rot=60 puts Tb[k] at 60+60k; V at 90+60k: Tb[i+1] is between V[i] and V[i+1]
        tm=Tb[(i+1)%6]; tprev=Tb[i]
        s+=f'<polygon points="{P([a,b,tm])}" fill="{tone(shade([a,b,tm]),-0.15)}"/>'
        s+=f'<polygon points="{P([a,tprev,tm])}" fill="{tone(shade([a,tprev,tm]),0.2)}"/>'
    s+=f'<polygon points="{P(Tb)}" fill="{mix(mid,hi,0.35)}"/>'
    s+=f'<polygon points="{P([Tb[2],Tb[3],Tb[4],((Tb[4][0]+Tb[1][0])/2,(Tb[4][1]+Tb[1][1])/2)])}" fill="#FFFFFF" opacity=".16"/>'
    for i in range(6):
        s+=f'<line x1="{V[i][0]:.1f}" y1="{V[i][1]:.1f}" x2="{Tb[i][0]:.1f}" y2="{Tb[i][1]:.1f}" stroke="#FFFFFF" stroke-opacity=".18" stroke-width="2"/>'
    return s

def icon_laurel(ground='navy'):
    hx=hexpts(512,520,178)
    return bg(ground)+f'''<g filter="url(#lift)"><g fill="url(#gold)">{wreath(512,520,340)}</g></g>
<g filter="url(#lift)"><polygon points="{P(hx)}" fill="url(#gold)"/></g>
<polygon points="{P(hexpts(512,520,140))}" fill="none" stroke="#7A5216" stroke-opacity=".55" stroke-width="6"/>
<polygon points="{P(hexpts(512,520,178))}" fill="none" stroke="#FFF6D2" stroke-opacity=".7" stroke-width="3"/>'''
def icon_laurel_green(): return icon_laurel('green')
def icon_laurel_gem():
    return bg('ink')+f'''<g filter="url(#lift)"><g fill="url(#gold)">{wreath(512,520,340)}</g></g>
<g filter="url(#lift)"><polygon points="{P(hexpts(512,520,196))}" fill="url(#gold)"/></g>{gem(512,520,176,('#06402B','#12855A','#8FE8BF'))}'''
def icon_inlay():
    cx,cy,R=512,512,300; V=hexpts(cx,cy,R); c=(cx,cy)
    top=[c,V[5],V[0],V[1]]; left=[c,V[1],V[2],V[3]]; right=[c,V[3],V[4],V[5]]
    return f'''<rect width="1024" height="1024" fill="url(#walnut)"/><rect width="1024" height="1024" filter="url(#grain)"/>
<polygon points="{P(hexpts(cx,cy,392))}" fill="none" stroke="url(#gold)" stroke-width="9"/>
<polygon points="{P(hexpts(cx,cy,372))}" fill="none" stroke="url(#gold)" stroke-width="3" opacity=".8"/>
<g filter="url(#soft)"><polygon points="{P(V)}" fill="#1a0f08"/></g>
<polygon points="{P(top)}" fill="url(#pearl)"/><polygon points="{P(left)}" fill="url(#goldv)"/><polygon points="{P(right)}" fill="url(#ebony)"/>
<g fill="none" stroke="url(#goldh)" stroke-width="7" stroke-linejoin="round"><polygon points="{P(V)}"/><path d="M{cx},{cy} L{V[1][0]:.1f},{V[1][1]:.1f} M{cx},{cy} L{V[3][0]:.1f},{V[3][1]:.1f} M{cx},{cy} L{V[5][0]:.1f},{V[5][1]:.1f}"/></g>'''
def icon_jewel(ground='navy',tones=('#06402B','#12855A','#8FE8BF')):
    return bg(ground)+f'''<g filter="url(#lift)"><polygon points="{P(hexpts(512,512,352))}" fill="url(#gold)"/></g>
<polygon points="{P(hexpts(512,512,352))}" fill="none" stroke="#FFF6D2" stroke-opacity=".8" stroke-width="3"/>
{gem(512,512,318,tones)}'''
def icon_jewel_gold(): return icon_jewel('green',('#7A4E12','#D2A248','#FFF3C4'))
def icon_topo(ground='navy'):
    s=bg(ground); n=4
    for i in range(n):
        r=384-84*i; cy=512-i*14
        if i<n-1: s+=f'<g filter="url(#soft)"><polygon points="{P(hexpts(512,cy,r))}" fill="none" stroke="url(#gold)" stroke-width="{22-4*i}" stroke-linejoin="round"/></g>'
        else: s+=f'<g filter="url(#lift)"><polygon points="{P(hexpts(512,cy,r))}" fill="url(#gold)"/></g>'
    return s
def icon_jewel_sapphire(): return icon_jewel('ink',('#0A2A66','#2360C4','#A9CCFF'))
def icon_jewel_wine(): return icon_jewel('wine',('#06402B','#12855A','#8FE8BF'))
def icon_jewel_cream():
    return '<rect width="1024" height="1024" fill="#F4EDE0"/><rect width="1024" height="1024" filter="url(#paper)" opacity=".6"/>'+f'<g filter="url(#lift)"><polygon points="{P(hexpts(512,512,352))}" fill="url(#gold)"/></g>'+gem(512,512,318,('#06402B','#12855A','#8FE8BF'))
def icon_monogram_p_navy(): return icon_monogram('P','navy')
def icon_monogram_p_green(): return icon_monogram('P','green')
def icon_monogram(letter='P',ground='wine'):
    return bg(ground)+f'''<g filter="url(#soft)"><polygon points="{P(hexpts(512,512,400))}" fill="none" stroke="url(#gold)" stroke-width="14" stroke-linejoin="round"/>
<polygon points="{P(hexpts(512,512,366))}" fill="none" stroke="url(#gold)" stroke-width="4"/></g>
<text x="512" y="660" text-anchor="middle" font-family="'Cinzel', 'Trajan Pro', serif" font-weight="600" font-size="430" fill="url(#gold)" filter="url(#soft)">{letter}</text>'''
ICONS=dict(jewel_sapphire=icon_jewel_sapphire,jewel_wine=icon_jewel_wine,jewel_cream=icon_jewel_cream,monogram_p_navy=icon_monogram_p_navy,monogram_p_green=icon_monogram_p_green,laurel=icon_laurel,laurel_green=icon_laurel_green,laurel_gem=icon_laurel_gem,inlay=icon_inlay,jewel=icon_jewel,jewel_gold=icon_jewel_gold,topo=icon_topo,monogram=icon_monogram)

def crown_path(cx,cy,w,h):
    l,r,t,b=cx-w/2,cx+w/2,cy-h/2,cy+h/2
    return f'M{l:.0f},{b:.0f} L{l:.0f},{t+h*0.2:.0f} L{cx-w*0.25:.0f},{cy+h*0.1:.0f} L{cx:.0f},{t:.0f} L{cx+w*0.25:.0f},{cy+h*0.1:.0f} L{r:.0f},{t+h*0.2:.0f} L{r:.0f},{b:.0f} Z'
def icon_coin(ground='ink', emblem='rings'):
    cx,cy=512,512; s=bg(ground)
    s+=f'<g filter="url(#lift)"><circle cx="{cx}" cy="{cy}" r="392" fill="url(#gold)"/></g>'
    s+=f'<circle cx="{cx}" cy="{cy}" r="392" fill="none" stroke="#FFF6D2" stroke-opacity=".75" stroke-width="4"/>'
    s+=f'<circle cx="{cx}" cy="{cy}" r="372" fill="none" stroke="#7A5216" stroke-opacity=".5" stroke-width="4"/>'
    for i in range(54):
        a=math.radians(i*360/54); x=cx+346*math.cos(a); y=cy+346*math.sin(a)
        s+=f'<circle cx="{x+1.5:.1f}" cy="{y+2.5:.1f}" r="10" fill="#6B4510" opacity=".55"/><circle cx="{x:.1f}" cy="{y:.1f}" r="9.5" fill="url(#goldv)"/>'
    s+=f'<circle cx="{cx}" cy="{cy}" r="318" fill="url(#goldv)"/><circle cx="{cx}" cy="{cy}" r="318" fill="none" stroke="#6B4510" stroke-opacity=".55" stroke-width="5"/>'
    H=hexpts(cx,cy,226)
    s+=f'<polygon points="{P([(x+5,y+8) for x,y in H])}" fill="#5E3C0C" opacity=".55"/><polygon points="{P([(x-4,y-5) for x,y in H])}" fill="#FFF6D2" opacity=".8"/><polygon points="{P(H)}" fill="url(#gold)"/>'
    if emblem=='rings':
        for r,w in ((170,9),(118,8)): s+=f'<polygon points="{P([(x+2,y+3) for x,y in hexpts(cx,cy,r)])}" fill="none" stroke="#FFF3C4" stroke-opacity=".7" stroke-width="{w}" stroke-linejoin="round"/><polygon points="{P(hexpts(cx,cy,r))}" fill="none" stroke="#7A5216" stroke-width="{w}" stroke-linejoin="round"/>'
        s+=f'<polygon points="{P(hexpts(cx,cy,62))}" fill="#7A5216"/>'
    else:
        d=crown_path(cx,cy+6,236,150)
        s+=f'<path d="{d}" transform="translate(3,4)" fill="none" stroke="#FFF3C4" stroke-opacity=".75" stroke-width="16" stroke-linejoin="round"/><path d="{d}" fill="none" stroke="#7A5216" stroke-width="16" stroke-linejoin="round"/>'
    return s
def icon_coin_crown(): return icon_coin('ink','crown')
def icon_coin_green(): return icon_coin('green','rings')
def icon_coin_navy(): return icon_coin('navy','crown')
def icon_sedef():
    cx,cy=512,512; O=hexpts(cx,cy,372); I=hexpts(cx,cy,150)
    s='<rect width="1024" height="1024" fill="url(#walnut)"/><rect width="1024" height="1024" filter="url(#grain)"/>'
    s+=f'<g filter="url(#soft)"><polygon points="{P(hexpts(cx,cy,392))}" fill="url(#gold)"/></g>'
    tints=['#FFFFFF','#F6DDE8','#D9F0EA','#FFF3D6','#E3DBF2','#DFF1F7']
    for i in range(6):
        q=[O[i],O[(i+1)%6],I[(i+1)%6],I[i]]
        s+=f'<polygon points="{P(q)}" fill="url(#pearl)"/><polygon points="{P(q)}" fill="{tints[i]}" opacity=".5"/>'
    s+='<g fill="none" stroke="url(#goldh)" stroke-width="7" stroke-linejoin="round">'
    for i in range(6): s+=f'<line x1="{O[i][0]:.1f}" y1="{O[i][1]:.1f}" x2="{I[i][0]:.1f}" y2="{I[i][1]:.1f}"/>'
    s+=f'<polygon points="{P(O)}"/></g>'
    s+=f'<polygon points="{P(hexpts(cx,cy,158))}" fill="url(#gold)"/><polygon points="{P(hexpts(cx,cy,140))}" fill="url(#ebony)"/>'
    s+=f'<polygon points="{P(hexpts(cx,cy,140))}" fill="none" stroke="#000" stroke-opacity=".5" stroke-width="3"/>'
    return s
ICONS.update(coin=icon_coin,coin_crown=icon_coin_crown,coin_green=icon_coin_green,coin_navy=icon_coin_navy,sedef=icon_sedef)

def render(names):
    shell=glob.glob(os.path.expanduser('~/Library/Caches/ms-playwright/chromium_headless_shell-*/**/chrome-headless-shell'),recursive=True)[0]
    for n in names:
        svg=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{DEFS}{ICONS[n]()}</svg>'
        open(f'{OUT}/{n}.svg','w').write(svg)
        open(f'{OUT}/{n}.html','w').write(f'<!doctype html><html><head><meta charset="utf-8"><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Cinzel:wght@500;600;700&display=swap"><style>html,body{{margin:0;background:#000}}svg{{display:block}}</style></head><body>{svg}</body></html>')
        subprocess.run([shell,'--disable-gpu','--hide-scrollbars','--force-device-scale-factor=1','--window-size=1024,1024','--virtual-time-budget=6000',f'--screenshot={OUT}/{n}.png',f'file://{OUT}/{n}.html'],capture_output=True)
def masked(im,n,bgc):
    im=im.convert('RGB').resize((n,n),Image.LANCZOS); m=Image.new('L',(n*4,n*4),0)
    ImageDraw.Draw(m).rounded_rectangle([0,0,n*4-1,n*4-1],radius=int(n*4*0.2237),fill=255)
    out=Image.new('RGB',(n,n),bgc); out.paste(im,(0,0),m.resize((n,n),Image.LANCZOS)); return out
def sheet(names,path,big=360):
    bgc='#E9E2D6'; W=len(names)*(big+40)+40
    s=Image.new('RGB',(W,big+200),bgc)
    for i,n in enumerate(names):
        im=Image.open(f'{OUT}/{n}.png'); x=40+i*(big+40)
        s.paste(masked(im,big,bgc),(x,30)); s.paste(masked(im,120,bgc),(x,big+50)); s.paste(masked(im,60,bgc),(x+140,big+80)); s.paste(masked(im,40,bgc),(x+220,big+90))
    s.save(path)
if __name__=='__main__':
    names=sys.argv[2:] or list(ICONS); render(names); sheet(names,sys.argv[1]); print('ok',names)
