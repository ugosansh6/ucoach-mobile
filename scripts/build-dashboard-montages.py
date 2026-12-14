#!/usr/bin/env python3
"""Build White V7 and Dark V7: full-frame portrait and selected landscape shots."""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

# White V6: keep V6 portrait framing; reduce landscape background blur.
# id, original basename, start, source duration, speed, mode, width in source heights, x/y anchor.
WHITE = [
    ('24','woman salle sport.mp4',1.8,5,1,'cover',0,0.43,0.48),
    ('07','fond blanc home man.mp4',.6,5,1,'wide',1.4,0.1,0.46),
    ('05','8456978-hd_1920_1080_25fps.mp4',0,5,1,'legacy',0,0.5,0.5),
    ('23','studio fond blanc.mp4',.1,3.8,1,'cover',0,0.74,0.5),
    ('10','fond blanc homme haltere.mp4',.2,4.5,1,'tracked-cover',0,0.33,0.5),
    ('22','studio fond blanc 2.mp4',.2,4.5,1,'cover',0,0.53,0.5),
    ('08','fond blanc home moman sans tete.mp4',12.4,4.5,1,'portrait-cover',0,0.5,0.60),
    ('01','4861137-uhd_3840_2160_25fps.mp4',0,5,1,'legacy',0,0.5,0.5),
    ('11','fond blanc maison homme.mp4',.6,5,1,'wide',1.48,0.93,0.42),
    ('09','fond blanc home women.mp4',6.6,5,1,'portrait-cover',0,0.5,0.75),
    ('21','outdoor fond blanc.mp4',6.6,6,1,'portrait-cover',0,0.5,0.20),
]
# Dark V6: keep V6 portrait framing; reduce landscape background blur.
# Same framing contract as White.
DARK = [
    ('15','fond noir flou haltere.mp4',2,3,.60,'cover',0,0.3,0.5),
    ('14','fond noir barre traction.mp4',2.5,2.5,1,'cover',0,0.53,0.5),
    ('19','gym femme fond noir.mp4',2,4.5,1,'portrait-cover',0,0.5,0.0),
    ('18','fond noir woman salle sport.mp4',1,4.5,1,'cover',0,0.24,0.5),
    ('20','haltere fond noir.mp4',4,5,1,'tracked-cover',0,0.55,0.5),
    ('04','7691064-uhd_4096_2160_25fps.mp4',1,4.5,1,'wide',1.43,0.48,0.42),
    ('03','6389834-uhd_3840_2160_25fps.mp4',0,5,1,'legacy',0,0.5,0.5),
    ('05','8456978-hd_1920_1080_25fps.mp4',0,5,1,'legacy',0,0.5,0.5),
    ('01','4861137-uhd_3840_2160_25fps.mp4',0,5,1,'legacy',0,0.5,0.5),
    ('06','assaut byke fond noir.mp4',5,5,1,'cover',0,0.56,0.5),
    ('17','fond noir salle sport.mp4',4,4,.80,'portrait-cover',0,0.5,0.0),
]
FPS = 24
MAX_BYTES = 24 * 1024 * 1024
ROOT = Path(__file__).resolve().parents[1]

def run(args):
    subprocess.run([str(x) for x in args],check=True)

def probe(path):
    return json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(path)]))

def even(x):
    return max(2,round(x/2)*2)

def pos(x,n):
    return max(0,min(n,round(x/2)*2))

def mask(path,fw,fh,edges):
    # Static grayscale alpha mask; smoothstep feather, only on exposed edges.
    l,r,t,b=edges
    def wt(x,n,k,j):
        u=min(1.,x/k if k else 1.,(n-1-x)/j if j else 1.)
        return u*u*(3-2*u)
    xs=[wt(x,fw,l,r) for x in range(fw)]
    ys=[wt(y,fh,t,b) for y in range(fh)]
    path.write_bytes(f'P5\n{fw} {fh}\n255\n'.encode()+b''.join(bytes(round(255*x*y) for x in xs) for y in ys))

# Hand-keyed horizontal framing, in output seconds. Smoothstep avoids abrupt pans.
TRACKS = {
    '10': [(0,0.33), (1.5,0.24), (2.5,0.35), (3.25,0.25), (4.5,0.25)],
    '20': [(0,0.55), (1.5,0.58), (2.2,0.72), (2.75,0.78), (3.4,0.7), (4.1,0.65), (5,0.7)],
}

def tracking_anchor(points):
    expr=str(points[-1][1])
    for (t0,a),(t1,b) in reversed(list(zip(points,points[1:]))):
        u=f'clip((t-{t0})/{t1-t0},0,1)'
        expr=f'if(lt(t,{t1}),{a}+({b-a})*({u})*({u})*(3-2*({u})),{expr})'
    return expr

def graph(shot,w,h,iw,ih,mp):
    tag,_,_,_,speed,mode,span,ax,ay=shot
    pre=f'[0:v]setpts=(PTS-STARTPTS)/{speed},fps={FPS},setsar=1'
    end=',setsar=1,format=yuv420p[out]'
    if mode=='portrait-cover' and ih<=iw:
        raise RuntimeError(f'Portrait source expected for shot {tag}')
    if mode=='tracked-cover':
        if ih>=iw:
            raise RuntimeError(f'Landscape source expected for tracked shot {tag}')
        x=tracking_anchor(TRACKS[tag])
        return pre+f",scale={w}:{h}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={w}:{h}:x='(iw-ow)*({x})':y=(ih-oh)*{ay}"+end,False
    if mode in ('cover','legacy','portrait-cover'):
        # Fill the entire 4:5 frame, preserving source proportions and per-shot focal point.
        return pre+f',scale={w}:{h}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={w}:{h}:(iw-ow)*{ax}:(ih-oh)*{ay}'+end,False
    cw=min(iw,even(ih*span)) if span else iw
    cx=pos((iw-cw)*ax,iw-cw)
    ch=ih;cy=0
    if tag=='22' and mode=='studio':
        ch=even(ih*.82);cy=ih-ch
    fw=min(w,even(h*cw/ch));fh=min(h,even(fw*ch/cw))
    x=pos((w-fw)*.76,w-fw);y=pos((h-fh)*ay,h-fh)
    ex=even(fw*.16);ey=even(fh*(.15 if mode=='studio' else .19))
    mask(mp,fw,fh,(ex if x>0 else 0,ex if x+fw<w else 0,ey if y>0 else 0,(even(fh*.07) if mode=='studio' else ey) if y+fh<h else 0))
    sw,sh=even(w/5),even(h/5)
    if mode=='studio':
        # Use the empty left studio wall, not the clothing or the athlete.
        bg=f'[bg]crop=trunc(iw*.08/2)*2:ih:0:0,scale={sw}:{sh},gblur=sigma=12,scale={w}:{h}[back]'
    else:
        bg=f'[bg]scale={sw}:{sh}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={sw}:{sh},gblur=sigma=22,scale={w}:{h}[back]'
    fg=f'[fg]crop={cw}:{ch}:{cx}:{cy},scale={fw}:{fh},format=yuv420p[sharp]'
    return pre+',split=2[bg][fg];'+bg+';'+fg+f';[1:v]format=gray[mask];[sharp][mask]alphamerge[front];[back][front]overlay={x}:{y}:shortest=1'+end,True

def render(shots,output,width,master=False,preview_dir=None):
    w=width; h=even(w*5/4)
    with tempfile.TemporaryDirectory(prefix='ugerod-dashboard-') as td:
        tmp=Path(td); clips=[]
        for i,shot in enumerate(shots):
            tag,name,start,length,speed,*_=shot
            source=(preview_dir/f'{tag}.mp4' if preview_dir else ROOT/'assets'/'branding'/name)
            info=probe(source)
            stream=next(s for s in info['streams'] if s['codec_type']=='video')
            if not preview_dir and max(stream['width'],stream['height'])<1000:
                raise RuntimeError(f'Original source required: {source}')
            if float(stream.get('duration') or info['format']['duration'])+.03<start+length:
                raise RuntimeError(f'Source too short: {source}')
            dest=tmp/f'{i:02d}.mp4'; clips.append(dest)
            mp=tmp/f'{i:02d}.pgm'
            g,masked=graph(shot,w,h,stream['width'],stream['height'],mp)
            print(f'{output.name}: {i+1}/{len(shots)} {name} ({start}-{start+length:.2f}s)',flush=True)
            quality=['-crf','15'] if master else ['-crf','19','-maxrate','3000k','-bufsize','4500k']
            run(['ffmpeg','-hide_banner','-loglevel','error','-nostdin','-y','-ss',start,'-t',length,'-i',source,
                 *(['-i',mp] if masked else []),'-filter_complex_threads','2','-filter_complex',g,'-map','[out]','-an','-sn','-dn',
                 '-t',length/speed,'-c:v','libx264','-preset','medium',*quality,'-profile:v','high',
                 '-threads','4','-pix_fmt','yuv420p','-video_track_timescale','24000','-movflags','+faststart',dest])
        listing=tmp/'concat.txt'
        listing.write_text(''.join(f"file '{c.name}'\n" for c in clips),encoding='utf-8')
        final=tmp/'final.mp4'
        run(['ffmpeg','-hide_banner','-loglevel','error','-nostdin','-y','-f','concat','-safe','1','-i',listing,'-map','0:v:0','-c','copy','-an','-movflags','+faststart',final])
        info=probe(final); v=info['streams'][0]; duration=float(info['format']['duration'])
        expected=sum(s[3]/s[4] for s in shots)
        assert len(info['streams'])==1 and v['codec_name']=='h264' and v['pix_fmt']=='yuv420p'
        assert (v['width'],v['height'])==(w,h) and abs(duration-expected)<.5, (duration,expected)
        assert v['r_frame_rate']=='24/1',v['r_frame_rate']
        if not master and final.stat().st_size>MAX_BYTES:
            raise RuntimeError(f'Dashboard loop exceeds 24 MiB: {output}')
        output.parent.mkdir(parents=True,exist_ok=True)
        shutil.copyfile(final,output)
        print(f'{output.name}: {w}x{h}, {duration:.3f}s, {output.stat().st_size} bytes, H.264 silent',flush=True)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('output_dir',type=Path)
    p.add_argument('--width',type=int,default=1080)
    p.add_argument('--master',action='store_true')
    p.add_argument('--preview-dir',type=Path,help='Local QA only; not for publication')
    a=p.parse_args()
    if a.width<100 or a.width%10: p.error('width must be a multiple of 10')
    if a.preview_dir and not a.output_dir.name.startswith('preview'): p.error('Preview output must be a preview directory')
    for shots,name in [(WHITE,'dashboard-white-v7'),(DARK,'dashboard-dark-v7')]:
        suffix='-master' if a.master else ''
        render(shots,a.output_dir/(name+suffix+'.mp4'),a.width,a.master,a.preview_dir)

if __name__=='__main__': main()
