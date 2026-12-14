from pathlib import Path
from PIL import Image, ImageOps, ImageDraw, ImageFont
import json, hashlib, base64
root=Path('assets')
out=Path('/tmp/ugerod-photo-inventory')
out.mkdir(exist_ok=True)
paths=sorted(p for folder in ('branding','composer-environments','routine-categories','backgrounds') for p in (root/folder).iterdir() if p.suffix.lower() in ('.jpg','.jpeg','.png','.webp') and 'logo' not in p.name.lower() and 'icon' not in p.name.lower())
unique={}
rows=[]
for p in paths:
    digest=hashlib.sha256(p.read_bytes()).hexdigest()
    if digest in unique:
        rows[unique[digest]]['aliases'].append(str(p))
        continue
    with Image.open(p) as original:
        im=ImageOps.exif_transpose(original).convert('RGB')
        w,h=im.size
        i=len(rows)
        rows.append(dict(id=i+1,path=str(p),aliases=[],width=w,height=h,bytes=p.stat().st_size))
        unique[digest]=i
        im.thumbnail((300,190),Image.Resampling.LANCZOS)
        im.save(out/f'{i+1:02d}.jpg',quality=84)
(out/'inventory.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2))
for r in rows:
    print('PHOTO_META '+json.dumps(r,ensure_ascii=False))
font=ImageFont.load_default(size=17)
for page,start in enumerate(range(0,len(rows),12),1):
    canvas=Image.new('RGB',(960,4*220),(230,230,230))
    d=ImageDraw.Draw(canvas)
    for n,r in enumerate(rows[start:start+12]):
        x=n%3*320;y=n//3*220
        im=Image.open(out/f"{r['id']:02d}.jpg")
        canvas.paste(im,(x+(320-im.width)//2,y+5+(190-im.height)//2))
        d.text((x+10,y+198),f"{r['id']:02d} | {r['width']} x {r['height']}",font=font,fill=(10,10,10))
    file=out/f'contact-{page}.jpg'
    canvas.save(file,quality=78,optimize=True)
    data=base64.b64encode(file.read_bytes()).decode()
    for chunk,start_at in enumerate(range(0,len(data),3000)):
        print(f'PHOTO_SHEET {page} {chunk} {data[start_at:start_at+3000]}')
print('PHOTO_DONE '+str(len(rows)))
