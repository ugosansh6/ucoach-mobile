#!/usr/bin/env python3
"""Build White V4 and Dark V4 from approved edits plus selected legacy shots."""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

# White V4: extend selected shots, add 11/22 and remove studio edge smearing; legacy 1/3 retained.
# id, original basename, start, source duration, speed, framing, crop width and x (640x360 reference).
WHITE = [
    ('24','woman salle sport.mp4',1.8,5,1,'white-cover',224,208),
    ('07','fond blanc home man.mp4',.6,5,1,'white-wide',320,85),
    ('05','8456978-hd_1920_1080_25fps.mp4',0,5,1,'legacy-cover',1,.50),
    ('23','studio fond blanc.mp4',.1,3.8,1,'white-studio-clean',490,100),
    ('10','fond blanc homme haltere.mp4',.2,4.5,1,'white-cover',224,134),
    ('22','studio fond blanc 2.mp4',.2,4.5,1,'white-studio-clean',410,110),
    ('08','fond blanc home moman sans tete.mp4',12.4,4.5,1,'white-portrait',90,0),
    ('01','4861137-uhd_3840_2160_25fps.mp4',0,5,1,'legacy-cover',1,.50),
    ('11','fond blanc maison homme.mp4',.6,5,1,'white-home-clean',540,100),
    ('09','fond blanc home women.mp4',6.6,5,1,'white-portrait',54,0),
    ('21','outdoor fond blanc.mp4',6.6,6,1,'white-portrait',54,0),
]
# Dark V4: preserve the approved V3 cuts; interleave all three legacy shots.
# id, original basename, start, source duration, speed, framing, width fraction, horizontal anchor.
DARK = [
    ('15','fond noir flou haltere.mp4',2,3,.60,'dark-wide',.90,.50),
    ('14','fond noir barre traction.mp4',2.5,2.5,1,'dark-cover',1,.53),
    ('19','gym femme fond noir.mp4',2,4.5,1,'dark-fit',1,.50),
    ('18','fond noir woman salle sport.mp4',1,4.5,1,'dark-wide',.87,.43),
    ('20','haltere fond noir.mp4',4,5,1,'dark-wide',.86,.51),
    ('04','7691064-uhd_4096_2160_25fps.mp4',1,4.5,1,'dark-wide',.93,.48),
    ('03','6389834-uhd_3840_2160_25fps.mp4',0,5,1,'legacy-cover',1,.50),
    ('05','8456978-hd_1920_1080_25fps.mp4',0,5,1,'legacy-cover',1,.50),
    ('01','4861137-uhd_3840_2160_25fps.mp4',0,5,1,'legacy-cover',1,.50),
    ('06','assaut byke fond noir.mp4',5,5,1,'dark-wide',.77,.60),
    ('17','fond noir salle sport.mp4',4,4,.80,'dark-fit',1,.50),
]
FPS = 24
MAX_BYTES = 24 * 1024 * 1024
ROOT = Path(__file__).resolve().parents[1]

def run(args):
    subprocess.run([str(x) for x in args],check=True)

def probe(path):
    return json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',str(path)]))

def graph(shot,w,h):
    _,_,_,_,speed,mode,a,b=shot
    pre=f'[0:v]setpts=(PTS-STARTPTS)/{speed},fps={FPS},setsar=1'
    end=',setsar=1,format=yuv420p[out]'
    if mode=='white-portrait':
        return pre+f',scale={w}:{round(w*684/360/2)*2},crop={w}:{h}:0:{round(a*w/360)}'+end
    if mode.startswith('white-'):
        crop=f'crop=trunc(ih*{a}/360/2)*2:ih:trunc(iw*{b}/640/2)*2:0'
        if mode=='white-cover':
            return pre+f',{crop},scale={w}:{h}'+end
        if mode in ('white-studio-clean','white-home-clean'):
            # Sample only empty background, not the athlete. No stretching of clothing or limbs.
            fh=round(w*360/a/2)*2
            top=(h-fh)//4*2
            bottom=h-fh-top
            sigma=12*w/360
            if mode=='white-studio-clean':
                upper=f'[a]{crop},crop=iw:trunc(ih*.025/2)*2:0:0,scale={w}:{top},gblur=sigma={sigma}[top]'
                lower=f'[c]crop=trunc(iw*.10/2)*2:trunc(ih*.025/2)*2:trunc(iw*.12/2)*2:ih-oh,scale={w}:{bottom},gblur=sigma={sigma}[bot]'
            else:
                upper=f'[a]{crop},crop=iw:trunc(ih*.10/2)*2:0:0,scale={w}:{top},gblur=sigma={sigma}[top]'
                lower=f'[c]{crop},crop=iw:trunc(ih*.05/2)*2:0:ih-oh,scale={w}:{bottom},gblur=sigma={sigma}[bot]'
            return pre+f',split=3[a][b][c];{upper};{lower};[b]{crop},scale={w}:{fh}[fg];[top][fg][bot]vstack=inputs=3:shortest=1'+end
        # The approved home shot has a sharp, wider foreground and blurred extension.
        return pre+f',split=2[a][b];[a]scale={w}:{h}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={w}:{h},gblur=sigma={30*w/360}[bg];[b]{crop},scale={w}:-2[fg];[bg][fg]overlay=0:(H-h)/2:shortest=1'+end
    # Legacy shots preserve the old 5:8 centered cover crop at the new output resolution.
    if mode=='legacy-cover':
        return pre+f',scale={w}:{h}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={w}:{h}:(iw-ow)/2:(ih-oh)/2'+end
    if mode=='dark-cover':
        return pre+f',scale={w}:{h}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={w}:{h}:(iw-ow)*{b}:(ih-oh)*.5'+end
    sw,sh=w//3//2*2,h//3//2*2
    bg=f'[bg]scale={sw}:{sh}:force_original_aspect_ratio=increase:force_divisible_by=2,crop={sw}:{sh},gblur=sigma=14,eq=brightness=-0.08,scale={w}:{h}[back]'
    fg=(f'[fg]crop=trunc(iw*{a}/2)*2:ih:(iw-ow)*{b}:0,scale={w}:-2[front]' if mode=='dark-wide'
        else f'[fg]scale={w}:{h}:force_original_aspect_ratio=decrease:force_divisible_by=2[front]')
    return pre+',split=2[bg][fg];'+bg+';'+fg+';[back][front]overlay=(W-w)/2:(H-h)/2:shortest=1'+end

def render(shots,output,width,master=False,preview_dir=None):
    w=width; h=w*8//5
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
            print(f'{output.name}: {i+1}/{len(shots)} {name} ({start}-{start+length:.2f}s)',flush=True)
            quality=['-crf','15'] if master else ['-crf','19','-maxrate','3000k','-bufsize','4500k']
            run(['ffmpeg','-hide_banner','-loglevel','error','-nostdin','-y','-ss',start,'-t',length,'-i',source,
                 '-filter_complex_threads','2','-filter_complex',graph(shot,w,h),'-map','[out]','-an','-sn','-dn',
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
    for shots,name in [(WHITE,'dashboard-white-v4'),(DARK,'dashboard-dark-v4')]:
        suffix='-master' if a.master else ''
        render(shots,a.output_dir/(name+suffix+'.mp4'),a.width,a.master,a.preview_dir)

if __name__=='__main__': main()
