// Boundaries between the page, other pages and the local server. Runs last,
// because the final check stops the server.
import assert from "node:assert/strict";
import {createServer} from "node:http";
import {execFileSync} from "node:child_process";
import {writeFileSync,rmSync,utimesSync} from "node:fs";
import {join} from "node:path";

export async function checkConnection({js,click,until,call,reload,resize,screenshot,url,tmp,server}) {
  // Another page in the same browser must not read or change a project.
  const listen=async page=>js("new Promise(done=>{const seen=[];let opened=false;"+
    "const w=new WebSocket("+JSON.stringify(page.replace(/^http/,"ws")+"/websocket/")+");"+
    'w.onopen=()=>{opened=true;w.send(JSON.stringify({method:"init",data:{".clientdata_url_search":""}}));};'+
    "w.onmessage=e=>seen.push(e.data);w.onclose=()=>done({opened,closed:true,text:seen.join()});"+
    "setTimeout(()=>done({opened,closed:false,text:seen.join()}),4000);})");
  const own=await listen(url);
  assert(own.opened && !own.closed && own.text.includes('"recent"'),"The app's own page must connect");
  const other=createServer((_,reply)=>{reply.setHeader("content-type","text/html");reply.end("<p>Another page</p>");});
  await new Promise(done=>other.listen(0,"127.0.0.1",done));
  try {
    await call("Page.navigate",{url:"http://127.0.0.1:"+other.address().port});
    await until('document.body?.innerText==="Another page"');
    const outside=await listen(url);
    assert.equal(outside.closed,true);
    assert.doesNotMatch(outside.text,/"recent"|"opened"|"home"/);
    // The other page can load the address in a frame but must not get the app.
    await js("(()=>{const f=document.createElement('iframe');f.src="+JSON.stringify(url)+
      ";f.onload=()=>{window.framed=true;};document.body.append(f);})()");
    await until("window.framed===true");
    const {frameTree}=await call("Page.getFrameTree");
    assert.equal(frameTree.childFrames?.length??0,1);
    const {executionContextId}=await call("Page.createIsolatedWorld",{frameId:frameTree.childFrames[0].frame.id});
    const {result}=await call("Runtime.evaluate",{contextId:executionContextId,expression:"document.body.innerText"});
    assert.equal(result.value,"Open reviewr at its own local address.");
  } finally {other.close();}
  await call("Page.navigate",{url});
  await until('window.Shiny?.shinyapp?.isConnected() && !!document.getElementById("project")');
  console.log("PASS  a page from another address cannot open a session or frame the app");

  // A null character ended a saved note without a warning.
  // Startup can still be opening the last project behind the first screen.
  await until('!document.getElementById("project").hidden || document.activeElement.id==="question"');
  await click("#new");
  await until('!document.getElementById("welcome").hidden && document.activeElement.id==="question" && !document.getElementById("example").disabled');
  await click("#example");await until('document.querySelector("#manual") && !document.getElementById("project").hidden');
  await click("#controls .primary");await until('document.querySelectorAll(".citation").length===2');
  await click("#open-claim-1");await until('document.getElementById("note")');
  await js('(()=>{const n=document.getElementById("note");n.value="Rate was 12\\0 per 1000.";'+
    'n.setSelectionRange(12,12);n.dispatchEvent(new Event("input",{bubbles:true}));})()');
  assert.equal(await js('document.getElementById("note").value'),"Rate was 12 per 1000.");
  assert.equal(await js('document.getElementById("note").selectionStart'),11);
  await click("#save");await until('document.querySelector(".claim .decision,#companion .hint")');
  await reload();await until('document.getElementById("note")||document.getElementById("open-claim-1")');
  if(!await js('!!document.getElementById("note")'))await click("#open-claim-1");
  await until('document.getElementById("note")?.value==="Rate was 12 per 1000."');
  // The total follows a saved verdict at once, and its undo.
  const total=n=>until('document.getElementById("coverage").textContent.includes("'+n+' of 2 claims reviewed")');
  await total(0);
  await js('(()=>{const v=document.getElementById("verdict");v.value="verified";v.dispatchEvent(new Event("change",{bubbles:true}));})()');
  await click("#save");await total(1);
  await click("#undo");await total(0);
  console.log("PASS  pasted null characters do not shorten a saved note and the review total stays current");

  // A changed source asks for a check. Nobody has reviewed the claim yet.
  const counts=await js("(()=>{const job={completed:5,state:'complete',papers:[{decision:'include',count:1}],"+
    "claims:[{id:'claim-1',available:true,verdict:'needs_investigation',judged:false}],findings:[]};"+
    "return [window.reviewrQueue.summary(job,{kind:'claim',filter:'all',queue:[]},new Set()).headline,"+
    "window.reviewrWorkflow.describe(job,4).metric];})()");
  assert.match(counts[0],/^Not checked · 0 of 1/);assert.match(counts[1],/^0 of 1/);
  console.log("PASS  a claim that needs a check is not counted as reviewed");

  // Write and Evidence did nothing while a source was open.
  const set=(id,value)=>js('((n)=>{n.focus();n.value='+JSON.stringify(value)+';n.dispatchEvent(new Event("input",{bubbles:true}));})(document.getElementById('+JSON.stringify(id)+'))');
  await click("#writeManuscript");await until('document.querySelector(".manuscript-input") && document.getElementById("companion").hidden');
  await click("#readEvidence");await click("#open-claim-1");await until('document.getElementById("note")');
  console.log("PASS  the Write and Evidence buttons work while a source is open");

  // A second session of the same server, as another window would open.
  await js("(()=>{const w=new WebSocket("+JSON.stringify(url.replace(/^http/,"ws")+"/websocket/")+");"+
    'const other=window.other={seen:[],find:key=>other.seen.map(x=>x.custom?.[key]).filter(Boolean).at(-1),'+
    'set:data=>w.send(JSON.stringify({method:"update",data})),close:()=>w.close()};'+
    'w.onopen=()=>w.send(JSON.stringify({method:"init",data:{".clientdata_url_search":""}}));'+
    "w.onmessage=e=>{try {other.seen.push(JSON.parse(e.data));} catch {}};})()");
  await until('other.find("opened")');
  const command=async data=>js('other.set({command:{project:other.find("opened").id,...'+JSON.stringify(data)+'}})');
  let asked=0;
  const decide=async(status,notes)=>{
    await command({op:"source",id:"claim-1",page:1,opening:true,request:++asked});
    await until('other.find("source")?.request==='+asked);
    await command({op:"save",id:"claim-1",status,notes,revision:await js('other.find("source").review.revision')});
    await until('other.find("saved")?.review.notes==='+JSON.stringify(notes));
  };
  await decide("incorrect","Saved elsewhere");
  await until('document.getElementById("note").value==="Saved elsewhere" && document.getElementById("verdict").value==="incorrect"');
  assert.equal(await js('document.getElementById("flag-claim-1").textContent'),"Incorrect");
  await total(1);
  // A finished review is sent once. Sending it again detached the open source.
  const jobs=()=>js("other.seen.filter(x=>x.custom?.job).length"), sent=await jobs();
  const status=join(tmp,"projects",await js('other.find("opened").id'),"status.json"), later=new Date(Date.now()+5000);
  utimesSync(status,later,later);await new Promise(done=>setTimeout(done,2600));assert.equal(await jobs(),sent);
  // Discarding an unfinished edit shows the newer decision, not the replaced one.
  await set("note","Not kept");await decide("needs_investigation","Saved while typing");
  await until('other.find("elsewhere")?.reviews?.some(r=>r.notes==="Saved while typing")');
  await js("window.confirm=()=>true");await click("#discard");
  await until('document.getElementById("note").value==="Saved while typing" && document.getElementById("verdict").value==="needs_investigation"');
  // An unfinished edit stays, and saving it offers the comparison.
  await set("note","Typing here");await decide("verified","Saved again elsewhere");
  await until('document.querySelector(".conflict").hidden && other.find("elsewhere")?.reviews?.some(r=>r.notes==="Saved again elsewhere")');
  assert.equal(await js('document.getElementById("note").value'),"Typing here");
  await click("#save");await until('!document.querySelector(".conflict").hidden');
  // The open comparison follows a third save.
  await decide("incorrect","Saved a third time");
  await until('document.querySelector(".conflict").textContent.includes("Saved a third time")');
  await js('document.querySelector(".conflict button").click()');
  await until('document.getElementById("note").value==="Saved a third time"');
  await click("#writeManuscript");await until('document.getElementById("paragraph-opening")');
  await js('other.set({writing:{project:other.find("opened").id,revision:other.find("opened").manuscript.revision,token:1,'+
    'action:"edit",block:"opening",from:0,to:0,before:"",after:"From the other window. "}})');
  await until('document.getElementById("writeLatest")');
  assert.doesNotMatch(await js('document.getElementById("paragraph-opening").value'),/other window/);
  await click("#writeLatest");await until('document.getElementById("paragraph-opening").value.startsWith("From the other window.")');
  await js("other.close()");await click("#readEvidence");
  console.log("PASS  a change saved in another window appears without replacing an unfinished edit");

  // Escape, Back and Close dropped typed corrections without asking.
  const key=async()=>{for(const type of ["keyDown","keyUp"])
    await call("Input.dispatchKeyEvent",{type,key:"Escape",code:"Escape",windowsVirtualKeyCode:27});};
  const typed=()=>js('[document.getElementById("utility").open,document.getElementById("lib-title")?.value,!!document.getElementById("toolsDiscard")]');
  await click("#tools");await click("#library");await click("#libSource1");await key();
  await until('document.getElementById("librarySearch")');
  await click("#libSource1");await set("lib-title","A corrected title");
  for(const leave of [key,key,()=>click("#toolsBack"),()=>click("#toolsDone")]) {
    await leave();assert.deepEqual(await typed(),[true,"A corrected title",true]);
  }
  // Escape while the preview loads must not close the dialog.
  await set("libReason","Checked the title page");await click("#libPreview");await key();
  assert.equal(await js('document.getElementById("utility").open'),true);
  await until('document.getElementById("libSave") || document.getElementById("lib-title")?.closest("[inert]")===null');
  if(await js('!document.getElementById("libSave")'))await click("#libPreview");
  await until('document.getElementById("libSave")');await click("#toolsDone");
  assert.equal(await js('document.getElementById("utility").open && !!document.getElementById("libSave")'),true);
  await click("#toolsBack");assert.equal((await typed())[1],"A corrected title");
  await click("#toolsDone");await click("#toolsDiscard");
  assert.equal(await js('document.getElementById("utility").open'),false);
  console.log("PASS  leaving a correction form asks before typed words are lost");

  // Each progress reply moved the panel to the top and closed its details.
  await click("#tools");await click("#patches");await click("#examplePatch");await click("#checkPatch");
  await until('document.getElementById("stopChecks")');
  const panel='(()=>{const d=document.getElementById("utility"),n=[...d.querySelectorAll("summary")].find(x=>x.textContent.startsWith("Test plan"));';
  await js(panel+'n.parentElement.open=true;n.focus({preventScroll:true});d.scrollTop=160;})()');
  const kept=()=>js(panel+'return [n.parentElement.open,document.activeElement===n,Math.round(d.scrollTop)];})()');
  const start=await kept();assert(start[2]>0);
  await new Promise(done=>setTimeout(done,1500));assert.deepEqual(await kept(),start);
  await until('!document.getElementById("stopChecks") && document.getElementById("checkPatch")');
  assert.deepEqual(await kept(),start);await click("#toolsDone");
  console.log("PASS  patch progress keeps the reader's place in the panel");

  // A question typed before any paper was added existed only in the field.
  await click("#new");await until('!document.getElementById("welcome").hidden && document.activeElement.id==="question"');
  await set("question","Which branch gained visits?");await click("#recent");await click("#history button");
  await until('!document.getElementById("project").hidden');await click("#new");
  await until('!document.getElementById("welcome").hidden && document.getElementById("question").value==="Which branch gained visits?"');
  await click("#recent");await click("#history button");await until('!document.getElementById("project").hidden');
  console.log("PASS  a question without papers survives a visit to another review");

  // An earlier reader that is still open keeps its newest rows elsewhere.
  const send=async (selector,file)=>{const root=await call("DOM.getDocument");
    const {nodeId}=await call("DOM.querySelector",{nodeId:root.root.nodeId,selector});
    await call("DOM.setFileInputFiles",{nodeId,files:[file]});};
  const earlier=join(tmp,"open-reader.sqlite3");
  const row=JSON.stringify({project:"Open",kind:"claim",item_id:"C1",notes:"First",source_version:"old",
    context:{text:"Text",quote_page:1},revision:1,status:"verified"});
  execFileSync("sqlite3",["-init","/dev/null",earlier,"PRAGMA journal_mode=WAL;"+
    "CREATE TABLE metadata(project TEXT,store_id TEXT);INSERT INTO metadata VALUES('Open','open');"+
    "CREATE TABLE history(kind TEXT,item_id TEXT,revision INTEGER,record TEXT);"+
    "INSERT INTO history VALUES('claim','C1',1,'"+row+"');"]);
  await click("#tools");await send("#legacyFile",earlier);
  await until('document.querySelector("#toolsContent .record")');
  assert.match(await js('document.getElementById("toolsMsg").textContent'),/newest decisions can be in a separate file/);
  await click("#toolsDone");
  console.log("PASS  an import from an open earlier reader says what may be missing");

  // Shiny refuses a large upload before our server code can reply.
  await click("#tools");await click("#coding");await until('document.getElementById("readResult")');
  const large=join(tmp,"large.json");
  writeFileSync(large,Buffer.alloc(62*1024*1024,32));
  const {root:page}=await call("DOM.getDocument");
  const {nodeId}=await call("DOM.querySelector",{nodeId:page.nodeId,selector:"#codingFile"});
  await call("DOM.setFileInputFiles",{nodeId,files:[large]});
  await until('document.getElementById("toolsMsg").textContent.includes("61 MB")');
  assert.equal(await js('document.getElementById("toolsContent").inert'),false);
  await click("#toolsBack");await click("#backups");await until('document.getElementById("snapshot")');
  rmSync(large);
  console.log("PASS  a refused upload explains the limit and releases the tools");

  // A failed request must be reported even when its dialog has been closed.
  await click("#toolsDone");
  await js('Shiny.setInputValue("utility",{op:"restore",id:"missing"},{priority:"event"})');
  await until('!document.getElementById("warning").hidden');
  await js('document.querySelector("#warning button").click()');
  console.log("PASS  a request that fails after the dialog closes is still reported");

  await click("#tools");
  const ended=new Promise(done=>server.once("exit",done));
  server.kill("SIGINT");await ended;
  await until('document.querySelector("#utility[open] .stopped")');
  assert.match(await js('document.querySelector("#utility .stopped").innerText'),/not being saved/);
  await screenshot("stopped-dialog");
  await js('document.getElementById("utility").close();window.scrollTo(0,400)');
  for(const width of [1190,360]) {
    await resize(width);
    assert.equal(await js('(()=>{const n=document.querySelector("body>.stopped"),r=n.getBoundingClientRect();'+
      'return r.top>=0 && r.bottom<=innerHeight && n.contains(document.elementFromPoint(r.x+r.width/2,r.y+r.height/2));})()'),true);
    await screenshot("stopped-"+width);
  }
  console.log("PASS  a stopped server is reported on the page and inside an open dialog");
}
