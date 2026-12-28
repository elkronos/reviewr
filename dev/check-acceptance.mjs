// Scripted checks only. A browser accessibility tree cannot tell us what
// someone understands or what their screen reader actually announces.
import assert from "node:assert/strict";
import {cpSync,existsSync,readFileSync,readdirSync,renameSync,rmSync,writeFileSync} from "node:fs";
import {dirname,join} from "node:path";
import {execFileSync} from "node:child_process";
import {arch,platform,release,totalmem} from "node:os";
import {setTimeout as wait} from "node:timers/promises";
import {checkLargeSearch} from "./check-paper-search.mjs";

async function access({js,call,until,resize,reload,click,screenshot}) {
  const key=async(key,windowsVirtualKeyCode)=>{
    for(const type of ["keyDown","keyUp"])
      await call("Input.dispatchKeyEvent",{type,key,code:key,windowsVirtualKeyCode,
        text:type==="keyDown" && key==="Enter"?"\r":""});
  };
  const focus=()=>js("document.activeElement.id");
  async function tabTo(id) {
    for(let i=0;i<15;i++){
      if(await focus()===id) return;
      await key("Tab",9);
    }
    assert.fail("Could not tab to "+id);
  }
  const page=n=>'document.querySelector("#pageNumber")?.value==="'+n+'" && !document.getElementById("companion").hasAttribute("aria-busy")';
  await resize(1280,800);
  await js('document.getElementById("open-claim-1").focus()');
  await key("Enter",13);
  await until(page(2));
  assert.equal(await focus(),"backToDraft");
  await tabTo("prevPage");await key("Enter",13);
  await until(page(1));
  assert.equal(await focus(),"pageNumber");
  await key("ArrowUp",38);await key("Enter",13);
  await until(page(2));
  assert.equal(await focus(),"pageNumber");
  // Force the quoted line below the fold even when the sample is very short.
  await js('document.querySelector("#sourcePage .page").style.paddingTop="950px"');
  await tabTo("mode");await key("Enter",13);
  await until('document.querySelector(".page mark")?.getClientRects().length');
  assert(await js('(()=>{const m=document.querySelector(".page mark").getBoundingClientRect(),'+
    'v=document.querySelector("#sourcePage").getBoundingClientRect();return m.top<v.bottom && m.bottom>v.top})()'));
  await js('document.querySelector("#sourcePage .page").style.paddingTop="";document.querySelector("#sourcePage").scrollTop=0');
  const tree=(await call("Accessibility.getFullAXTree")).nodes.filter(n=>!n.ignored);
  for(const [role,label] of [["region",/Harbor\.pdf, page 2 of 2/],["button",/Previous page/],
    ["spinbutton",/Page number/],["textbox",/^Notes$/],["StaticText",/450 to 523/]]){
    assert(tree.some(n=>n.role.value===role && label.test(n.name?.value)),role+" "+label);
  }
  await screenshot("evidence-text");
  await tabTo("note");
  await call("Input.insertText",{text:"Count entries, not people."});
  await tabTo("save");await key("Enter",13);
  await until('document.querySelector(".review-actions")?.textContent.includes("Saved locally")');
  assert.equal(await focus(),"save");
  await key("Escape",27);await until('document.activeElement.id==="open-claim-1"');
  // A half-width viewport at 2x density checks layout, not actual browser zoom.
  await call("Emulation.setDeviceMetricsOverride",{width:640,height:400,mobile:false,deviceScaleFactor:2});
  await call("Emulation.setTouchEmulationEnabled",{enabled:true});
  async function tap(id) {
    const point=await js('(()=>{const b=document.getElementById("'+id+'");b.scrollIntoView({block:"center"});'+
      'const r=b.getBoundingClientRect();return {x:r.left+r.width/2,y:r.top+r.height/2}})()');
    await call("Input.dispatchTouchEvent",{type:"touchStart",touchPoints:[point]});
    await call("Input.dispatchTouchEvent",{type:"touchEnd",touchPoints:[]});
  }
  await tap("open-claim-1");await until(page(2));
  assert.equal(await js('document.querySelector("#note").value'),"Count entries, not people.");
  assert(await js("document.documentElement.scrollWidth<=document.documentElement.clientWidth"));
  await screenshot("reflow-2x");
  await resize(375,750);await tap("prevPage");await until(page(1));
  await tap("backToDraft");await until('document.activeElement.id==="open-claim-1"');
  await call("Emulation.setTouchEmulationEnabled",{enabled:false});
  await resize(1280,800);
  await click("#writeManuscript");await until('document.querySelector(".manuscript-input")');
  await js('document.querySelector(".manuscript-input").focus()');
  const version=()=>js('Number(document.querySelector("#writingState").textContent.split(" · v")[1]||0)');
  const before=await version();
  await call("Input.imeSetComposition",{text:"かな",selectionStart:2,selectionEnd:2});
  await wait(650);
  assert.equal(await js('document.querySelector("#writingState").textContent'),"Composing…");
  await call("Input.insertText",{text:"仮名"});
  await until('document.querySelector("#writingState")?.textContent.startsWith("Saved locally")');
  assert.equal(await version(),before+1);
  const committed=await js('document.querySelector(".manuscript-input").value');
  assert(committed.includes("仮名") && !committed.includes("かな"));
  await reload();
  await until('document.querySelector(".manuscript-input")');
  assert.equal(await js('document.querySelector(".manuscript-input").value'),committed);
  assert.equal(await version(),before+1);
  console.log("PASS  keyboard page turns, text alternative, accessibility tree, saved focus, touch, reflow and composition");
}

// Run in the renderer. CI uses a virtual display. Keep every real frame wait,
// and allow at least one 60 Hz interval per observation even on a faster host.
// A slow callback consumes its full wall time. No samples are discarded.
export async function displayFrame(hz) {
  const start=performance.now();
  await new Promise(resolve=>requestAnimationFrame(resolve));
  if(hz) {
    const remaining=1000/hz-(performance.now()-start);
    if(remaining>0) {
      await new Promise(resolve=>setTimeout(resolve,Math.ceil(remaining)));
      await new Promise(resolve=>requestAnimationFrame(resolve));
    }
  }
}

async function timePage(frame,button,number) {
  const $=id=>document.getElementById(id);
  // A synthetic click can target an offscreen citation before Chrome has
  // even painted the list. Require a visible, hit-testable control first.
  const control=$(button);
  control.scrollIntoView({block:"nearest",inline:"nearest",behavior:"instant"});
  await frame();
  await frame();
  const rect=control.getBoundingClientRect();
  const hit=document.elementFromPoint(rect.left+rect.width/2,rect.top+rect.height/2);
  if(control.disabled || !control.contains(hit)) throw Error("Unreachable page control "+button);
  const start=performance.now();
  control.click();
  const progress=$("sourceProgress");
  if(!progress.getClientRects().length || !progress.textContent.includes("page "+number+" "))
    throw Error("Missing opening feedback for "+number);
  await frame();
  const feedback=performance.now()-start;
  while($("companion").hasAttribute("aria-busy")) await frame();
  if(+$("pageNumber").value!==number || progress.textContent) throw Error("Wrong page "+number);
  await document.querySelector("#sourcePage img").decode();
  await frame();
  return {feedback,elapsed:performance.now()-start};
}

// Observe every panel replacement, including a stale mount corrected before
// the next assertion. The previously visible page may stay while loading.
async function burst(frame) {
  const $=id=>document.getElementById(id);
  const panel=$("companion"),stale=[];
  let wanted, mounted=0, requests=0;
  const watch=new MutationObserver(()=>{
    const current=document.querySelector(".citation[aria-current]")?.id;
    const file=panel.querySelector("h2")?.textContent;
    if(!current) return;
    mounted++;
    if(current!==wanted || file!==(wanted==="open-claim-10"?"Report.pdf":"Study-1.txt"))
      stale.push({current,file,wanted});
  });
  function count(event) {
    if(event.name==="command" && event.value?.op==="source") requests++;
  }
  watch.observe(panel,{childList:true});
  window.jQuery(document).on("shiny:inputchanged",count);
  try {
    $("backToDraft").click();
    await frame();
    for(let i=0;i<100;i++){
      wanted=i%2?"open-claim-10":"open-claim-1";
      $(wanted).click();
      await frame();
    }
    while(panel.hasAttribute("aria-busy")) await frame();
    await frame();
    if(!$(wanted).hasAttribute("aria-current") || !$("sourcePage") || +$("pageNumber").value!==179)
      throw Error("Final source did not open");
    return {changes:100,mounted,requests,stale};
  } finally {
    watch.disconnect();
    window.jQuery(document).off("shiny:inputchanged",count);
  }
}

function copyProject(from,root) {
  const [id]=readdirSync(from).filter(n=>/^[a-f0-9]{20}$/.test(n));
  assert(id && !readdirSync(root).includes(id));
  cpSync(join(from,id),join(root,id),{recursive:true});
  return id;
}

async function stopJob({root,url,call,js,click,until,reload,screenshot}) {
  const id=copyProject(process.env.QA_PLAN,root);
  await call("Page.navigate",{url:url+"/?project="+id});
  await until('document.querySelectorAll("#document .paper").length===80 && document.querySelector("#manual")');
  await click("#controls .primary");
  await click("#controls .stop");
  for(let visit=0;visit<2;visit++) {
    if(visit) await reload();
    await until('document.querySelector("#phase")?.textContent==="Review stopped"');
    assert.equal(await js('document.querySelector("#controls .primary")?.textContent'),"Resume review");
    assert.equal(await js('document.querySelector("#document .tag")?.textContent'),"Stopped");
    assert.match(await js('document.querySelector("#flow [aria-current=step]").getAttribute("aria-label")'),/Stopped/);
  }
  await screenshot("confirmed-stop");
  console.log("PASS  stopped job, workflow, step and resume agree before and after reload");
}

async function library({root,url,call,js,click,until,resize,screenshot,windows}) {
  const id=copyProject(process.env.QA_LIBRARY,root);
  const pages=async()=>(await call("Target.getTargets")).targetInfos.filter(t=>t.type==="page").map(t=>t.targetId).sort();
  const initial=await pages(),opened=windows.length;
  const results={system:{platform:platform(),release:release(),arch:arch(),ram:totalmem(),
    browser:(await call("Browser.getVersion")).product,
    model:platform()==="darwin"?execFileSync("sysctl",["-n","hw.model"],{encoding:"utf8"}).trim():null},
    warm:[],passes:[]};
  async function memory() {
    await call("HeapProfiler.collectGarbage");
    const {usedSize}=await call("Runtime.getHeapUsage");
    const {nodes,documents,jsEventListeners}=await call("Memory.getDOMCounters");
    const reply=join(dirname(root),"memory.json");
    rmSync(reply,{force:true});
    writeFileSync(join(dirname(root),"measure"),"",{flag:"wx"});
    for(let i=0;i<100 && !existsSync(reply);i++) await wait(50);
    const server=JSON.parse(readFileSync(reply,"utf8"));
    assert(server.heapMiB>0 && server.rssBytes>0);
    return {usedSize,nodes,documents,jsEventListeners,server};
  }
  await resize(1280,800);
  await call("Page.bringToFront");
  const origin=await js("performance.timeOrigin");
  await call("Page.navigate",{url:url+"/?project="+id});
  await until("performance.timeOrigin!=="+origin+" && document.readyState==='complete'");
  results.libraryOpen=await js(`new Promise(resolve=>{
    function check(){
      if(document.querySelectorAll(".citation").length===100) resolve(performance.now());
      else requestAnimationFrame(check);
    }
    requestAnimationFrame(check);
  })`);
  const hz=process.env.REVIEWR_CI_DISPLAY==="60"?60:0;
  const frame="()=>("+displayFrame+")("+hz+")";
  const measure=(button,n)=>js("("+timePage+")("+frame+","+JSON.stringify(button)+","+n+")");
  results.cold=await measure("open-claim-10",179);
  results.secondPage=await measure("nextPage",180);
  for(let i=0;i<20;i++) results.warm.push(await (i%2?measure("nextPage",180):measure("prevPage",179)));
  results.warmP95=results.warm.map(x=>x.elapsed).sort((a,b)=>a-b)[Math.ceil(.95*results.warm.length)-1];
  results.maxFeedback=Math.max(...[results.cold,results.secondPage,...results.warm].map(x=>x.feedback));
  await measure("prevPage",179);
  await screenshot("large-project");
  results.initial=await memory();
  for(let i=0;i<24;i++){
    const pass=await js("("+burst+")("+frame+")");
    assert.deepEqual(pass.stale,[]);
    assert(pass.mounted>0 && pass.requests>0 && pass.requests<=pass.changes);
    assert.equal(windows.length,opened);
    assert.deepEqual(await pages(),initial);
    results.passes.push({...pass,memory:await memory()});
  }
  results.extraWindows=windows.length-opened;
  // A failed request for a displaced PDF must release the latest destination.
  const pdf=join(root,id,"10.pdf");
  await js('document.getElementById("backToDraft").click()');
  renameSync(pdf,pdf+".away");
  try {
    await js('document.getElementById("open-claim-10").click();document.getElementById("open-claim-1").click()');
    await until('document.querySelector("#open-claim-1[aria-current]") && !document.querySelector("#sourceProgress").textContent');
    assert(await js('document.getElementById("warning").hidden'));
  } finally {renameSync(pdf+".away",pdf);}
  await js('document.getElementById("open-claim-10").click()');
  await until('document.querySelector("#open-claim-10[aria-current]") && document.querySelector("#pageNumber").value==="179"');
  await checkLargeSearch({js,click,until,screenshot});
  assert.equal(windows.length,opened);
  assert.deepEqual(await pages(),initial);
  results.withinTargets=results.libraryOpen<=2000 && results.cold.elapsed<=2000 &&
    results.warmP95<=500 && results.maxFeedback<=100;
  if(process.env.QA_OUTPUT)
    writeFileSync(join(process.env.QA_OUTPUT,"acceptance.json"),JSON.stringify(results,null,2)+"\n");
  console.log("Navigation ms",JSON.stringify({library:results.libraryOpen,cold:results.cold.elapsed,
    p95:results.warmP95,feedback:results.maxFeedback,withinTargets:results.withinTargets}));
  console.log("PASS  24 bursts of 100 changes, no stale mounts or extra windows. Inspect timings and retained memory separately.");
}
export async function checkAcceptance(api) {
  await access(api);
  if(process.env.QA_PLAN) await stopJob(api);
  if(process.env.QA_LIBRARY) await library(api);
}
