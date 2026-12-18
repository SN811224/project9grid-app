// Token validation and masking are performed by crm_apple_feed using the anon role.
// Do not log the request URL. No service-role key is required.
const headers = {
  'Cache-Control': 'private, no-store',
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff'
};
const types = {'calendar.ics':'text/calendar','reminders.txt':'text/plain','reminders.json':'application/json'};
const encoder=new TextEncoder();
function fold(line){
  let length=0,out='';
  for(const ch of line){
    const size=encoder.encode(ch).length;
    if(length+size>75){out+='\r\n ';length=1;}
    out+=ch;length+=size;
  }
  return out;
}
function escapeText(s){
  return s.replace(/\\/g,'\\\\').replace(/\r\n|\r|\n/g,'\\n').replace(/[,;]/g,x=>'\\'+x);
}
const stamp=(date)=>date.toISOString().slice(0,19).replace(/[-:]/g,'')+'Z';
function title(e){
  const kind=['年繳','月繳','半年繳','季繳'].includes(e.kind)?'繳費預估':(e.kind==='滿期'?'保單滿期':e.kind);
  return [kind,e.label,'· '+e.key.slice(0,5)].filter(Boolean).join(' ').replace(/[\u0000-\u001f\u007f]/g,'');
}
function calendar(data,now=new Date()){
  const lines=['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//9Grid//Work Agenda//ZH-TW','CALSCALE:GREGORIAN','X-WR-CALNAME:客戶工作','X-WR-TIMEZONE:Asia/Taipei','REFRESH-INTERVAL;VALUE=DURATION:PT6H','X-PUBLISHED-TTL:PT6H'];
  for(const e of data.items){
    const date=new Date(e.due+'+08:00');
    const text=escapeText(title(e));
    lines.push('BEGIN:VEVENT','UID:'+e.key+'@9grid.work','DTSTAMP:'+stamp(now),
      'DTSTART:'+stamp(date),'DTEND:'+stamp(new Date(date.getTime()+1800000)),
      'SUMMARY:'+text,'CLASS:PRIVATE','TRANSP:TRANSPARENT');
    for(const day of e.leads){
      if(!Number.isInteger(day)||day<0||day>90)continue;
      lines.push('BEGIN:VALARM','ACTION:DISPLAY','DESCRIPTION:'+text,
        day?'TRIGGER:-P'+day+'D':'TRIGGER:PT0S','END:VALARM');
    }
    lines.push('END:VEVENT');
  }
  lines.push('END:VCALENDAR');
  return lines.map(fold).join('\r\n')+'\r\n';
}
function reminders(data){
  return data.items.filter(e=>e.today).map(e=>({
    title:data.date+'｜'+title(e)+'｜'+(e.due.startsWith(data.date)?e.due.slice(11,16):(e.due.slice(0,10)<data.date?'逾期 '+e.due.slice(0,10):e.due.slice(5,10)+' 到期')),
    due:e.due+'+08:00',id:e.key
  }));
}
async function handle(req){
  const url=new URL(req.url);
  const file=url.pathname.split('/').pop(),key=url.searchParams.get('k')||'';
  if(!['GET','HEAD'].includes(req.method)||!Object.hasOwn(types,file)||!/^[a-f0-9]{64}$/.test(key))
    return new Response(null,{status:404,headers});
  try{
    const anon=Deno.env.get('SUPABASE_ANON_KEY');
    const result=await fetch(Deno.env.get('SUPABASE_URL')+'/rest/v1/rpc/crm_apple_feed',{
      method:'POST',headers:{apikey:anon,Authorization:'Bearer '+anon,'Content-Type':'application/json'},
      body:JSON.stringify({p_key:key})
    });
    if(!result.ok)return new Response(null,{status:[401,403].includes(result.status)?404:503,headers});
    const data=await result.json();
    const body=file==='calendar.ics'?calendar(data):file==='reminders.json'?JSON.stringify(reminders(data)):reminders(data).map(x=>x.title).join('\n');
    return new Response(req.method==='HEAD'?null:body,{headers:{...headers,'Content-Type':types[file]+'; charset=utf-8'}});
  }catch{return new Response(null,{status:503,headers});}
}
Deno.serve(handle);
