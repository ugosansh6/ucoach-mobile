import {acceptCoverPhoto,COVER_BASE64_LIMIT,COVER_QUALITIES,COVER_WIDTHS} from '../../utils/personalCoverPhoto';

export async function readCoverFile(file) {
  acceptCoverPhoto({size:file.size,type:file.type,name:file.name});
  const uri=URL.createObjectURL(file);
  const cleanup=()=>URL.revokeObjectURL(uri);
  try {
    const image=new window.Image();
    await new Promise((resolve,reject)=>{
      image.onload=resolve;
      image.onerror=()=>reject(new Error('Cette photo ne peut pas être ouverte. Essaie une image JPEG ou PNG.'));
      image.src=uri;
    });
    const width=image.naturalWidth,height=image.naturalHeight;
    acceptCoverPhoto({width,height});
    return {uri,width,height,image,cleanup};
  } catch(error) {
    cleanup();
    throw error;
  }
}

export function pickCoverPhoto() {
  return new Promise((resolve,reject)=>{
    const input=document.createElement('input');
    input.type='file';
    input.accept='image/jpeg,image/png,image/webp,image/heic,image/heif,image/avif,.heic,.heif';
    input.hidden=true;
    const finish=file=>{
      input.remove();
      if (file) readCoverFile(file).then(resolve,reject);
      else resolve(null);
    };
    input.onchange=()=>finish(input.files?.[0]);
    input.oncancel=()=>finish(null);
    document.body.append(input);
    input.click();
  });
}

export async function prepareCoverJpeg(photo, crop, limit=COVER_BASE64_LIMIT) {
  const canvas=document.createElement('canvas'), ctx=canvas.getContext('2d');
  if (!ctx) throw new Error('Impossible de traiter la photo.');
  for (const width of COVER_WIDTHS) {
    canvas.width=Math.min(width,crop.width);
    canvas.height=canvas.width*9/16;
    ctx.fillStyle='#FFFFFF';
    ctx.fillRect(0,0,canvas.width,canvas.height);
    ctx.drawImage(photo.image,crop.originX,crop.originY,crop.width,crop.height,0,0,canvas.width,canvas.height);
    for (const quality of COVER_QUALITIES) {
      const base64=canvas.toDataURL('image/jpeg',quality).split(',')[1];
      if (base64?.startsWith('/9j/') && base64.length<=limit) return base64;
    }
  }
  throw new Error('Impossible de compresser cette photo. Essaie une autre image.');
}

export async function takeCoverPhoto() {
  if (!navigator.mediaDevices?.getUserMedia) throw new Error('L’appareil photo est indisponible sur ce navigateur. Choisis une photo.');
  try {return await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'},width:{ideal:1280},height:{ideal:720}},audio:false});}
  catch(error) {
    if (error?.name==='NotAllowedError') throw new Error('Accès à l’appareil photo refusé. Vérifie les autorisations du navigateur.');
    throw new Error('L’appareil photo est indisponible. Choisis une photo.');
  }
}

export const webCamera = true;
