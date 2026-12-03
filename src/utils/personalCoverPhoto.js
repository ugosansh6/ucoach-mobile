export const COVER_INPUT_BYTES = 20 * 1024 * 1024;
export const COVER_BASE64_LIMIT = 600000;
export const COVER_WIDTHS = [960, 768, 576, 384];
export const COVER_QUALITIES = [0.82, 0.65, 0.48];
export const COVER_MIME = /^image\/(jpeg|png|webp|heic|heif|avif)$/i;
export const COVER_EXT = /\.(jpe?g|png|webp|heic|heif|avif)$/i;
export const INITIAL_CROP = {zoom:1, x:0.5, y:0.5};

export function acceptCoverPhoto({size, type, name, width, height}) {
  if (size>COVER_INPUT_BYTES) throw new Error('Choisis une photo de 20 Mo maximum.');
  if (type ? !COVER_MIME.test(type) : name && !COVER_EXT.test(name)) {
    throw new Error('Choisis une photo JPEG, PNG, WebP, HEIC ou AVIF.');
  }
  if (width!=null && (!Number.isFinite(width) || !Number.isFinite(height) || width<16 || height<9 || width*height>50000000)) {
    throw new Error('La photo est trop grande, trop petite ou illisible.');
  }
}

export function coverCrop({width,height}, {zoom,x,y}=INITIAL_CROP) {
  const scale = Math.max(1,Math.floor(Math.min(width/16,height/9)/zoom));
  const w = 16*scale, h = 9*scale;
  return {originX:Math.round((width-w)*x),originY:Math.round((height-h)*y),width:w,height:h};
}

export const coverDataUri = base64 => 'data:image/jpeg;base64,'+base64;
