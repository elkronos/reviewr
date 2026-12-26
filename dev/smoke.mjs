// Offline browser smoke test. Starts a disposable server, project and browser profile.
// Requires Node 20+, local Chrome and the package's R dependencies.
import {spawn, execFileSync} from "node:child_process";
import {mkdtempSync, writeFileSync, rmSync, readFileSync, readdirSync} from "node:fs";
import {createServer} from "node:net";
import {tmpdir} from "node:os";
import {join} from "node:path";
import assert from "node:assert/strict";
import {setTimeout as wait} from "node:timers/promises";
const tmp=mkdtempSync(join(tmpdir(),"reviewr-qa-"));
const bind=createServer();
await new Promise(resolve=>bind.listen(0,"127.0.0.1",resolve));
const port=bind.address().port;
await new Promise(resolve=>bind.close(resolve));
const root=join(tmp,"projects");
const env=Object.fromEntries(Object.entries(process.env).filter(([k])=>
  ["PATH","TMPDIR","HOME","LANG","R_LIBS","USER","LOGNAME"].includes(k)));
const server=spawn("Rscript",["--vanilla","-e",
  'options(reviewr.assets=normalizePath("inst")); for(f in list.files("R",full.names=TRUE)) source(f);run_reviewr(Sys.getenv("QA_DIR"),as.integer(Sys.getenv("QA_PORT")),FALSE)'],
  {env:{...env,QA_DIR:root,QA_PORT:String(port)},stdio:["ignore","ignore","inherit"]});
const chrome=spawn(process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  ["--headless","--disable-sync","--disable-gpu","--disable-background-networking","--no-first-run",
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
async function click(selector){
  await until("document.querySelector("+JSON.stringify(selector)+")?.disabled===false");
  await js("document.querySelector("+JSON.stringify(selector)+").click()");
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
try{
  const url="http://127.0.0.1:"+port;
  for(let i=0;i<100;i++){try{if((await fetch(url)).ok)break;}catch{}await wait(100);}
  const t=await call("Target.createTarget",{url:"about:blank"});
  sessionId=(await call("Target.attachToTarget",{targetId:t.targetId,flatten:true})).sessionId;
  await call("Runtime.enable");await call("Page.enable");
  await call("Page.navigate",{url});
  await until('window.Shiny?.shinyapp?.isConnected() && document.activeElement.id==="question"');
  await resize(1200);await screenshot("home");
  await click("#example");
  await until('document.querySelector("#manual")');
  await click("#manual");await screenshot("plan");
  await js('document.querySelector(".discussion summary").click()');
  await click(".discussion button");
  await until('document.querySelector("#conversation").textContent.includes("3 files")');
  await js('document.querySelector(".discussion summary").click()');
  await click("#controls .primary");
  for(let i=0;i<3;i++){
    await until('document.querySelector("#phase").textContent.includes("Paused")');
    await click("#controls .primary");
    await until('!document.querySelector("#controls .primary:disabled")');
  }
  await until('document.querySelectorAll(".citation").length===2');
  await click(".citation");
  await until('document.querySelector("mark")');
  assert.match(await js('document.querySelector("mark").textContent'),/450 to 523/);
  await until('document.querySelector(".page-art img")?.naturalWidth>0 && document.querySelectorAll(".pdf-hit").length>5');
  await screenshot("quote");
  await js('document.querySelector("#verdict").value="verified";document.querySelector("#note").value="A note, line 1\\nLine 2 <literal>";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  await call("Page.reload");
  await until('document.querySelector("#flag-claim-1")?.textContent==="Verified"');
  await until('document.querySelector("#conversation")?.textContent.includes("3 files")');
  await click(".citation");await until('document.querySelector("#note")?.value.includes("<literal>")');
  await resize(390);await screenshot("mobile");
  await click("#companion .quiet");
  assert(await js('document.querySelector("#companion").hidden && document.activeElement.id==="open-claim-1"'));
  await click("#flow button:nth-child(3)");await until('document.querySelector("#document h2").textContent.includes("2 of 3")');
  await click("#controls .quiet");
  assert(await js('document.querySelectorAll(".citation").length===2'));
  const folder=join(root,readdirSync(root).find(x=>/^[0-9a-f]{20}$/.test(x)));
  const row=JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8"));
  assert.equal(row.status,"verified");assert.equal(row.notes,"A note, line 1\nLine 2 <literal>");
  await click("#new");await until('!document.querySelector("#welcome").hidden');
  // Test a separate two-page PDF and a citation pointing to page two.
  const pdf=join(tmp,"paper.pdf");
  execFileSync("Rscript",["--vanilla","-e",'pdf(Sys.getenv("OUT"));plot.new();text(.5,.5,"Footnotes only.");plot.new();text(.5,.5,"Weekend visits reached 126.");dev.off()'],{env:{...env,OUT:pdf}});
  const doc=await call("DOM.getDocument");
  const input=await call("DOM.querySelector",{nodeId:doc.root.nodeId,selector:"#papers"});
  await call("DOM.setFileInputFiles",{nodeId:input.nodeId,files:[pdf]});
  await until('document.querySelector("#filenames").textContent.includes("paper.pdf")');
  await js('const q=document.getElementById("question");q.value="How many weekend visits?";q.dispatchEvent(new Event("input"))');
  await click("#plan");await until('document.querySelector("#manual") && !document.querySelector("#project").hidden');
  await click("#controls .primary");
  await until('document.querySelector(".citation")?.textContent.includes("p. 2")');
  await click(".citation");await until('document.querySelector("mark")?.textContent.includes("126")');
  await until('document.querySelector(".page-art img")?.naturalWidth>0 && document.querySelectorAll(".pdf-hit").length===4');
  // A page that fits the viewport needs no scrolling. The highlight must be visible either way.
  assert(await js(`(()=>{const hit=document.querySelector(".pdf-hit").getBoundingClientRect();
    const view=document.querySelector(".viewport").getBoundingClientRect();
    return hit.width>0 && hit.top>=view.top && hit.bottom<=view.bottom && hit.left>=view.left && hit.right<=view.right;})()`));
  await resize(1200);await screenshot("pdf");
  await click("#zoom");
  assert(await js('document.querySelector(".viewport").scrollTop>0'));
  await click("#mode");
  assert(await js('document.querySelector(".page-art").hidden && !document.querySelector(".page").hidden'));
  await click("#mode");
  await click('button[aria-label="Previous page"]');
  await until('document.querySelector(".page")?.textContent.includes("Footnotes")');
  await click("#companion .bar .quiet");
  await until('document.querySelector("mark")?.textContent.includes("126")');
  await js('const num=document.querySelector(".page-number");num.value="1";num.dispatchEvent(new Event("change"))');
  await until('document.querySelector(".page")?.textContent.includes("Footnotes") && !document.querySelector(".pdf-hit")');
  await click('button[aria-label="Next page"]');
  await until('document.querySelector(".pdf-hit")');
  await resize(320);await resize(1050);
  assert.deepEqual(errors,[]);
  console.log("PASS  scripted conversation, stages, source, saved review, reopen, focus, JSONL, PDF upload and page return");
} catch(err){
  console.error(errors);
  console.error((await js("document.body?.innerText"))?.slice(0,1000));
  throw err;
} finally {
  chrome.kill();server.kill();
  await wait(500);
  rmSync(tmp,{force:true,recursive:true,maxRetries:3});
}
