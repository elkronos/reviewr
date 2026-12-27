// Exercise the static examples with a disposable Chrome profile and no network.
// Run from the repository root with Node 20 or later.
import {spawn} from "node:child_process";
import {mkdtempSync, writeFileSync, rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import assert from "node:assert/strict";
import {setTimeout as wait} from "node:timers/promises";
const tmp=mkdtempSync(join(tmpdir(),"reviewr-qa-"));
const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>
  ["PATH","TMPDIR","HOME","LANG","R_LIBS","USER","LOGNAME"].includes(k)));
const chrome=spawn(process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  ["--headless","--host-resolver-rules=MAP * ~NOTFOUND","--disable-sync","--disable-gpu","--disable-background-networking","--no-first-run",
   "--no-default-browser-check","--disable-extensions","--remote-debugging-pipe","--user-data-dir="+join(tmp,"browser")],
  {env,stdio:["ignore","ignore","ignore","pipe","pipe"]});
let ticket=0, buffer="", sessionId;
const pending=new Map(),errors=[];
chrome.stdio[4].setEncoding("utf8").on("data",chunk=>{
  buffer+=chunk;
  const parts=buffer.split("\0");
  buffer=parts.pop();
  for(const item of parts) {
    const v=JSON.parse(item);
    if(v.method==="Runtime.exceptionThrown"){errors.push(v.params.exceptionDetails.exception || v.params.exceptionDetails.text);console.error(JSON.stringify(v.params.exceptionDetails).slice(0,600));}
    if(pending.has(v.id)){pending.get(v.id)(v);pending.delete(v.id);}
  }
});
function call(method,params={}) {
  return new Promise((resolve,reject)=>{
    const id=++ticket;
    const timer=setTimeout(()=>reject(new Error("Timeout "+method)),8000);
    pending.set(id,v=>{clearTimeout(timer);v.error?reject(new Error(v.error.message)):resolve(v.result);});
    chrome.stdio[3].write(JSON.stringify({id,sessionId,method,params})+"\0");
  });
}
async function js(expression) {
  const got=await call("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true});
  if(got.exceptionDetails)throw new Error(got.exceptionDetails.exception.description);
  return got.result?.value;
}
async function until(expr){
  for(let i=0;i<140;i++){if(await js(expr))return;await wait(100);}
  throw new Error("Timed out waiting for "+expr);
}
async function screenshot(label){
  if(!process.env.QA_OUTPUT)return;
  const data=await call("Page.captureScreenshot",{format:"png"});
  writeFileSync(join(process.env.QA_OUTPUT,label+".png"),Buffer.from(data.data,"base64"));
}
async function resize(width){
  await call("Emulation.setDeviceMetricsOverride",{width,height:920,mobile:false,deviceScaleFactor:1});
  await wait(110);
  assert.equal(await js("document.documentElement.scrollWidth <= innerWidth"),true);
}

import {pathToFileURL} from 'node:url';
try {
 const t=await call("Target.createTarget",{url:"about:blank"});
 sessionId=(await call("Target.attachToTarget",{targetId:t.targetId,flatten:true})).sessionId;
 await call("Runtime.enable");await call("Page.enable");await call("Network.enable");
 await call('Network.emulateNetworkConditions',{offline:true,latency:0,downloadThroughput:0,uploadThroughput:0});
 const url=pathToFileURL(join(process.cwd(),"site","index.html")).href;
 await call("Page.navigate",{url});
 await until("document.readyState==='complete' && document.getElementById('reader')");
 const hit=async sel=>js('document.querySelector('+JSON.stringify(sel)+').click()');
 for (const width of [1280,768,375,320]){
   await resize(width);
   if(width===1280 || width===375) await screenshot('demo-'+width);
   await hit('#previous');assert.equal(await js('page1.hidden'),false);
   await hit('[data-cite]');assert.equal(await js('page2.hidden'),false);
   await hit('#back');assert(await js('document.activeElement.hasAttribute("data-cite")'));
   for(const v of ['verified','unsure','incorrect']) {
     await hit('[data-verdict='+v+']');assert(await js('answer.textContent.length>30'));
   }
   await hit('[data-section=edits]');await hit('#accept');assert(await js('document.querySelector("del").hidden'));
   await hit('#undo');await hit('#reject');assert(await js('document.querySelector("ins").hidden'));
   await hit('[data-section=workflow]');
   for(let i=0;i<5;i++){
     await hit('[data-step="'+i+'"]');
     assert.equal(await js('stepName.textContent'),['Plan','Gather','Screen','Extract','Draft'][i]);
     await resize(width);
   }
   await hit('#return');await hit('#reset');
   assert(await js('answer.textContent==="" && !document.querySelector("ins").hidden && !document.querySelector("del").hidden'));
   assert(await js('document.images[0].naturalWidth>0'));
   console.log("PASS example",width);
 }
 assert.deepEqual(errors,[]);
}finally{
 try {await call("Browser.close");}catch{}
 await wait(600); if(chrome.exitCode===null)chrome.kill();
 rmSync(tmp,{recursive:true,force:true,maxRetries:3});
}
