function clean(v){return typeof v==="string"?v.trim():"";}

function normalized(v){return clean(v).toLowerCase();}

function obj(v){return v&&typeof v==="object"&&!Array.isArray(v)?v:{};}

function display(name,email,fallback){return clean(name)||clean(email)||fallback;}

function emailValid(v){return v.length<=254&&/^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?\.[a-z]{2,}$/i.test(v)&&!v.includes("..");}

function safeLine(v,max=160){return clean(v).replace(/[\x00-\x1f\x7f]+/g," ").slice(0,max);}

function money(cents,currency){return (currency==="EUR"?"€":currency==="GBP"?"£":currency+" ")+(cents/100).toFixed(2);}

function decodeValue(v){
 if("stringValue" in v)return v.stringValue;
 if("integerValue" in v)return Number(v.integerValue);
 if("doubleValue" in v)return v.doubleValue;
 if("booleanValue" in v)return v.booleanValue;
 if("timestampValue" in v)return v.timestampValue;
 if("nullValue" in v)return null;
 if("mapValue" in v)return decodeFields(v.mapValue.fields||{});
 if("arrayValue" in v)return (v.arrayValue.values||[]).map(decodeValue);
 return null;
}

function decodeFields(fields){return Object.fromEntries(Object.entries(fields||{}).map(([k,v])=>[k,decodeValue(v)]));}

function buildRoster(trip,claims){
 const profiles=obj(trip.memberProfiles), owner=clean(trip.userId), op=obj(profiles[owner]);
 const ownerEmail=claims.sub===owner?clean(claims.email)||clean(op.email)||clean(trip.ownerEmail):clean(op.email)||clean(trip.ownerEmail);
 const ownerName=display(claims.sub===owner?claims.name||op.name||trip.ownerName:op.name||trip.ownerName,ownerEmail,"Trip owner");
 const members=[{id:owner,name:ownerName,email:ownerEmail,accountUid:owner,active:true,owner:true,aliases:new Set()}];
 const matches=(m,id)=>m.id===id||m.aliases.has(id);
 for(const raw of Array.isArray(trip.budgetMembers)?trip.budgetMembers:[]){
  const item=obj(raw),id=clean(item.id),email=clean(item.email);
  if(!id||members.some(m=>matches(m,id)))continue;
  members.push({id,name:display(item.name,email,"Tripmate"),email,accountUid:null,active:true,owner:false,aliases:new Set()});
 }
 const active=obj(trip.collaborators),historical=obj(trip.collaboratorBudgetMembers);
 for(const uid of new Set([...Object.keys(active),...Object.keys(historical)])){
  if(!uid||uid===owner)continue;
  const live=Object.hasOwn(active,uid)&&active[uid]&&typeof active[uid]==="object"?active[uid]:null;
  const saved=obj(historical[uid]), profile=live?obj(profiles[uid]):{};
  const previousEmail=clean(live?.email??saved.email);
  const email=claims.sub===uid?clean(claims.email)||clean(profile.email)||previousEmail:clean(profile.email)||previousEmail;
  const name=display(claims.sub===uid?claims.name||profile.name||live?.name||saved.name:profile.name||live?.name||saved.name,email,"Tripmate");
  const index=members.findIndex(m=>matches(m,uid)||(!m.owner&&email&&(normalized(m.email)===normalized(email)||(previousEmail&&normalized(m.email)===normalized(previousEmail)))));
  if(index>=0){
   const prev=members[index];
   members[index]={id:prev.id,name:name===email&&prev.name!==email?prev.name:name,email:email||prev.email,accountUid:uid,active:!!live,owner:false,aliases:new Set([...prev.aliases,uid])};
  }else members.push({id:uid,name,email,accountUid:uid,active:!!live,owner:false,aliases:new Set()});
 }
 return members;
}

function buildEmails(trip,expense,claims,from){
 const roster=buildRoster(trip,claims);
 const find=id=>roster.find(m=>m.id===id||m.aliases.has(id));
 const payer=find(expense.paidByMemberId??expense.paidByUid);
 const amount=expense.amount??expense.amountEUR;
 const cents=Math.round(Number(amount)*100);
 const currency=clean(expense.currency)||"EUR";
 if(!payer||typeof amount!=="number"||!Number.isSafeInteger(cents)||cents<=0||cents>10000000000||!/^[A-Z]{3}$/.test(currency)||!Array.isArray(expense.splitMemberIds))return [];
 const ids=[...new Set(expense.splitMemberIds.filter(id=>typeof id==="string"))];
 if(!ids.length||ids.length>100||ids.some(id=>!find(id)))return [];
 const shares=new Map(),base=Math.floor(cents/ids.length),remainder=cents%ids.length;
 ids.forEach((id,i)=>{const member=find(id);shares.set(member.id,(shares.get(member.id)||0)+base+(i<remainder?1:0));});
 const paid=new Set((Array.isArray(expense.settledMemberIds)?expense.settledMemberIds:[]).map(id=>find(id)?.id));
 const tripTitle=safeLine(trip.title)||"Trip to "+(safeLine(trip.city)||safeLine(trip.destination).split(",")[0].trim()||"your destination");
 const expenseTitle=safeLine(expense.title,200)||"Expense";
 const payerName=safeLine(payer.name,100)||"The original payer";
 const senderName=safeLine(claims.name,100)||safeLine(roster.find(m=>m.accountUid===claims.sub)?.name,100)||"Your travelmate";
 const senderEmail=normalized(claims.email);
 const accountEmails=new Set(roster.filter(m=>m.accountUid).map(m=>normalized(m.email)));
 accountEmails.add(senderEmail);
 const seen=new Set(), emails=[];
 for(const m of roster){
  const address=normalized(m.email),due=shares.get(m.id)||0;
  if(!m.active||m.owner||m.accountUid||m.id===payer.id||paid.has(m.id)||due<=0||!emailValid(address)||accountEmails.has(address)||seen.has(address))continue;
  seen.add(address);
  const share=money(due,currency),first=safeLine(m.name,100).split(/\s+/)[0]||"there";
  const summary=payer.accountUid===claims.sub?
   "I covered the expense, so your remaining balance for this expense is "+share+".":
   payerName+" covered the expense, so your remaining balance for this expense is "+share+", payable to "+payerName+".";
  emails.push({from,to:[address],subject:"Expense update – "+tripTitle,text:[
   "Hi "+first+"! 👋","","Here's a quick expense update from our trip: "+tripTitle+".","",
   "Expense: "+expenseTitle,"Total amount: "+money(cents,currency),"Split between: "+shares.size+" people","Your share: "+share,"",
   summary,"","Thanks! ",senderName,"Sent from Waypoint – Smart Travel Planner"
  ].join("\n"),...(emailValid(senderEmail)&&claims.email_verified===true?{reply_to:senderEmail}:{})});
 }
 return emails;
}

function authorized(trip,claims){return trip.userId===claims.sub||(
 Array.isArray(trip.collaboratorIds)&&trip.collaboratorIds.includes(claims.sub)&&
 (trip.tripmateAccess??"edit")==="edit"&&obj(obj(trip.collaborators)[claims.sub]).role==="edit"&&trip.expenseAccess==="edit");}

function response(status,code,extra={}){return new Response(JSON.stringify({code,...extra}),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store","Access-Control-Allow-Origin":"*","Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"Authorization, Content-Type"}});}

function tokenClaims(token,project){
 try{
  const part=token.split(".")[1];if(!part)return null;
  const payload=part.replace(/-/g,"+").replace(/_/g,"/");
  const claims=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(payload.padEnd(Math.ceil(payload.length/4)*4,"=")),c=>c.charCodeAt(0))));
  return claims.aud===project&&claims.iss==="https://securetoken.google.com/"+project&&typeof claims.sub==="string"&&claims.sub.length>0&&claims.exp>Date.now()/1000?claims:null;
 }catch{return null;}
}

async function firestoreGet(env,token,path){
 const url="https://firestore.googleapis.com/v1/projects/"+env.FIREBASE_PROJECT_ID+"/databases/(default)/documents/"+path;
 const result=await fetch(url,{headers:{Authorization:"Bearer "+token},signal:AbortSignal.timeout(8000)});
 if(!result.ok)return {status:result.status};
 return {status:200,data:decodeFields((await result.json()).fields)};
}

async function hash(value){return Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(value)))).map(b=>b.toString(16).padStart(2,"0")).join("");}

async function handle(request,env){
 const url=new URL(request.url);
 if(url.pathname!=="/api/expense-email")return response(404,"not_found");
 // A public, non-sensitive readiness check for local setup.
 if(request.method==="GET")return response(200,"ready",{
   configured:!!(env.RESEND_API_KEY&&env.EMAIL_FROM&&env.DB&&env.FIREBASE_PROJECT_ID)
 });
 if(request.method==="OPTIONS")return response(200,"options");
 if(request.method!=="POST")return response(405,"method_not_allowed");
 if(!env.RESEND_API_KEY||!env.EMAIL_FROM||!env.DB||!env.FIREBASE_PROJECT_ID)return response(503,"not_configured");
 const token=(request.headers.get("Authorization")||"").match(/^Bearer ([A-Za-z0-9_.-]+)$/)?.[1];
 if(!token||token.length>12000)return response(401,"unauthenticated");
 const claims=tokenClaims(token,env.FIREBASE_PROJECT_ID);
 if(!claims)return response(401,"unauthenticated");
 let input;
 try{const text=await request.text();if(text.length>1024)return response(413,"invalid_request");input=JSON.parse(text);}catch{return response(400,"invalid_request");}
 const tripId=input?.tripId,expenseId=input?.expenseId;
 if(typeof tripId!=="string"||typeof expenseId!=="string"||! /^[A-Za-z0-9_-]{1,128}$/.test(tripId)||! /^[A-Za-z0-9_-]{1,128}$/.test(expenseId))return response(400,"invalid_request");
 // Firestore verifies the Firebase ID token cryptographically and enforces its rules.
 // Do not trust the decoded claims until both authenticated reads succeed.
 const [tripResult,expenseResult]=await Promise.all([firestoreGet(env,token,"trips/"+tripId),firestoreGet(env,token,"trips/"+tripId+"/expenses/"+expenseId)]);
 if(tripResult.status!==200||expenseResult.status!==200){
  if([401,403,404].includes(tripResult.status)||[401,403,404].includes(expenseResult.status))return response(403,"forbidden");
  return response(503,"firestore_unavailable");
 }
 const trip=tripResult.data,expense=expenseResult.data;
 if(!authorized(trip,claims)||expense.createdByUid!==claims.sub)return response(403,"forbidden");
 if(claims.email_verified!==true||!emailValid(normalized(claims.email)))return response(403,"verify_email");
 const now=Math.floor(Date.now()/1000),created=Date.parse(expense.createdAt)/1000;
 if(!Number.isFinite(created)||created>now+60||created<now-23*3600)return response(409,"expired_expense");
 const emails=buildEmails(trip,expense,claims,env.EMAIL_FROM);
 if(!emails.length)return response(200,"accepted",{count:0});
 if(emails.length>20)return response(429,"too_many_recipients");
 const key=await hash(JSON.stringify([env.FIREBASE_PROJECT_ID,tripId,expenseId]));
 const payload=JSON.stringify(emails),payloadHash=await hash(payload);
 const ownerHash=await hash(String(trip.userId)),senderHash=await hash(claims.sub);
 const day=Math.floor(now/86400)*86400;
 // An atomic claim limits the sender and trip owner to 20 recipients per UTC day.
 // The global limit is 100. No recipient address or email body is stored in D1.
 const inserted=await env.DB.prepare(`INSERT OR IGNORE INTO expense_mail
 (id,owner_hash,sender_hash,payload_hash,recipient_count,created_at,attempt_at,attempts,status)
 SELECT ?,?,?,?,?,?,?,1,'pending'
 WHERE (SELECT COALESCE(SUM(recipient_count),0) FROM expense_mail WHERE owner_hash=? AND created_at>=?)+?<=20
 AND (SELECT COALESCE(SUM(recipient_count),0) FROM expense_mail WHERE sender_hash=? AND created_at>=?)+?<=20
 AND (SELECT COALESCE(SUM(recipient_count),0) FROM expense_mail WHERE created_at>=?)+?<=100`)
 .bind(key,ownerHash,senderHash,payloadHash,emails.length,now,now,ownerHash,day,emails.length,senderHash,day,emails.length,day,emails.length).run();
 if(!inserted.meta.changes){
  const old=await env.DB.prepare("SELECT * FROM expense_mail WHERE id=?").bind(key).first();
  if(!old)return response(429,"daily_limit");
  if(old.status==="accepted")return response(200,"accepted",{count:old.recipient_count});
  if(old.payload_hash!==payloadHash||old.created_at<now-23*3600)return response(409,"changed_or_expired");
  if(old.attempts>=3)return response(503,"retry_limit");
  const claim=await env.DB.prepare("UPDATE expense_mail SET status='pending',attempt_at=?,attempts=attempts+1 WHERE id=? AND status!='accepted' AND attempt_at<=? AND attempts<3")
   .bind(now,key,now-60).run();
  if(!claim.meta.changes)return response(202,"pending");
 }
 // Resend's batch idempotency key protects against ambiguous network failures.
 // Retrying requires the identical payload and remains within its 24h window.
 try{
  const result=await fetch("https://api.resend.com/emails/batch",{method:"POST",headers:{Authorization:"Bearer "+env.RESEND_API_KEY,"Content-Type":"application/json","Idempotency-Key":"waypoint-expense/"+key},body:payload,signal:AbortSignal.timeout(12000)});
  if(!result.ok){
   console.log("[expense-email] Resend HTTP",result.status);
   await env.DB.prepare("UPDATE expense_mail SET status='failed' WHERE id=? AND status!='accepted'").bind(key).run();
   return response(503,"provider_rejected");
  }
  const data=await result.json();
  if(!Array.isArray(data.data)||data.data.length!==emails.length)return response(503,"unknown_status");
  await env.DB.prepare("UPDATE expense_mail SET status='accepted' WHERE id=?").bind(key).run();
  return response(200,"accepted",{count:emails.length});
 }catch{
  // An interrupted request may already have been accepted by Resend.
  // Leave the claim pending; retries use the same idempotency key.
  return response(503,"unknown_status");
 }
}

export { buildEmails, buildRoster, authorized, decodeFields };
export default {
 async fetch(request,env){
  try {
   const result=await handle(request,env);
   const data=await result.clone().json();
   console.log("[expense-email]",request.method,result.status,data.code);
   return result;
  } catch {
   console.log("[expense-email] service_unavailable");
   return response(503,'service_unavailable');
  }
 }
};
