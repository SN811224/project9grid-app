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
  // Identifiers stay in UID / id. Never expose private task text in a title.
  return [kind,e.label].filter(Boolean).join(' ').replace(/[\u0000-\u001f\u007f]/g,'');
}
function calendar(data,now=new Date()){
  const lines=['BEGIN:VCALENDAR','VERSION:2.0','PRODID:-//9Grid//Work Agenda//ZH-TW','CALSCALE:GREGORIAN','X-WR-CALNAME:客戶工作','X-WR-TIMEZONE:Asia/Taipei','REFRESH-INTERVAL;VALUE=DURATION:PT6H','X-PUBLISHED-TTL:PT6H'];
  for(const e of data.items){
    // Only the calendar uses this opt-in label. Keep reminders on their existing masked titles.
    const custom=typeof e.calendar_title==='string'
      ?e.calendar_title.replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]+/g,' ').trim():'';
    const text=escapeText(custom||title(e));
    lines.push('BEGIN:VEVENT','UID:'+e.key+'@9grid.work','DTSTAMP:'+stamp(now));
    const dayOnly=e.mode==='day';
    if(dayOnly){
      // A date-only event occupies one local calendar day. DTEND is exclusive.
      const day=e.due.slice(0,10);
      const next=new Date(day+'T00:00:00Z');
      next.setUTCDate(next.getUTCDate()+1);
      lines.push('DTSTART;VALUE=DATE:'+day.replaceAll('-',''),
        'DTEND;VALUE=DATE:'+stamp(next).slice(0,8));
    }else{
      const start=new Date(e.due+'+08:00');
      lines.push('DTSTART:'+stamp(start));
      if(e.mode==='range')lines.push('DTEND:'+stamp(new Date(e.end+'+08:00')));
      // An instant has no DTEND. Keep previous slots for unedited legacy items.
      else if(!e.mode)lines.push('DTEND:'+stamp(new Date(start.getTime()+30*60000)));
    }
    lines.push('SUMMARY:'+text,'CLASS:PRIVATE','TRANSP:TRANSPARENT');
    for(const day of e.leads){
      if(!Number.isInteger(day)||day<0||day>90)continue;
      let trigger=day?'TRIGGER:-P'+day+'D':'TRIGGER:PT0S';
      if(dayOnly){
        const at=new Date(e.due.slice(0,10)+'T00:00:00+08:00');
        at.setUTCHours(at.getUTCHours()+(e.day_hour??9)-day*24);
        trigger='TRIGGER;VALUE=DATE-TIME:'+stamp(at);
      }
      lines.push('BEGIN:VALARM','ACTION:DISPLAY','DESCRIPTION:'+text,trigger,'END:VALARM');
    }
    lines.push('END:VEVENT');
  }
  lines.push('END:VCALENDAR');
  return lines.map(fold).join('\r\n')+'\r\n';
}
function reminders(data){
  // The existing Shortcuts workflow matches by title, including the date and time.
  const counts=new Map();
  return data.items.filter(e=>e.today).map(e=>{
    const date=e.due.slice(0,10),time=e.due.slice(11,16);
    let label=time;
    if(e.mode==='day')label='整天';
    if(e.mode==='range'){
      const endDate=e.end.slice(0,10);
      label+='–'+(date===endDate?'':endDate+' ')+e.end.slice(11,16);
    }
    if(date!==data.date){
      const prefix=date<data.date?'逾期 '+date:date.slice(5)+' 到期';
      label=e.mode?prefix+' '+label:prefix;
    }
    const alertTime=e.mode==='day'?String(e.day_hour??9).padStart(2,'0')+':00':time;
    const name=data.date+'｜'+title(e)+'｜'+label;
    const count=(counts.get(name)??0)+1;
    counts.set(name,count);
    return {
      title:count===1?name:name+'（第'+count+'筆）',
      due:e.due+'+08:00',id:e.key,mode:e.mode??null,
      end:e.end?e.end+'+08:00':null,
      alert:data.date+'T'+alertTime+':00+08:00'
    };
  });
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
