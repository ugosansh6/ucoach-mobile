// MakeHuman hm08 CC0 assets; all geometry prepared from the real mesh.
export function buildBody(obj,targets) {
 const lines=obj.split(/\r?\n/);
 const vertices=lines.filter(l=>l.startsWith('v ')).map(l=>l.trim().slice(2).split(/\s+/).map(Number));
 if(vertices.length!==19158)throw Error('Unexpected base mesh');
 for(const [text,weight] of targets){for(const l of text.split(/\r?\n/)){if(!/^\d+\s/.test(l))continue;const [i,x,y,z]=l.trim().split(/\s+/).map(Number);if(!vertices[i]||![x,y,z].every(Number.isFinite))throw Error('Invalid target');vertices[i][0]+=x*weight;vertices[i][1]+=y*weight;vertices[i][2]+=z*weight;}}
 let group='',polygons=[],groups={};
 for(const l of lines){if(l.startsWith('g '))group=l.slice(2).trim();if(l.startsWith('f ')){const ids=l.slice(2).trim().split(/\s+/).map(x=>Number(x.split('/')[0])-1);if(group==='body')polygons.push(ids);else{groups[group]??=new Set();ids.forEach(i=>groups[group].add(i));}}}
 if(polygons.length!==13378)throw Error('Unexpected body topology');
 const joint=name=>{const ids=[...groups['joint-'+name]];return [0,1,2].map(j=>ids.reduce((sum,i)=>sum+vertices[i][j],0)/ids.length);};
 const shoulder=joint('l-shoulder'),elbow=joint('l-elbow'),hip=joint('l-upper-leg'),knee=joint('l-knee'),ankle=joint('l-ankle');
 const v=vertices.slice(0,13380).map(p=>p.slice()),tri=[];
 // Replace only the high head portion with a neutral, smooth mannequin head.
 // The torso, arms, hands, legs, and feet remain actual MakeHuman topology.
 // No eye, mouth, hair, genital or clothes helper geometry is rendered.
 for(const face of polygons){if(face.some(i=>i<0||i>=13380))throw Error('Helper leaked');if(face.every(i=>v[i][1]>7.02))continue;
  for(let i=1;i+1<face.length;i++)tri.push(face[0],face[i],face[i+1]);
 }
 // Smooth head cap overlaps the neckline. Neutral gray, not an anatomical cutaway.
 // Keep existing neck and remove underlying facial polygons.
 const keep=[];for(let i=0;i<tri.length;i+=3){const a=tri.slice(i,i+3);if(a.every(j=>v[j][1]<7.03))keep.push(...a);}
 const headStart=v.length, rings=20, slices=32;
 for(let r=0;r<=rings;r++){const phi=Math.PI*r/rings;for(let s=0;s<slices;s++){const theta=2*Math.PI*s/slices;v.push([.765*Math.sin(phi)*Math.cos(theta),7.99+1.12*Math.cos(phi),.47+.83*Math.sin(phi)*Math.sin(theta)]);}}
 for(let r=0;r<rings;r++)for(let s=0;s<slices;s++){const a=headStart+r*slices+s,b=headStart+r*slices+(s+1)%slices,c=a+slices,d=b+slices;if(r>0)keep.push(a,b,c);if(r<rings-1)keep.push(b,d,c);}
 // Region classification from surface positions and real joint landmarks.
 // POC ONLY: the boundaries are engineering approximations, not an anatomy-reviewed atlas.
 // One zone per vertex, with smooth interpolation of highlight colors across triangles.
 function region(p){
   const [sx,y,z]=p,x=Math.abs(sx);
   const ax=elbow[0]-shoulder[0],ay=elbow[1]-shoulder[1],az=elbow[2]-shoulder[2];
   const t=((x-shoulder[0])*ax+(y-shoulder[1])*ay+(z-shoulder[2])*az)/(ax*ax+ay*ay+az*az);
   const armX=shoulder[0]+t*ax,armY=shoulder[1]+t*ay,armZ=shoulder[2]+t*az;
   const armD=Math.hypot(x-armX,y-armY,z-armZ);
   if(x>1.47&&y>4.72&&y<6.12&&t>-.23&&t<.39&&armD<.92)return 3;
   if(x>1.95&&t>=.21&&t<.94&&armD<.9){if(z-armZ>.075)return 4;if(z-armZ<-.085)return 5;return 0;}
   if(x>1.92&&y>1.4)return 0;
   // Anterior and posterior torso. Reserve a neutral narrow sternum/spine.
   if(y>4.20&&y<5.91&&x>.13&&x<1.69&&z>.39&&y>4.22+.16*(x-.85)**2)return 1;
   if(y>1.82&&y<4.26&&x<.76&&z>.49)return 10;
   if(y>1.76&&y<4.35&&x>=.70&&x<1.55&&z>-.12)return 11;
   if(y>4.30&&y<6.78&&z<-.12&&x<Math.min(1.50,.24+(6.75-y)*.65))return 13;
   if(y>2.65&&y<5.42&&x>.49&&x<1.63&&z<-.18)return 2;
   if(y>1.62&&y<3.78&&x<.84&&z<-.20)return 12;
   if(y>-.38&&y<1.63&&x>.20&&x<1.72&&z<-.24)return 8;
   if(y<.03&&y>knee[1]+.27&&x>.35&&x<2.20){const k=(hip[1]-y)/(hip[1]-knee[1]),mid=hip[2]+(knee[2]-hip[2])*k;if(z>mid+.12)return 6;if(z<mid-.16)return 7;}
   if(y<knee[1]-.40&&y>ankle[1]+.65&&x>.86&&x<2.59){const k=(knee[1]-y)/(knee[1]-ankle[1]),mid=knee[2]+(ankle[2]-knee[2])*k;if(z<mid-.12)return 9;}
   return 0;
 }
 const used=new Set(keep),oldToNew=new Map(),positions=[],zones=[],shorts=[];
 // Remove unused original head vertices, normalize to 2 units in height.
 const minY=Math.min(...v.slice(0,13380).map(p=>p[1])),maxY=9.1173,scale=2/(maxY-minY);
 for(const old of used){const p=v[old].slice();const z=old>=headStart?0:region(p);
   // Smooth front pelvis under a neutral training-short finish; no exposed detail.
   const cloth=old<headStart&&p[1]>-.75&&p[1]<1.68&&Math.abs(p[0])<1.90;
   if(cloth&&p[2]>.22&&Math.abs(p[0])<.46&&p[1]<.75)p[2]=Math.min(p[2],.70+.14*p[1]);
   oldToNew.set(old,positions.length/3);
   positions.push(...[p[0]*scale,(p[1]-(minY+maxY)/2)*scale,(p[2]-.30)*scale].map(n=>Math.round(n*1e5)/1e5));
   zones.push(z);shorts.push(cloth?1:0);
 }
 const indices=keep.map(i=>oldToNew.get(i));
 const normals=new Float64Array(positions.length);
 for(let i=0;i<indices.length;i+=3){const a=indices[i]*3,b=indices[i+1]*3,c=indices[i+2]*3,ux=positions[b]-positions[a],uy=positions[b+1]-positions[a+1],uz=positions[b+2]-positions[a+2],vx=positions[c]-positions[a],vy=positions[c+1]-positions[a+1],vz=positions[c+2]-positions[a+2],n=[uy*vz-uz*vy,uz*vx-ux*vz,ux*vy-uy*vx];for(const off of [a,b,c])for(let j=0;j<3;j++)normals[off+j]+=n[j];}
 // Check original face winding through the signed volume and reverse if needed.
 let volume=0;for(let i=0;i<indices.length;i+=3){const a=indices[i]*3,b=indices[i+1]*3,c=indices[i+2]*3;volume+=positions[a]*(positions[b+1]*positions[c+2]-positions[b+2]*positions[c+1])+positions[a+1]*(positions[b+2]*positions[c]-positions[b]*positions[c+2])+positions[a+2]*(positions[b]*positions[c+1]-positions[b+1]*positions[c]);}
 const sign=volume<0?-1:1;
 const normal=Array.from(normals,(n,i)=>{const a=i-i%3;const l=Math.hypot(normals[a],normals[a+1],normals[a+2]);return Math.round((l?n/l*sign:0)*1e4)/1e4;});
 const counts=Array(14).fill(0);zones.forEach(id=>counts[id]++);
 if(counts.slice(1).some(n=>n<25)||positions.some(n=>!Number.isFinite(n))||indices.some(i=>!Number.isInteger(i)||i<0||i>=zones.length)||zones.length>=65536)throw Error('Region or mesh check failed: '+counts);
 return {positions,indices,normal,zones,shorts,counts,sourceVertices:13380,sourceFaces:13378};
}

// Regeneration: supply the pinned original base.obj and the four target texts in README order.
