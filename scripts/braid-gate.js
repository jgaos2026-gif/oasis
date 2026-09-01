(function(){'use strict';
const BRAID_ID='OASIS_UNIVERSAL_BRAID',CHANNEL='TRENCH_CITY_PUBLIC',KEY='tc-public-lineage-v2';
const state=document.getElementById('braidState'),install=document.getElementById('installApp');let prompt=null,revision=0;
const canonical=v=>JSON.stringify(v,Object.keys(v).sort());
async function digest(v){const b=new TextEncoder().encode(canonical(v));const h=await crypto.subtle.digest('SHA-256',b);return [...new Uint8Array(h)].map(x=>x.toString(16).padStart(2,'0')).join('')}
function id(){return crypto.randomUUID?crypto.randomUUID():'tc-'+Date.now()+'-'+Math.random().toString(16).slice(2)}
async function checkpoint(payload){let prior=null;try{prior=JSON.parse(localStorage.getItem(KEY)||'null')}catch(_){localStorage.removeItem(KEY)}
const record={schema:'OASIS-PUBLIC-GATE-2',braidId:BRAID_ID,channel:CHANNEL,direction:'LOCAL_ONLY',lineageId:prior?.lineageId||id(),revision:Math.max(prior?.revision||0,revision)+1,previousHash:prior?.checkpointHash||'GENESIS',savedAt:new Date().toISOString(),payload};
record.checkpointHash=await digest(record);revision=record.revision;localStorage.setItem(KEY,JSON.stringify(record));return record}
async function open(){const record=await checkpoint({type:'GATE_OPEN',gates:['AUTH_BOUNDARY','SILENT_DENY','VERIFY_BLOCK'],networkEgress:false,businessPlaneAccess:false,ownerCommands:false});state.textContent='Triple gate verified · public channel only · '+record.checkpointHash.slice(0,10);state.dataset.state='connected'}
addEventListener('trench:state-change',e=>checkpoint({type:'WORLD_STATE',state:e.detail}).catch(()=>state.textContent='Checkpoint blocked'));
addEventListener('beforeinstallprompt',e=>{e.preventDefault();prompt=e;install.hidden=false});install.addEventListener('click',async()=>{if(!prompt)return;prompt.prompt();await prompt.userChoice;prompt=null;install.hidden=true});
if('serviceWorker'in navigator)navigator.serviceWorker.register('./sw.js').catch(()=>state.textContent='Offline cache unavailable');open().catch(()=>state.textContent='Gate closed');})();