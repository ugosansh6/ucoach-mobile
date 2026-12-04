const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const dir=path.resolve(process.argv[2]);
const port=Number(process.env.UGEROD_QA_PORT??3000);
const mime={'.html':'text/html','.js':'text/javascript','.json':'application/json','.css':'text/css','.ttf':'font/ttf','.webp':'image/webp','.png':'image/png','.jpg':'image/jpeg','.svg':'image/svg+xml'};
http.createServer((req,res)=>{
 let file=path.join(dir,decodeURIComponent(new URL(req.url,'http://127.0.0.1').pathname));
 if(!file.startsWith(dir+path.sep)||!fs.existsSync(file)||fs.statSync(file).isDirectory())file=path.join(dir,'index.html');
 res.setHeader('content-type',mime[path.extname(file)]??'application/octet-stream');
 res.setHeader('cache-control','no-store');
 fs.createReadStream(file).on('error',()=>{res.statusCode=404;res.end();}).pipe(res);
}).listen(port,'127.0.0.1');
