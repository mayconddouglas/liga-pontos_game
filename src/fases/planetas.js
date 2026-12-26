// Planetas da campanha + planeta 3D pixelado girando
window.LP_PLANETAS=[
 {nome:'Planeta Oceano',emoji:'🌊',de:1,ate:20,cor:'#0077ff',cor2:'#00d4ff'},
 {nome:'Planeta Floresta',emoji:'🌲',de:21,ate:40,cor:'#00a832',cor2:'#7dff6a'},
 {nome:'Planeta Vulcão',emoji:'🔥',de:41,ate:60,cor:'#e63c00',cor2:'#ffb300'},
 {nome:'Planeta Gelo',emoji:'❄️',de:61,ate:80,cor:'#7fd4ff',cor2:'#ffffff'},
 {nome:'Planeta Galáxia',emoji:'🌌',de:81,ate:100,cor:'#7a00e6',cor2:'#ff4dff'}];
window.LP_PLANETA_DE=fase=>{const g=Math.floor((fase-1)/100)+1,f=((fase-1)%100)+1;
 const p=LP_PLANETAS.find(x=>f>=x.de&&f<=x.ate)||LP_PLANETAS[4];
 return {...p,galaxia:g,faseNoPlaneta:f-(p.de-1),total:p.ate-p.de+1}};
window.LP_DESENHA_PLANETA=(cv,fase,t)=>{
 const ctx=cv.getContext('2d'),W=cv.width,H=cv.height,p=LP_PLANETA_DE(fase);
 ctx.clearRect(0,0,W,H);
 for(let i=0;i<40;i++){ctx.fillStyle='rgba(255,255,255,'+(.3+((i*37)%70)/100)+')';
  ctx.fillRect((i*53)%W,(i*29)%H,2,2)}
 const cx=W/2,cy=H/2,R=Math.min(W,H)*.34,px=6;
 for(let y=-R;y<R;y+=px)for(let x=-R;x<R;x+=px){
  const d=Math.sqrt(x*x+y*y);if(d>R)continue;
  const luz=1-(x+R)/(2*R)*.7-(y+R)/(2*R)*.3;
  const rot=Math.sin((x+t/900)*.05)*.5+.5;
  ctx.globalAlpha=.35+luz*.65;
  ctx.fillStyle=rot>.78?'rgba(255,255,255,.85)':rot>.55?p.cor2:p.cor; // nuvens + continentes
  ctx.fillRect(cx+x,cy+y,px,px)}
 ctx.globalAlpha=.5;ctx.strokeStyle=p.cor2;ctx.lineWidth=3;
 ctx.beginPath();ctx.arc(cx,cy,R+3,0,6.28);ctx.stroke();ctx.globalAlpha=1; // atmosfera
 if(fase%10===0){ctx.strokeStyle='#ffd700';ctx.lineWidth=5;
  ctx.beginPath();ctx.ellipse(cx,cy,R*1.45,R*.38,-.25,0,6.28);ctx.stroke()}
};
