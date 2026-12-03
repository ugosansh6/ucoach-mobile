const assert=require('node:assert/strict');
const fs=require('node:fs');
const load=path=>fs.readFileSync(path,'utf8').replace(/^import .*$/mg,'').replace(/export /g,'');
const browser=load('src/components/covers/coverPhoto.web.js');
const contract=load('src/utils/personalCoverPhoto.js');
const fake='/9j/'+ 'a'.repeat(12);
function harness({failed=false,w=1600,h=1200}={}){
 const log={revoke:0,draws:[],qualities:[]};
 const URL={createObjectURL:()=> 'blob:fixture',revokeObjectURL:()=>log.revoke++};
 const window={Image:class{
  constructor(){this.naturalWidth=w;this.naturalHeight=h;}
  set src(value){queueMicrotask(()=>failed?this.onerror():this.onload());}
 }};
 const canvas={toDataURL(_,quality){log.qualities.push(quality);return 'data:image/jpeg;base64,'+(quality>.7?'/9j/'+'A'.repeat(600001):fake);},
  getContext:()=>({fillRect(){},drawImage(_, ...args){log.draws.push(args);}})};
 const document={createElement:()=>canvas};
 const api=new Function('window','document','URL',contract+'\n'+browser+
  ';return {readCoverFile,prepareCoverJpeg,coverCrop,acceptCoverPhoto};')(window,document,URL);
 return {log,...api};
}
const file={size:25000,type:'image/jpeg',name:'photo.jpg'};
(async()=>{
 const h=harness();
 const photo=await h.readCoverFile(file);
 assert.deepEqual(h.coverCrop(photo),{originX:0,originY:150,width:1600,height:900});
 const moved=h.coverCrop(photo,{zoom:2,x:1,y:0});
 assert.deepEqual(moved,{originX:800,originY:0,width:800,height:450});
 assert.equal(await h.prepareCoverJpeg(photo,h.coverCrop(photo)),fake);
 assert.deepEqual(h.log.draws[0],[0,150,1600,900,0,0,960,540]);
 assert.deepEqual(h.log.qualities,[0.82,0.65]);
 photo.cleanup();assert.equal(h.log.revoke,1);
 const broken=harness({failed:true});
 await assert.rejects(broken.readCoverFile(file),/ne peut pas être ouverte/);
 assert.equal(broken.log.revoke,1);
 await assert.rejects(h.readCoverFile({...file,type:'image/svg+xml'}),/JPEG/);
 await assert.rejects(h.readCoverFile({...file,size:21000000}),/20 Mo/);
 const portrait=harness({w:800,h:1600});
 assert.deepEqual(portrait.coverCrop(await portrait.readCoverFile(file)),{originX:0,originY:575,width:800,height:450});
 const native=fs.readFileSync('src/components/covers/coverPhoto.js','utf8');
 assert.match(native,/requestCameraPermissionsAsync/);
 assert.match(native,/launchCameraAsync/);
 assert.match(native,/launchImageLibraryAsync/);
 assert.match(native,/context\.crop\(crop\)/);
 assert.match(native,/exif:false/);
 const edge=fs.readFileSync('supabase/functions/personal-cover/index.ts','utf8');
 assert.match(edge,/jpeg\.decode\(/);
 assert.match(edge,/jpeg\.encode\(/);
 assert.match(edge,/getUser\(token\)/);
 assert.doesNotMatch(load('src/services/personalCoverService.js'),/service_role|getPublicUrl|AsyncStorage/);
 console.log('PASS photo geometry, preview size, bounded encoding, temporary URLs, native gallery/camera contracts and private server pipeline');
})().catch(error=>{console.error(error);process.exitCode=1;});
