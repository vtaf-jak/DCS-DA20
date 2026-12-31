#!/usr/bin/env python3
"""Draws a display page of the DA20 the way DCS does (tree order, controllers, letters from their atlas), to look at it without the game:
    page_render.py <PFD|MFD|GNS430|GTX330|SL40> <parameters.json> <picture.png> [width]
    page_render.py sheet <page> <folder with parameter files> <picture.png> [columns] [width]
    page_render.py panel <parameters.json> <picture.png> [same]       PFD, MFD and GNS 430 side by side with the one stencil buffer they share in DCS
                                                                      (same: as if they all used the same clipping levels)
The parameter files come from the test benches (g500_test.lua and instr_test.lua: picture folder); page_elements.lua reads the page."""
import glob, json, math, os, subprocess, sys, tempfile
import cairocffi as cairo
import numpy as np
from PIL import Image
HERE=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.dirname(HERE)
_E={}
def elements(page):
    if page not in _E:
        with tempfile.TemporaryDirectory() as d:
            out=os.path.join(d,"e.json")
            subprocess.run(["lua5.1",os.path.join(HERE,"page_elements.lua"),ROOT+"/mod/DA20-C1",page,out],check=True)
            _E[page]=json.load(open(out))
    return _E[page]
def g(v): return (max(0,min(255,v))/255)**(1/2.2)
_A={}
def atlas(n):
    if n not in _A:
        im=Image.open(ROOT+"/blender/textures/%s.png"%n).convert("RGBA"); a=np.asarray(im).astype(np.float32)
        p=a.copy(); p[...,:3]*=a[...,3:]/255
        b=np.ascontiguousarray(p[...,[2,1,0,3]].astype(np.uint8))
        _A[n]=(cairo.ImageSurface(cairo.FORMAT_ARGB32,im.width,im.height,data=bytearray(b.tobytes()),stride=im.width*4),a)
    return _A[n]
def render(page,params,out,W=700,shared=None):
    """shared = (surface, x, y of the display's top left corner, areas by clipping level): draws into a common picture"""
    d=elements(page); els=d["elements"]; mats=d["materials"]; fonts=d["fonts"]; hw=d["half_w"]; A=d["aspect"]; BASE=d["clip_base"]
    H=int(round(W*A))
    if shared:
        surf,X,Y,areas=shared; c=cairo.Context(surf)
        for r in areas.setdefault(d["level"],[]): c.rectangle(*r)
        c.rectangle(X,Y,W,H); areas[d["level"]].append((X,Y,W,H)); c.clip(); c.translate(X,Y)
        c.set_source_rgb(0,0,0); c.rectangle(0,0,W,H); c.fill()
    else:
        surf=cairo.ImageSurface(cairo.FORMAT_ARGB32,W,H); c=cairo.Context(surf); c.set_source_rgb(0,0,0); c.paint()
    c.translate(W/2,H/2); c.scale(W/2,-W/2)
    if not shared: c.rectangle(-1,-A,2,2*A); c.clip()
    kids={}; roots=[]
    for e in els: (kids.setdefault(e["parent_element"],[]) if e.get("parent_element") else roots).append(e)
    def val(e,i):
        ps=e.get("element_params") or []
        v=params.get(ps[i],0) if i<len(ps) and ps[i] else 0
        return v
    def num(v): return v if isinstance(v,(int,float)) else 0
    count=[0,0]
    stencil=[None]
    def walk(e,M):
        x,y=(e.get("init_pos") or [0,0])[:2]; r=(e.get("init_rot") or [0])[0]
        dx=dy=ang=0.0
        for q in e.get("controllers") or []:
            k=q[0]; v=val(e,int(q[1]))
            if k=="parameter_in_range":
                if not isinstance(v,(int,float)) or not(q[2]<=v<=q[3]): return
            elif k=="move_left_right_using_parameter": dx+=num(v)*q[2]/hw
            elif k=="move_up_down_using_parameter": dy+=num(v)*q[2]/hw
            elif k=="rotate_using_parameter": ang+=num(v)*q[2]
        m=cairo.Matrix(); m.translate(x,y); m.rotate(math.radians(r)); m.translate(dx,dy); m.rotate(ang)
        M=m.multiply(M)
        k=e["kind"]; mat=e.get("material")
        rel=e.get("h_clip_relation",1); lev=e.get("level",BASE+1)-BASE
        if mat=="G500_MASK":
            if rel==4: stencil[0]=[M.transform_point(*q[:2]) for q in e["vertices"]]
            elif rel==6: stencil[0]=None
            for q in kids.get(e["name"],[]): walk(q,M)
            return
        cl=False
        if k in("ceMeshPoly","ceStringPoly") and lev==2:
            c.save(); cl=True
            if stencil[0]:
                p=stencil[0]; c.move_to(*p[0]); [c.line_to(*q) for q in p[1:]]; c.close_path(); c.clip()
            else: c.rectangle(0,0,0,0); c.clip()
        if k=="ceMeshPoly" and mat!="G500_MASK":
            col=mats.get(mat)
            c.save(); c.transform(M); c.set_source_rgba(g(col[0]),g(col[1]),g(col[2]),col[3]/255)
            v=e["vertices"]; idx=e["indices"]
            for i in range(0,len(idx),3):
                a,b,q=v[idx[i]],v[idx[i+1]],v[idx[i+2]]
                s=(b[0]-a[0])*(q[1]-a[1])-(b[1]-a[1])*(q[0]-a[0])
                if s<0: b,q=q,b
                c.move_to(*a[:2]); c.line_to(*b[:2]); c.line_to(*q[:2]); c.close_path()
            c.fill(); c.restore(); count[0]+=1
        elif k=="ceStringPoly":
            if e.get("formats"):
                t=params.get(e["element_params"][0],"")
                if not isinstance(t,str): t=""
            else: t=str(e.get("value") or "")
            t=t.replace("`","")
            if t.strip():
                f=fonts[mat]; h=e["stringdefs"][0]/hw; adv=e["stringdefs"][1]/hw
                w=adv*len(t); al=e.get("alignment","CenterCenter")
                ox=0 if al.startswith("Left") else (-w if al.startswith("Right") else -w/2)
                s_,a_=atlas(f["atlas"]); cols,rows,cw,ch=f["cols"],f["rows"],f["cw"],f["ch"]
                pos=f["pos"]; col=f["rgba"]
                c.save(); c.transform(M); c.scale(1,-1)
                if f["atlas"]=="da20_cells":
                    i=0
                    while i<len(t):
                        j=i
                        while j<len(t) and t[j]==t[i]: j+=1
                        n=pos.get(str(ord(t[i])))
                        if n is not None and t[i]!=" ":
                            p=a_[(n//cols)*ch+ch//2,(n%cols)*cw+cw//2]
                            c.set_source_rgb(*(p[:3]/255)); c.rectangle(ox+i*adv,-h/2,(j-i)*adv,h); c.fill()
                        elif t[i]!=" ": print("no cell",repr(t[i]))
                        i=j
                elif f["atlas"] in("da20_line","da20_blockfont"):
                    c.set_source_rgba(g(col[0]),g(col[1]),g(col[2]),col[3]/255)
                    x0=None
                    for i,q in enumerate(t):
                        n=pos.get(str(ord(q))); 
                        if n is None: continue
                        al_=a_[(n//cols)*ch+ch//2,(n%cols)*cw:(n%cols)*cw+cw,3]>127
                        if al_.any(): p=np.flatnonzero(al_); c.rectangle(ox+(i+p[0]/cw)*adv,-h/2,(p[-1]+1-p[0])/cw*adv,h)
                    c.fill()
                else:
                    for i,q in enumerate(t):
                        if q==" ": continue
                        n=pos.get(str(ord(q)))
                        if n is None: print("no letter",repr(q),e["name"]); continue
                        c.save(); c.rectangle(ox+i*adv,-h/2,adv,h); c.clip(); c.translate(ox+i*adv,-h/2); c.scale(adv/cw,h/ch)
                        pat=cairo.SurfacePattern(s_); mm=cairo.Matrix(); mm.translate((n%cols)*cw,(n//cols)*ch); pat.set_matrix(mm); pat.set_filter(cairo.FILTER_BEST if h*W/2<ch*0.7 else cairo.FILTER_BILINEAR)
                        if f["atlas"]=="da20_mapsym": c.set_source(pat); c.paint()
                        else: c.set_source_rgba(g(col[0]),g(col[1]),g(col[2]),col[3]/255); c.mask(pat)
                        c.restore()
                c.restore(); count[1]+=1
        if cl: c.restore()
        for q in kids.get(e["name"],[]): walk(q,M)
    base=cairo.Matrix()
    for e in roots: walk(e,base)
    if shared: return None,count
    surf.flush()
    a=np.frombuffer(surf.get_data(),np.uint8).reshape(H,surf.get_stride()//4,4)[:,:W,[2,1,0]]
    im=Image.fromarray(a.copy())
    if out: im.save(out)
    return im,count
if __name__=="__main__":
    if sys.argv[1]=="sheet":
        page,folder,out=sys.argv[2:5]; cols=int(sys.argv[5]) if len(sys.argv)>5 else 4; W=int(sys.argv[6]) if len(sys.argv)>6 else 480
        ims=[render(page,json.load(open(f)),None,W)[0] for f in sorted(glob.glob(folder+"/*.json"))]
        w,h=ims[0].size; o=Image.new("RGB",(cols*(w+6),-(-len(ims)//cols)*(h+6)),(90,90,90))
        for i,im in enumerate(ims): o.paste(im,((i%cols)*(w+6),(i//cols)*(h+6)))
        o.save(out)
    elif sys.argv[1]=="panel":
        prm=json.load(open(sys.argv[2])); S=560; areas={}
        surf=cairo.ImageSurface(cairo.FORMAT_ARGB32,1940,800); c=cairo.Context(surf); c.set_source_rgb(.45,.42,.38); c.paint()
        for p,x,y,w in (("PFD",20,25,S),("MFD",S+80,25,S),("GNS430",1240,240,680)):
            d=elements(p); d["level"]=1 if len(sys.argv)>4 else d["clip_base"]+1
            render(p,prm,None,w,(surf,x,y,areas))
        surf.flush(); a=np.frombuffer(surf.get_data(),np.uint8).reshape(800,surf.get_stride()//4,4)[:,:1940,[2,1,0]]
        Image.fromarray(a.copy()).save(sys.argv[3])
    else: render(sys.argv[1],json.load(open(sys.argv[2])),sys.argv[3],int(sys.argv[4]) if len(sys.argv)>4 else 700)
