(function(){
  'use strict';
  const canvas=document.getElementById('world');
  const ctx=canvas.getContext('2d',{alpha:false});
  const era=document.getElementById('era');
  const eraValue=document.getElementById('eraValue');
  const controllerState=document.getElementById('controllerState');
  const fpsElement=document.getElementById('fps');
  const player={x:0,y:0,angle:0,speed:0};
  const keys=new Set();
  let last=performance.now(),frames=0,fpsClock=last,paused=false;
  const streets=[];
  for(let i=-8;i<=8;i++) streets.push({x:i*180,y:-1500,w:54,h:3000},{x:-1500,y:i*180,w:3000,h:54});
  const landmarks=[
    {x:0,y:-360,label:'Cook County / California Ave'},{x:0,y:540,label:'California Pink Line'},{x:360,y:0,label:'26th Street Shops'},{x:-360,y:180,label:'Little Village'}
  ];
  function resize(){const d=Math.min(devicePixelRatio||1,2);canvas.width=innerWidth*d;canvas.height=innerHeight*d;canvas.style.width=innerWidth+'px';canvas.style.height=innerHeight+'px';ctx.setTransform(d,0,0,d,0,0)}
  function input(){let dx=0,dy=0;if(keys.has('w')||keys.has('arrowup'))dy-=1;if(keys.has('s')||keys.has('arrowdown'))dy+=1;if(keys.has('a')||keys.has('arrowleft'))dx-=1;if(keys.has('d')||keys.has('arrowright'))dx+=1;const pads=navigator.getGamepads?navigator.getGamepads():[];const p=[...pads].find(Boolean);if(p){dx+=Math.abs(p.axes[0])>.15?p.axes[0]:0;dy+=Math.abs(p.axes[1])>.15?p.axes[1]:0;controllerState.textContent='Controller connected';if(p.buttons[9]?.pressed)paused=true}const mag=Math.hypot(dx,dy)||1;return{x:dx/mag,y:dy/mag,moving:Math.abs(dx)+Math.abs(dy)>.05}}
  function blockColor(year,index){const age=(year-1995)/20;return `hsl(${28+index%4*5} ${18+age*8}% ${18+index%3*4}%)`}
  function drawBuilding(x,y,w,h,index,year){ctx.fillStyle=blockColor(year,index);ctx.fillRect(x,y,w,h);ctx.strokeStyle='#795f36';ctx.lineWidth=2;ctx.strokeRect(x,y,w,h);ctx.fillStyle=year<2003?'#d1a85b':'#9bc5d2';for(let wx=x+15;wx<x+w-8;wx+=30)for(let wy=y+15;wy<y+h-8;wy+=28)ctx.fillRect(wx,wy,10,8)}
  function draw(){const w=innerWidth,h=innerHeight,year=Number(era.value);ctx.fillStyle=year<2001?'#101b24':'#0b2027';ctx.fillRect(0,0,w,h);ctx.save();ctx.translate(w/2-player.x,h/2-player.y);ctx.fillStyle='#172029';ctx.fillRect(-1600,-1600,3200,3200);ctx.fillStyle='#29323a';for(const s of streets)ctx.fillRect(s.x,s.y,s.w,s.h);ctx.strokeStyle='#caa94c55';ctx.setLineDash([18,20]);for(const s of streets){ctx.beginPath();ctx.moveTo(s.x+s.w/2,s.y);ctx.lineTo(s.x+s.w/2,s.y+s.h);ctx.moveTo(s.x,s.y+s.h/2);ctx.lineTo(s.x+s.w,s.y+s.h/2);ctx.stroke()}ctx.setLineDash([]);let n=0;for(let gx=-7;gx<7;gx++)for(let gy=-7;gy<7;gy++){const x=gx*180+62,y=gy*180+62;drawBuilding(x,y,108,108,n++,year)}for(const mark of landmarks){ctx.fillStyle='#e7bc4f';ctx.beginPath();ctx.arc(mark.x,mark.y,9,0,Math.PI*2);ctx.fill();ctx.fillStyle='#fff';ctx.font='700 14px Segoe UI';ctx.fillText(mark.label,mark.x+15,mark.y+5)}ctx.fillStyle='#57eef2';ctx.beginPath();ctx.arc(player.x,player.y,10,0,Math.PI*2);ctx.fill();ctx.strokeStyle='#e5ffff';ctx.lineWidth=3;ctx.beginPath();ctx.moveTo(player.x,player.y);ctx.lineTo(player.x+Math.cos(player.angle)*20,player.y+Math.sin(player.angle)*20);ctx.stroke();ctx.restore();ctx.fillStyle='#ffffffaa';ctx.font='12px monospace';ctx.fillText(`${player.x.toFixed(0)}, ${player.y.toFixed(0)} · CHICAGO ${year}`,14,h-12)}
  function loop(now){const dt=Math.min((now-last)/1000,.05);last=now;if(!paused){const move=input();const speed=move.moving?175:0;player.x+=move.x*speed*dt;player.y+=move.y*speed*dt;if(move.moving)player.angle=Math.atan2(move.y,move.x)}draw();frames++;if(now-fpsClock>1000){fpsElement.textContent=`${frames} FPS`;frames=0;fpsClock=now}requestAnimationFrame(loop)}
  addEventListener('resize',resize);addEventListener('keydown',e=>{keys.add(e.key.toLowerCase());if(e.key==='Escape')paused=!paused});addEventListener('keyup',e=>keys.delete(e.key.toLowerCase()));
  document.querySelectorAll('[data-move]').forEach(button=>{const map={left:'a',right:'d',up:'w',down:'s'},key=map[button.dataset.move];button.addEventListener('pointerdown',()=>keys.add(key));button.addEventListener('pointerup',()=>keys.delete(key));button.addEventListener('pointercancel',()=>keys.delete(key))});
  era.addEventListener('input',()=>eraValue.value=era.value);
  document.getElementById('enterWorld').addEventListener('click',()=>canvas.requestFullscreen?.());
  document.getElementById('recenter').addEventListener('click',()=>Object.assign(player,{x:0,y:0,angle:0}));
  document.getElementById('enterVr').addEventListener('click',async()=>{if(!navigator.xr){controllerState.textContent='WebXR unavailable — phone view active';return}const ok=await navigator.xr.isSessionSupported('immersive-vr');controllerState.textContent=ok?'VR headset ready — WebXR renderer next':'Headset VR unavailable — phone view active'});
  addEventListener('gamepadconnected',e=>controllerState.textContent=`${e.gamepad.id} connected`);
  resize();requestAnimationFrame(loop);
})();
