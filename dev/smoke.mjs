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
async function reload(){
  const prev=await js("performance.timeOrigin");
  await call("Page.reload");
  await until("performance.timeOrigin!=="+prev+" && document.readyState==='complete' && window.Shiny?.shinyapp?.isConnected()");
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
  // This text selection must survive a change of layout, a source and a step.
  await click("#expand");
  await until('document.querySelector("#flow").classList.contains("expanded")');
  await screenshot("workflow");
  assert.match(await js('document.querySelector("#step-3").getAttribute("aria-label")'),/2 of 3/);
  await click("#larger");await click("#fit");
  await js('document.querySelector("#step-2").focus()');
  await call("Input.dispatchKeyEvent",{type:"keyDown",key:"ArrowRight",code:"ArrowRight"});
  assert.equal(await js('document.activeElement.id'),"step-3");
  await click("#expand");
  await js('const para=document.getElementById("text-claim-1").firstChild;window.getSelection().setBaseAndExtent(para,1,para,23);window.scrollTo(0,76)');
  const selectedText=await js("String(window.getSelection())");
  const draftY=await js("scrollY");
  assert(selectedText.length===22 && draftY>0);
  await click(".citation");
  await until('document.querySelector("mark")');
  assert.match(await js('document.querySelector("mark").textContent'),/450 to 523/);
  await until('document.querySelector(".page-art img")?.naturalWidth>0 && document.querySelectorAll(".pdf-hit").length>5');
  await screenshot("quote");
  // The last click wins even when the earlier page has not arrived yet.
  await js('document.querySelector("#open-claim-2").click();document.querySelector("#open-claim-1").click()');
  await until('!document.getElementById("companion").hasAttribute("aria-busy")');
  assert.equal(await js('document.querySelector("#companion h2").textContent'),"Harbor.pdf");
  await js('document.querySelector("#prevPage").click();document.querySelector("#open-claim-1").click()');
  await until('!document.getElementById("companion").hasAttribute("aria-busy")');
  assert.equal(await js('document.querySelector("#pageNumber").value'),"2");

  await click("#prevPage");
  await until('document.querySelector("#pageNumber")?.value==="1"');
  await click("#linkResult");
  assert.equal(await js('document.querySelector("#linkResult").textContent'),"Unlink result");
  await click("#goQuote");
  await until('document.querySelector("#pageNumber")?.value==="2"');
  await click("#goResult");
  await until('document.querySelector("#pageNumber")?.value==="1"');
  await click("#zoom");
  await js('document.querySelector("#sourcePage").scrollTo(96,143)');
  await wait(120);
  await click("#step-3");
  await until('document.querySelector("#companion").hidden && document.querySelector("#controls .quiet").textContent.includes("claim 1")');
  await click("#controls .quiet");
  await until('!document.querySelector("#companion").hidden && document.querySelector("#pageNumber").value==="1"');
  assert.deepEqual(await js('[document.querySelector("#sourcePage").scrollLeft,document.querySelector("#sourcePage").scrollTop]'),[96,143]);
  await click("#nextClaim");await until('document.querySelector("#companion h2").textContent==="Maple.txt"');
  assert.equal(await js('document.querySelector("#note").value'),"");
  await click("#previousClaim");
  await until('document.querySelector("#companion h2").textContent==="Harbor.pdf" && !document.querySelector("#goResult").hidden');
  await click("#goResult");await until('document.querySelector("#pageNumber").value==="1"');
  await click("#zoom");
  await js('document.querySelector("#sourcePage").scrollTo(96,143)');
  await js('document.querySelector("#verdict").value="verified";document.querySelector("#note").value="A note, line 1\\nLine 2 <literal>";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  await reload();
  await until('document.querySelector("#flag-claim-1")?.textContent==="Verified"');
  await until('document.querySelector("#conversation")?.textContent.includes("3 files")');
  await until('document.querySelector("#note")?.value.includes("<literal>")');
  assert.deepEqual(await js('[document.querySelector("#pageNumber").value,document.querySelector("#sourcePage").scrollLeft,document.querySelector("#sourcePage").scrollTop,document.querySelector("#zoom").textContent]'),["1",96,143,"Fit page"]);
  assert.equal(await js('document.querySelector("#linkResult").textContent'),"Unlink result");
  await click("#goQuote");
  await until('document.querySelector("#pageNumber").value==="2"');
  await click("#zoom");
  await click("#backToDraft");
  assert.equal(await js('document.activeElement.id'),"open-claim-1");
  assert.equal(await js("String(window.getSelection())"),selectedText);
  assert.equal(await js("scrollY"),draftY);
  await click(".citation");await until('document.querySelector("#note")?.value.includes("<literal>")');
  await js('document.querySelector("#note").value="Pending local note";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#nextClaim");
  await until('document.querySelector("#companion h2").textContent==="Maple.txt"');
  assert.equal(await js('document.querySelector("#note").value'),"");
  await click("#previousClaim");await until('document.querySelector("#note")?.value==="Pending local note"');
  await js('document.querySelector("#note").value="A note, line 1\\nLine 2 <literal>";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");
  await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  await resize(390);await screenshot("mobile");
  assert(await js('document.querySelector(".compact-quote").offsetHeight>0'));
  await click("#companion .quiet");
  assert(await js('document.querySelector("#companion").hidden && document.activeElement.id==="open-claim-1"'));
  await click("#flow button:nth-child(3)");await until('document.querySelector("#document h2").textContent.includes("2 of 3")');
  await click("#controls .quiet");
  assert(await js('document.querySelectorAll(".citation").length===2'));
  const folder=join(root,readdirSync(root).find(x=>/^[0-9a-f]{20}$/.test(x)));
  const row=JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8"));
  assert.equal(row.context.result_page,1);assert.equal(row.context.page,2);
  assert.equal(row.status,"verified");assert.equal(row.notes,"A note, line 1\nLine 2 <literal>");
  // Edits backed up in SQLite must not become human decisions during recovery.
  await click(".citation");
  await until('document.querySelector("#note")?.value.includes("<literal>")');
  await js('document.querySelector("#note").value="Unfinished note";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await until('document.querySelector("#companion [role=status]")?.textContent.includes("Draft saved")');
  assert(!readFileSync(join(folder,"reviews.jsonl"),"utf8").includes("Unfinished note"));
  assert(!await js('JSON.stringify(localStorage).includes("Unfinished note")'));
  await reload();
  await until('document.querySelector(".recovery .stored-note")?.textContent==="Unfinished note"');
  assert.notEqual(await js('document.querySelector("#note").value'),"Unfinished note");
  await click(".recovery button");
  await until('document.querySelector("#note").value==="Unfinished note"');
  await click("#save");await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  assert.equal(JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8")).notes,"Unfinished note");
  // Another window updates this review. A stale save must bring up both copies.
  const first=sessionId;
  sessionId=undefined;
  const other=await call("Target.createTarget",{url:"about:blank"});
  sessionId=(await call("Target.attachToTarget",{targetId:other.targetId,flatten:true})).sessionId;
  await call("Runtime.enable");await call("Page.enable");await call("Page.navigate",{url});
  await until('document.querySelector("#note")?.value==="Unfinished note"');
  await js('document.querySelector("#note").value="Second window";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");
  await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  sessionId=undefined;
  await call("Target.closeTarget",{targetId:other.targetId});
  sessionId=first;
  await js('document.querySelector("#note").value="My original window";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");
  await until('document.querySelector(".conflict .stored-note")?.textContent==="Second window"');
  assert.equal(await js('document.querySelector("#note").value'),"My original window");
  assert.equal(JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8")).notes,"Second window");
  await click(".conflict button:last-child");await click("#save");
  await until('document.querySelector("#flag-claim-1").textContent==="Verified"');
  assert.equal(JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8")).notes,"My original window");
  await click("#step-3");
  await until('document.querySelector("#controls .quiet")?.textContent.includes("claim 1")');
  await wait(170);
  await reload();
  await until('document.querySelector("#step-3")?.getAttribute("aria-current")==="step"');
  await js('document.getElementById("step-3").focus()');
  await call("Input.dispatchKeyEvent",{type:"keyDown",key:"Escape",code:"Escape"});
  await until('document.querySelector("#note")?.value==="My original window" && !document.querySelector("#companion").hidden');
  assert.equal(await js('document.querySelectorAll("#companion").length'),1);
  // Tools must leave the selected source mounted. No action runs an external task.
  await resize(1160);await click("#tools");
  await until('document.getElementById("utility").open');
  await screenshot("tools");
  await click("#attempts");
  await until('document.querySelectorAll("#toolsContent .tool-item").length===4');
  assert(await js('document.querySelector("#toolsContent").textContent.includes("Attempt 4 · complete")'));
  await click("#toolsBack");await click("#coding");
  await until('document.querySelectorAll("#utility .round").length===2');
  assert(await js('document.querySelector(".attempt-info").textContent.includes("1 passed.")'));
  await click(".round");
  assert(await js('document.querySelector(".attempt-info").textContent.includes("1 failed")'));
  await screenshot("replay");
  await resize(340);await screenshot("replay-narrow");await resize(1100);
  const upload=async (selector,file)=>{
    const doc=await call("DOM.getDocument");
    const input=await call("DOM.querySelector",{nodeId:doc.root.nodeId,selector});
    await call("DOM.setFileInputFiles",{nodeId:input.nodeId,files:[file]});
  };
  const logFile=join(tmp,"result.json");
  writeFileSync(logFile,JSON.stringify({run_id:"sample",status:"failed",calls:7,rounds:[
    {round:1,step:3,verdict:"failed",fails:1,detail:"Excluded private field"}],final_text:"Private prompt"}));
  await upload("#codingFile",logFile);
  await until('document.querySelector("#toolsContent").textContent.includes("7 calls")');
  assert(!await js('document.querySelector("#toolsContent").textContent.includes("Private prompt")'));
  assert(!await js('document.querySelector("#toolsContent").textContent.includes("Excluded private field")'));
  await click("#toolsBack");await click("#archives");
  await until('document.querySelector("#chooseReader")');
  const legacy=join(tmp,"reviews.sqlite3");
  const legacyRow={project:"Earlier",kind:"finding",item_id:"F1",notes:"An earlier note",source_version:"old",
    context:{text:"A comparison",quote_page:2,result_page:1},revision:1,status:"verified"};
  execFileSync("sqlite3",["-init","/dev/null",legacy,
    "CREATE TABLE metadata(project TEXT,store_id TEXT); INSERT INTO metadata VALUES('Earlier','example');"+
    "CREATE TABLE history(kind TEXT,item_id TEXT,revision INTEGER,record TEXT);"+
    "INSERT INTO history VALUES('finding','F1',1,'"+JSON.stringify(legacyRow)+"');"]);
  const beforeImport=readFileSync(legacy);
  await upload("#legacyFile",legacy);
  await until('document.querySelector("#toolsContent .record")');
  assert(beforeImport.equals(readFileSync(legacy)));
  assert(await js('document.querySelector(".record").textContent.includes("An earlier note")'));
  await js('document.querySelector("#archiveFilter").value="absent";document.querySelector("#archiveFilter").dispatchEvent(new Event("input"))');
  assert.equal(await js('document.querySelectorAll("#toolsContent .record").length'),0);
  await click("#toolsDone");
  assert.equal(await js('document.querySelector("#note").value'),"My original window");
  await click("#tools");await click("#backups");await click("#snapshot");
  await until('document.getElementById("toolsMsg").textContent.includes("saved and verified")');
  await screenshot("backups");
  await click(".restore");await click("#openCopy");
  await until('document.getElementById("phase").textContent.includes("Restored copy")');
  await click(".citation");
  await until('document.querySelector("#note")?.value==="My original window"');
  assert.equal(await js('document.querySelector("#goResult").textContent'),"View result · p. 1");
  assert.equal(readdirSync(root).filter(n=>/^[0-9a-f]{20}$/.test(n)).length,2);
  console.log("PASS  run history, replay, safe result summary, reader import, verified backup and restored copy");
  async function choose(id,value) {
    await until('document.getElementById('+JSON.stringify(id)+')?.disabled===false');
    await js('((s)=>{s.value='+JSON.stringify(value)+';s.dispatchEvent(new Event("change"))})(document.getElementById('+JSON.stringify(id)+'))');
  }
  await click("#prevPage");
  await until('document.getElementById("pageNumber").value==="1"');
  await choose("reviewType","finding");
  await until('document.getElementById("reviewType")?.value==="finding"');
  assert.equal(await js('document.querySelector("#pageNumber").value'),"1");
  assert.equal(await js('document.querySelector("#note").value'),"");
  assert.equal(await js('document.querySelector("#verdict").value'),"unreviewed");
  await choose("verdict","incorrect");
  await js('document.querySelector("#note").value="Separate finding";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");await until('document.querySelector("#flag-finding-1").textContent==="Incorrect"');
  await click("#undo");await until('document.querySelector("#flag-finding-1").textContent==="Unreviewed"');
  await js('document.querySelector("#versions").open=true');
  await click("#versions .decision-row button");
  await until('document.querySelector("#note").value==="Separate finding" && document.querySelectorAll(".decision-row").length===3');
  await reload();
  await until('document.querySelector("#note")?.value==="Separate finding"');
  assert.equal(await js('document.querySelector("#reviewType").value'),"finding");
  await choose("reviewType","claim");
  await until('document.querySelector("#note")?.value==="My original window"');
  await choose("reviewType","finding");
  await until('document.querySelector("#note")?.value==="Separate finding"');
  await click("#backToDraft");
  await choose("filter","flagged");
  assert.equal(await js('document.querySelectorAll(".citation").length'),1);
  await click("#tools");await click("#references");await click("#edit-1");
  await until('document.getElementById("ref-year")');
  await js('document.querySelector("#ref-year").value="2022";document.querySelector("#ref-reason").value="Checked publication year"');
  await click("#preview");
  await until('document.querySelector(".field-change .new-value")?.textContent==="2022"');
  assert(await js('document.querySelector("#toolsContent").textContent.includes("One linked passage")'));
  await resize(360);
  assert(await js('document.querySelector("#utility").scrollWidth<=document.querySelector("#utility").clientWidth'));
  await screenshot("correction");await resize(1200);
  await click("#correct");await until('document.querySelector(".citation").textContent.includes("2022")');
  await click("#toolsDone");
  await click("#tools");await click("#exportEvidence");
  assert.equal(await js('document.querySelector("#includeNotes").checked'),false);
  await click("#makeExport");await until('document.querySelector("#downloadZip")');
  const exportPath=join(root,await js('document.querySelector("#toolsContent pre").textContent'));
  const record=JSON.parse(execFileSync("Rscript",["--vanilla","dev/read-export.R",exportPath,"kind=finding","status=incorrect"],{env,encoding:"utf8"}));
  assert.equal(record.item_id,"finding-1");
  assert.equal(record.notes,undefined);
  const archive=await js('fetch(document.querySelector("#exportDownload").href).then(async r=>Array.from(new Uint8Array(await r.arrayBuffer()).slice(0,4)))');
  assert.deepEqual(archive,[80,75,3,4]);
  await click("#toolsDone");
  await click(".citation");await until('document.querySelector("#note")?.value==="Separate finding"');
  await choose("verdict","verified");
  await click("#save");await until('document.querySelector("#flag-finding-1").textContent==="Verified"');
  await click("#backToDraft");
  assert.equal(await js('document.querySelectorAll(".citation").length'),1);
  await click("#refreshFilter");
  assert.equal(await js('document.querySelectorAll(".citation").length'),0);
  await choose("filter","all");
  assert.equal(await js('document.querySelectorAll(".citation").length'),2);
  await click("#tools");await click("#allowance");
  await until('document.getElementById("budgetCap")');
  await js('document.getElementById("budgetCap").value="2.00"');await click("#setCap");
  await choose("purpose","chat");
  await js('document.getElementById("estimate").value="1.25"');await click("#reserve");
  await until('document.getElementById("finalCost")');
  await click("#toolsDone");await reload();
  await until('document.querySelector("#reviewKind")?.value==="finding"');
  await click("#tools");await click("#allowance");await until('document.getElementById("finalCost")');
  assert(await js('document.getElementById("toolsContent").textContent.includes("for chat")'));
  await js('document.getElementById("finalCost").value="0.95"');await click("#settle");
  await until('document.querySelector(".money-row")?.textContent.includes("$1.05")');
  await click("#toolsDone");
  console.log("PASS  independent judgments, history, queue, citations, ZIP, external JSONL reader and simulated spending");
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
  await resize(320);await click("#expand");await resize(320);await js('document.getElementById("flow").scrollIntoView()');await screenshot("list");await click("#expand");await resize(1050);
  await click("#new");await until('!document.querySelector("#welcome").hidden');
  const setPapers=async files=>{
    const {root:page}=await call("DOM.getDocument");
    const {nodeId}=await call("DOM.querySelector",{nodeId:page.nodeId,selector:"#papers"});
    await call("DOM.setFileInputFiles",{nodeId,files});
  };
  const batch=[];
  for(let i=1;i<=11;i++){
    const path=join(tmp,"Paper "+i+".txt");
    writeFileSync(path,"Weekend visits reached "+(500+i)+" visitors."+(i===11?"\n"+"x".repeat(11*1024*1024):""));
    batch.push(path);
  }
  const duplicate=join(tmp,"Same contents.txt");
  writeFileSync(duplicate,readFileSync(batch[0]));
  await js('document.getElementById("question").value="Weekend visits?";document.getElementById("question").dispatchEvent(new Event("input"))');
  await setPapers([...batch.slice(0,3),duplicate,...batch.slice(3,8)]);
  await until('document.querySelectorAll("#filenames .file-row").length===8 && !document.querySelector("#choose").disabled');
  assert.match(await js('document.querySelector("#fileIssues").textContent'),/Already added/);
  await setPapers(batch.slice(8));
  await until('document.querySelectorAll("#filenames .file-row").length===11 && !document.querySelector("#plan").disabled');
  // The brief autosave delay is still unsaved time. Only acknowledge the
  // question after the server has written it, and retain it across reload.
  const feedback=await js('(()=>{const q=document.getElementById("question");q.value="Revised weekend visits?";q.dispatchEvent(new Event("input"));return document.getElementById("uploadStatus").textContent;})()');
  assert(!feedback.includes("Saved locally"));
  await until('document.getElementById("uploadStatus").textContent.includes("Saved locally")');
  assert.equal(JSON.parse(readFileSync(join(root,"Imports","pending.json"),"utf8")).question,"Revised weekend visits?");
  await resize(360);await screenshot("papers-mobile");await resize(1200);
  await reload();
  await until('document.querySelectorAll("#filenames .file-row").length===11');
  assert.equal(await js('document.querySelector("#question").value'),"Revised weekend visits?");
  await click(".remove-paper");
  await until('document.querySelectorAll("#filenames .file-row").length===10 && !document.querySelector("#choose").disabled');
  await setPapers([pdf]);
  await until('document.querySelectorAll("#filenames .file-row").length===11 && !document.querySelector("#plan").disabled');
  await screenshot("papers");
  await click("#plan");
  await until('document.querySelector("#manual") && !document.getElementById("project").hidden');
  const published=readFileSync(join(root,"last"),"utf8").trim();
  const planned=JSON.parse(readFileSync(join(root,published,"plan.json"),"utf8"));
  assert.equal(planned.papers.length,11);
  assert.equal(planned.papers[0].name,"Paper 2.txt");
  assert.equal(planned.papers[10].file,"11.pdf");
  assert.equal(readdirSync(join(root,"Imports")).filter(x=>!x.startsWith(".")).length,0);
  console.log("PASS  sequential file uploads, duplicate warning, large text, reload, removal and mixed plan");
  const visibleStatement=()=>js('(()=>{const t=document.querySelector(".citation[aria-current]").closest(".claim").querySelector(".claim-text");const r=t.getBoundingClientRect(),d=t.closest("article").getBoundingClientRect();return r.top>=Math.max(0,d.top)&&r.bottom<=Math.min(innerHeight,d.bottom)})()');
  await click("#controls .primary");
  await until('document.querySelector("#open-claim-11")');
  await click("#open-claim-10");
  await until('document.querySelector("#open-claim-10[aria-current]")');
  await click("#nextClaim");
  await until('document.querySelector("#open-claim-11[aria-current]") && document.querySelector(".pdf-hit")');
  assert(await visibleStatement(),"Keep the last statement in view when switching to its PDF");
  await click("#backToDraft");
  await click("#tools");await click("#citationTrial");await click("#prepareTrial");
  await until('document.querySelector("#document h2")?.textContent==="Local citation trial"');
  await click("#controls .primary");
  await until('document.querySelector("#text-claim-1")?.textContent.includes("unique visitors")');
  const trialID=readFileSync(join(root,"last"),"utf8").trim();
  await click("#open-claim-1");
  await until('document.querySelector(".pdf-hit") && document.querySelector("mark")?.textContent.includes("450 to 523")');
  assert.equal(await js('document.querySelector("#verdict").value'),"unreviewed");
  await screenshot("trial");
  // The source should always sit next to the selected statement, even
  // when narrowing the draft has pushed later rows below the fold.
  await resize(850);
  await click("#nextClaim");
  await until('document.querySelector("#companion h2").textContent==="Maple.txt"');
  assert(await visibleStatement(),"Keep the active statement beside its source");
  await click("#step-3");await click("#controls .quiet");
  assert(await visibleStatement(),"Restore the active statement on return");
  await click("#previousClaim");
  await until('document.querySelector("#companion h2").textContent==="Harbor.pdf"');
  await resize(1200);
  await choose("verdict","incorrect");
  await js('document.querySelector("#note").value="Visits count entries";document.querySelector("#note").dispatchEvent(new Event("input"))');
  await click("#save");await until('document.querySelector("#flag-claim-1").textContent==="Incorrect"');
  await choose("reviewType","finding");
  await until('document.querySelector("#text-finding-1")?.textContent.includes("450 entries") && document.querySelector("#reviewType")?.value==="finding"');
  assert.equal(await js('document.querySelector("#verdict").value'),"unreviewed");
  assert.equal(await js('document.querySelector("#note").value'),"");
  await choose("verdict","verified");await click("#save");
  await until('document.querySelector("#flag-finding-1").textContent==="Verified"');
  await click("#backToDraft");
  await js('document.querySelector(".trial-assessment").open=true;document.querySelector("#excluded").open=true');
  await click("#read-unmatched-3");
  await until('document.querySelector(".manual-text")?.textContent.includes("no attendance measurements")');
  await resize(360);await screenshot("manual");await click("#toolsDone");
  assert(await js('document.querySelector("#excluded").open && document.querySelector(".trial-assessment").open'));
  await resize(1200);
  await call("Page.navigate",{url:url+"/?project="+published});
  await until('document.querySelector("#title")?.textContent==="Revised weekend visits?"');
  await call("Page.navigate",{url:url+"/?project="+trialID});
  await until('document.querySelector("#flag-finding-1")?.textContent==="Verified"');
  await choose("reviewKind","claim");await click("#open-claim-1");
  await until('document.querySelector("#note")?.value==="Visits count entries"');
  assert.equal(await js('document.querySelector("#verdict").value'),"incorrect");
  console.log("PASS  citation trial, independent verdicts, manual paper, direct links and saved notes");
  await click("#backToDraft");
  await click("#writeManuscript");
  await until('document.querySelector(".manuscript-input")');
  const typeIn=async(selector,value)=>js('((t)=>{t.value='+JSON.stringify(value)+';t.dispatchEvent(new Event("input",{bubbles:true}))})(document.querySelector('+JSON.stringify(selector)+'))');
  const savedWriting=()=>until('document.querySelector("#writingState")?.textContent.startsWith("Saved locally") && !document.querySelector("#writingSheet").inert');
  await typeIn(".manuscript-input","Weekend counts rose at Harbor and stayed stable at Maple.");
  await savedWriting();
  await js('document.querySelector(".manuscript-input").setSelectionRange(0,29)');
  await click("#writeCite");await click("#cite-finding-1");
  await until('document.querySelector(".linked-source")');
  await js('document.querySelector(".manuscript-input").setSelectionRange(8,14)');
  await click(".linked-source");
  await until('document.querySelector(".pdf-hit") && document.querySelector("#backToDraft")?.textContent.includes("writing")');
  await screenshot("writing-source");
  await click("#backToDraft");
  assert.deepEqual(await js('[document.activeElement.id,document.activeElement.selectionStart,document.activeElement.selectionEnd]'),["paragraph-opening",8,14]);
  await click("#writeCite");await click("#cite-finding-2");
  await until('document.querySelectorAll(".linked-source").length===2');
  await click(".linked-source");
  await until('document.querySelector("#companion h2")?.textContent==="Harbor.pdf"');
  await js('document.querySelectorAll(".linked-source")[1].click()');
  await until('document.querySelector("#companion h2")?.textContent==="Maple.txt"');
  assert.equal(await js('document.querySelectorAll(".linked-source[aria-current]").length'),1);
  await click("#backToDraft");
  assert.equal(await js('document.querySelectorAll(".linked-source[aria-current]").length'),0);
  await js('document.querySelectorAll(".link-options")[1].click()');
  await click("#unlinkCitation");
  await until('document.querySelectorAll(".linked-source").length===1');
  await click("#writeSuggest");
  await typeIn("#suggestText","Weekend visits rose at Harbor and remained stable at Maple.");
  await typeIn("#suggestReason","Use the paper’s terms.");
  await click("#writeClose");
  assert(await js('document.getElementById("writeDialog").open && !!document.getElementById("discardProposal")'));
  await click("#writePropose");
  await until('document.querySelector("#writeHeading")?.textContent==="Change 1 of 2"');
  await screenshot("proposals");
  await click("#writeAccept");
  await until('document.querySelector("#writeHeading")?.textContent==="Change 1 of 1"');
  await click("#writeReject");
  await until('!document.querySelector("#writeDialog").open');
  assert.equal(await js('document.querySelector(".manuscript-input").value'),"Weekend visits rose at Harbor and stayed stable at Maple.");
  await click("#writeSuggest");
  await typeIn("#suggestText","Weekend entries rose at Harbor and stayed stable at Maple.");
  await click("#writePropose");await until('document.querySelector("#writeAccept")');
  await click("#writeClose");
  await typeIn(".manuscript-input","Weekend admissions rose at Harbor and stayed stable at Maple.");
  await savedWriting();await reload();
  await until('document.querySelector(".manuscript-input")?.value.includes("admissions")');
  await click("#reviewChanges");await click("#writeRework");
  await typeIn("#suggestText","Weekend entries rose at Harbor and stayed stable at Maple.");
  await click("#writePropose");await click("#writeAccept");
  await until('document.querySelector(".manuscript-input").value.includes("entries") && !document.querySelector("#writeDialog").open');
  await click("#writeAdd");
  await until('document.querySelectorAll(".manuscript-input").length===2');
  await typeIn(".writing-block:last-child textarea","The entry counter could count the same person twice.");
  await savedWriting();
  await click(".link-options");await click("#moveCitation");
  await js('const lastParagraph=document.querySelector(".writing-block:last-child textarea");lastParagraph.focus();lastParagraph.setSelectionRange(0,17)');
  await click("#writeHere");
  await until('document.querySelector(".writing-block:last-child .linked-source")');
  await click(".link-options");await click("#findCitation");
  assert.deepEqual(await js('[document.activeElement.selectionStart,document.activeElement.selectionEnd]'),[0,17]);
  await click("#writeOptions");await click("#writeUp");
  await until('document.querySelector(".writing-block .linked-source")?.closest(".writing-block").querySelector("textarea").value.startsWith("The entry") && document.querySelector(".manuscript-input").value.startsWith("The entry")');
  await click("#writeHistory");await click("#writeUndo");
  await until('document.querySelector(".manuscript-input").value.startsWith("Weekend")');
  await resize(360);await screenshot("writing-mobile");await resize(1200);await screenshot("writing");
  await click("#readEvidence");
  await until('document.querySelector("#reviewKind")');
  await choose("reviewKind","finding");
  await until('Array.from(document.querySelectorAll(".claim button")).some(b=>b.textContent.includes("in manuscript"))');
  await js('Array.from(document.querySelectorAll(".claim button")).find(b=>b.textContent.includes("in manuscript")).click()');
  await click("#writeCheck");await click("#writeExport");
  await until('document.querySelector("#writeZip")');
  const writingArchive=await js('fetch(document.querySelector("#writingDownload").href).then(async r=>Array.from(new Uint8Array(await r.arrayBuffer()).slice(0,4)))');
  assert.deepEqual(writingArchive,[80,75,3,4]);
  const manuscriptFolder=join(root,"Manuscripts",readdirSync(join(root,"Manuscripts")).find(x=>!x.startsWith(".")));
  const md=readFileSync(join(manuscriptFolder,"manuscript.md"),"utf8");
  assert(md.includes("Weekend entries") && md.includes("Harbor.pdf") && !md.includes("remained stable"));
  assert(!readFileSync(join(manuscriptFolder,"changes.jsonl"),"utf8").includes("Visits count entries"));
  await click("#writeClose");await reload();
  await until('document.querySelector(".writing-block:last-child .linked-source")');
  assert.equal(await js('document.querySelector("#reviewChanges").textContent'),"Review changes (0)");
  console.log("PASS  writing, linked PDF, cursor return, partial acceptance, overlap, moves, undo, history and Markdown");
  // A signed decimal is one decision, even if both its whole and fractional parts change.
  await typeIn(".manuscript-input","The estimated change was -12.5%.");
  await savedWriting();
  await click("#writeSuggest");
  await typeIn("#suggestText","The estimated change was +13.6%.");
  await click("#writePropose");await until('document.querySelector("#writeAccept")');
  assert.equal(await js('document.querySelector("#writeHeading").textContent'),"Change 1 of 1");
  await click("#writeReject");await until('!document.querySelector("#writeDialog").open');
  const writerFirst=sessionId;
  sessionId=undefined;
  const windowTwo=await call("Target.createTarget",{url:"about:blank"});
  sessionId=(await call("Target.attachToTarget",{targetId:windowTwo.targetId,flatten:true})).sessionId;
  await call("Runtime.enable");await call("Page.enable");
  await call("Page.navigate",{url:url+"/?project="+trialID});
  await until('document.querySelector(".manuscript-input")?.value.includes("-12.5")');
  await typeIn(".manuscript-input","Text from another window.");
  await savedWriting();
  sessionId=undefined;
  await call("Target.closeTarget",{targetId:windowTwo.targetId});
  sessionId=writerFirst;
  await js('document.querySelectorAll(".manuscript-input").forEach((t,i)=>{t.value="Recovered local "+i;t.dispatchEvent(new Event("input"))})');
  await click("#writeMerge");
  await until('document.querySelectorAll(".manuscript-input").length===4');
  await savedWriting();
  await reload();
  await until('document.querySelectorAll(".manuscript-input").length===4');
  assert.deepEqual(await js('Array.from(document.querySelectorAll(".manuscript-input"),t=>t.value).slice(-2)'),["Recovered local 0","Recovered local 1"]);
  assert.equal(await js('document.querySelector(".manuscript-input").value'),"Text from another window.");
  await click("#writeHistory");
  await until('document.querySelector("#writeBody").textContent.includes("Recovered edits")');
  await click("#writeClose");
  console.log("PASS  indivisible measurements and concurrent manuscript recovery");
  assert.deepEqual(errors,[]);
  console.log("PASS  selected text, zoom and page restore, result links, pending drafts, stale saves and step return");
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
