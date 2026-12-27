// Exercise the static examples with a disposable Chrome profile and no network.
// Run from the repository root with Node 20 or later.
import {spawn} from "node:child_process";
import {mkdtempSync, writeFileSync, rmSync} from "node:fs";
import {chromePipe} from "./chrome-pipe.mjs";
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
let sessionId;
const {call,connect,errors}=chromePipe(chrome,()=>sessionId);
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
 sessionId=await connect();
 await call("Runtime.enable");await call("Page.enable");await call("Network.enable");
 await call('Network.emulateNetworkConditions',{offline:true,latency:0,downloadThroughput:0,uploadThroughput:0});
 const url=pathToFileURL(join(process.cwd(),"site","index.html")).href;
 await call("Page.navigate",{url});
 await until("document.readyState==='complete' && document.getElementById('reader')");
 const element=sel=>"document.querySelector("+JSON.stringify(sel)+")";
 const hit=async sel=>{
   const node=element(sel);
   assert(await js(node+'?.getClientRects().length>0 && !'+node+'.matches(":disabled")'),sel+" must be available");
   await js(node+".click()");
 };
 const text=sel=>js(element(sel)+".textContent.trim()");
 const visible=sel=>js("!!"+element(sel)+"?.getClientRects().length");
 const disabled=sel=>js(element(sel)+'.matches(":disabled")');
 const fill=async(sel,value)=>js("(()=>{const n="+element(sel)+";n.value="+JSON.stringify(value)+';n.dispatchEvent(new Event("input",{bubbles:true}))})()');
 const fits=async()=>assert(await js('document.documentElement.scrollWidth<=innerWidth'),"Unexpected horizontal scrolling");
 const change=async id=>{
   const button='[data-section='+id+']';
   await hit(button);
   assert(await visible("#"+id));
   assert.equal(await js("location.hash"),"#"+id);
   assert.equal(await js('document.querySelectorAll("[data-section][aria-pressed=true]").length'),1);
   assert.equal(await js('document.querySelectorAll(".workbench > :not([hidden])").length'),2);
   await fits();
 };
 const capture=async label=>{
   if(!process.env.QA_OUTPUT)return;
   await js('document.getElementById("example").scrollIntoView()');
   await screenshot(label);
 };
 async function patchExample(width){
   await change("code");
   assert(await disabled("#approvePatch"));
   await hit("#checkPatch");
   assert.equal(await text("#testA"),"2 · Pass");
   assert.equal(await text("#testB"),"5 · Fail");
   assert(await disabled("#approvePatch"));
   assert.equal(await js('document.activeElement.id'),"tests");
   await capture("patch-fails-"+width);
   await hit("#chooseAgain");
   assert.equal(await js('document.activeElement.id'),"fileB");
   // Activate the focused checkbox using the keyboard, then exercise the other combinations.
   for(const type of ["keyDown","keyUp"])
     await call("Input.dispatchKeyEvent",{type,key:" ",code:"Space",windowsVirtualKeyCode:32});
   assert.equal(await js('document.getElementById("fileB").checked'),false);
   await hit("#fileB");
   await hit("#fileA");await hit("#checkPatch");
   assert.equal(await text("#testSummary"),"0 of 2 tests passed");
   assert(await disabled("#approvePatch"));
   await hit("#fileB");
   assert(await disabled("#checkPatch"));
   await hit("#fileA");await hit("#checkPatch");
   assert.equal(await text("#testB"),"3 · Pass");
   assert.equal(await text("#testSummary"),"2 of 2 tests passed");
   assert(!await disabled("#approvePatch"));
   await hit("#fileB");
   assert(await disabled("#approvePatch"),"Changing a selection invalidates approval");
   assert.equal(await text("#testB"),"Unchecked");
   await hit("#fileB");
   assert(await disabled("#approvePatch"),"Restoring the selection still needs a fresh check");
   await hit("#checkPatch");
   await capture("patch-passes-"+width);
   await hit("#approvePatch");
   assert(await disabled("#fileA") && await disabled("#checkPatch"));
   assert.equal(await text("#testSummary"),"Sample patch approved");
   await hit("#chooseAgain");
   assert(await disabled("#approvePatch") && !await disabled("#fileA"));
   assert.equal(await text("#selectedFiles"),"2 files selected");
   await fits();
 }
 async function metadataExample(width){
   await change("metadata");
   const submit='#record [type=submit]';
   await hit(submit);
   assert.match(await text("#recordMessage"),/Change a field/);
   await fill("#recordTitle","   ");await hit(submit);
   assert.equal(await js("document.activeElement.id"),"recordTitle");
   const custom="<em>Review & revise</em>";
   await fill("#recordTitle",custom);await hit(submit);
   assert.equal(await text("#fieldChanges ins"),custom);
   assert.equal(await js('document.querySelectorAll("#fieldChanges dt").length'),1);
   assert(!await visible("#fieldChanges em"));
   await hit("#editAgain");
   assert.equal(await js('document.getElementById("recordTitle").value'),custom);
   await hit("#copyRecord");await hit(submit);
   assert.equal(await js('document.querySelectorAll("#fieldChanges dt").length'),2);
   assert.equal(await js("document.activeElement.id"),"recordHeading");
   assert.match(await text("#reference"),/Harbor Library · Opening hours pilot/);
   await fits();await capture("metadata-"+width);
   await change("edits");
   assert(!await visible("#edits .saved-reference"),"A preview may not update the manuscript");
   await change("metadata");await hit("#saveRecord");await hit("#viewClaim");
   assert(await visible("#evidence .saved-reference"));
   assert.equal(await text("#evidence .saved-reference"),"Harbor Library · Opening hours pilot · p. 2");
   assert(await js('document.activeElement.hasAttribute("data-cite")'));
   assert(await js('document.querySelector("[data-verdict=incorrect]").getAttribute("aria-pressed")==="true"'));
   await change("edits");
   assert.equal(await text("#edits .saved-reference"),await text("#evidence .saved-reference"));
   assert(!await visible("#revision ins"),"Metadata must not change the edit decision");
   await change("metadata");await hit("#undoRecord");
   assert.match(await text("#reference"),/Harbour Library · Opening hours study/);
   assert(await js('Array.from(document.querySelectorAll(".saved-reference")).every(p=>p.hidden&&!p.textContent)'));
   await hit("#copyRecord");await hit(submit);await hit("#saveRecord");
   await fits();
 }
 assert(await js('Array.from(document.images).every(image=>image.naturalWidth>0)'));
 assert.equal(await js("document.querySelectorAll('[data-section]').length"),5);
 assert.match(await text(".intro"),/harnessr/);
 assert(!await js('document.querySelector(".intro").textContent.includes("Harbor")'));
 for (const width of [1280,830,768,375,320]){
   await resize(width);await js("scrollTo(0,0)");
   if(width===1280 || width===375) await screenshot('demo-'+width);
   await hit('#previous');assert.equal(await js('page1.hidden'),false);
   await hit('[data-cite]');assert.equal(await js('page2.hidden'),false);
   await hit('#back');assert(await js('document.activeElement.hasAttribute("data-cite")'));
   for(const v of ['verified','unsure','incorrect']) {
     await hit('[data-verdict='+v+']');assert(await js('answer.textContent.length>30'));
   }
   await hit('#toEdit');assert(await visible("#edits"));
   await change("edits");await hit('#accept');assert(await js('document.querySelector("del").hidden'));
   await hit('#undo');await hit('#reject');assert(await js('document.querySelector("ins").hidden'));
   await patchExample(width);
   await metadataExample(width);
   await change("workflow");
   for(let i=0;i<5;i++){
     await hit('[data-step="'+i+'"]');
     assert.equal(await js('stepName.textContent'),['Plan','Gather','Screen','Extract','Draft'][i]);
     await resize(width);
   }
   await hit('#return');await hit('#reset');
   assert(await js('answer.textContent==="" && !document.querySelector("ins").hidden && !document.querySelector("del").hidden'));
   assert(!await visible("#evidence .saved-reference"));
   assert(await js('document.images[0].naturalWidth>0'));
   console.log("PASS example",width,"claim, edit, code, metadata, workflow and reset");
 }
 // Use the public link fragments on a fresh page, including with JavaScript
 // initially running before the browser has made the linked panel visible.
 for(const id of ["code","metadata","evidence","edits","workflow"]){
   const previous=await js("performance.timeOrigin");
   await call("Page.navigate",{url:url+"?example="+id+"#"+id});
   await until("performance.timeOrigin!=="+previous+" && document.readyState==='complete' && "+element("#"+id)+"?.getClientRects().length>0");
   assert(await js(element("[data-section="+id+"]")+'.getAttribute("aria-pressed")==="true"'));
   await fits();
 }
 console.log("PASS direct links to all five examples");
 assert.deepEqual(errors,[]);
}finally{
 try {await call("Browser.close");}catch{}
 await wait(600); if(chrome.exitCode===null)chrome.kill();
 rmSync(tmp,{recursive:true,force:true,maxRetries:3});
}
