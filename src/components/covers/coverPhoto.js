import * as ImagePicker from 'expo-image-picker';
import {ImageManipulator, SaveFormat} from 'expo-image-manipulator';
import {acceptCoverPhoto,COVER_BASE64_LIMIT,COVER_QUALITIES,COVER_WIDTHS} from '../../utils/personalCoverPhoto';

const options={mediaTypes:['images'],allowsEditing:false,exif:false,base64:false,quality:1};

function readSelection(result) {
  if (result.canceled) return null;
  const asset=result.assets?.[0];
  if (!asset?.uri) throw new Error('La photo est illisible.');
  acceptCoverPhoto({size:asset.fileSize,type:asset.mimeType,name:asset.fileName,width:asset.width,height:asset.height});
  return {uri:asset.uri,width:asset.width,height:asset.height};
}

export async function pickCoverPhoto() {
  // Android/iOS system photo pickers grant access to the selected file.
  return readSelection(await ImagePicker.launchImageLibraryAsync(options));
}

export async function takeCoverPhoto() {
  const permission=await ImagePicker.requestCameraPermissionsAsync();
  if (!permission.granted) throw new Error('Accès à l’appareil photo refusé. Vérifie les réglages ou choisis une photo.');
  return readSelection(await ImagePicker.launchCameraAsync(options));
}

export async function prepareCoverJpeg(photo, crop) {
  for (const width of COVER_WIDTHS) {
    const context=ImageManipulator.manipulate(photo.uri);
    try {
      context.crop(crop);
      if (crop.width>width) context.resize({width,height:width*9/16});
      const image=await context.renderAsync();
      try {
        for (const compress of COVER_QUALITIES) {
          const result=await image.saveAsync({format:SaveFormat.JPEG,compress,base64:true});
          if (result.base64 && result.base64.length<=COVER_BASE64_LIMIT) return result.base64;
        }
      } finally {image.release();}
    } finally {context.release();}
  }
  throw new Error('Impossible de compresser cette photo. Essaie une autre image.');
}

export const webCamera = false;
