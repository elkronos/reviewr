// Run against a disposable local project. Exercise the actual buttons and
// hit-test the controls that need to remain reachable while scrolling.
import assert from "node:assert/strict";
import {setTimeout as wait} from "node:timers/promises";

export async function checkLayout({js,click,until,call,screenshot,closeVisible}){
  const visible=s=>'!!document.querySelector('+JSON.stringify(s)+')?.getClientRects().length';
  const page=async(width,height)=>{
    await call("Emulation.setDeviceMetricsOverride",{width,height,mobile:false,deviceScaleFactor:1});
    await wait(110);
    await fits();
  };
  // innerWidth includes a classic scrollbar. Compare content with the space
  // it can use, including when the operating system reserves a gutter.
  const overflow="document.documentElement.scrollWidth-document.documentElement.clientWidth";
  const fits=async()=>assert.equal(await js(overflow),0,"Page must reflow");
  async function checkScrollbar() {
    await js('(()=>{const style=document.createElement("style");style.id="qa-scrollbar";'+
      'style.textContent="html{overflow-y:scroll}html::-webkit-scrollbar{width:15px}";'+
      'document.head.append(style)})()');
    try {
      await until("document.documentElement.clientWidth<innerWidth");
      await fits();
      await js('(()=>{const wide=document.createElement("div");wide.id="qa-overflow";'+
        'wide.style.cssText="position:absolute;left:0;top:0;height:1px;width:"+'+
        '(document.documentElement.clientWidth+1)+"px";document.body.append(wide)})()');
      assert.equal(await js(overflow),1);
      await assert.rejects(fits(),/Page must reflow/);
    } finally {
      await js('document.getElementById("qa-overflow")?.remove();document.getElementById("qa-scrollbar").remove()');
    }
    await js("new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)))");
    await fits();
    console.log("PASS  scrollbar gutter and one-pixel overflow detection");
  }
  const use=async s=>{await until(visible(s));await click(s);};
  const keyboard=async(key,windowsVirtualKeyCode)=>{
    for(const type of ["keyDown","keyUp"])
      await call("Input.dispatchKeyEvent",{type,key,code:key,windowsVirtualKeyCode,text:type==="keyDown" && key==="Enter"?"\r":""});
  };
  const home=async()=>{
    await use("#new");
    await until(visible("#question")+' && document.activeElement.id==="question"');
  };
  await until(visible("#question")+' && !document.querySelector("main").inert');
  await page(320,640);
  await screenshot("home-phone");
  await checkScrollbar();
  await js('document.getElementById("question").value="My unfinished question";document.getElementById("startCode").focus()');
  await keyboard("Enter",13);
  await until(visible("#startPatch"));
  assert(await js('document.getElementById("startCode").getAttribute("aria-pressed")==="true"'));
  await fits();await screenshot("code-phone");
  await js('document.getElementById("startPatch").focus()');
  await use("#startPatch");await until(visible("#utility[open] #examplePatch"));
  await keyboard("Escape",27);await until('!document.getElementById("utility").open');
  assert.equal(await js("document.activeElement.id"),"startPatch");
  await use("#startReplay");await until(visible("#utility[open] .round"));
  await use("#toolsDone");await use("#startPapers");
  assert.equal(await js('document.getElementById("question").value'),"My unfinished question");
  await page(1280,800);
  await use("#example");await until(visible("#manual"));await use("#controls .primary");
  await until(visible("#open-claim-1"));
  for(const [width,height] of [[1280,800],[960,800],[820,900],[768,1024],[390,844],[320,640],[667,375]]){
    await page(width,height);
    await js("scrollTo(0,0)");
    const narrow=width<=800;
    if(narrow) {
      assert(!await js(visible("#flow")));
      await use("#showWorkflow");await until(visible("#step-3"));
      await js('document.getElementById("workflowSettings").focus()');
      await keyboard("Escape",27);
      assert.equal(await js("document.activeElement.id"),"showWorkflow");
      assert(!await js(visible("#workflowActions")));
    } else assert(await js(visible("#flow")));
    const claim=await js('document.querySelector(".claim-text").getBoundingClientRect().top+scrollY');
    if(height>=640)assert(claim<height,"First claim at "+claim+" on "+width);
    await screenshot("evidence-"+width);
    await use("#open-claim-1");
    await until(visible("#companion .pdf-hit")+' && document.querySelector(".page-art img")?.naturalWidth>0');
    await wait(130);await fits();
    assert(await js('document.querySelector("#prevPage").offsetWidth>='+(narrow?44:36)));
    await screenshot("source-"+width);
    await js('document.getElementById("note").scrollIntoView({block:"center"})');
    await closeVisible("backToDraft");
    await screenshot("note-"+width);
    await use("#backToDraft");await until('document.activeElement.id==="open-claim-1"');
    await use("#writeManuscript");await until(visible(".manuscript-input"));await fits();
    await js("scrollTo(0,0)");
    const writing=await js('document.querySelector(".manuscript-input").getBoundingClientRect().top+scrollY');
    if(height>=640)assert(writing<height,"Paragraph at "+writing+" on "+width);
    await screenshot("manuscript-"+width);
    await use("#tools");
    await js('document.getElementById("utility").scrollTop=document.getElementById("utility").scrollHeight');
    await closeVisible("toolsDone");
    assert(await js('document.getElementById("utility").scrollWidth<=document.getElementById("utility").clientWidth'));
    await use("#toolsDone");await use("#readEvidence");await until(visible("#open-claim-1"));
    console.log("Layout",width,height,"claim",Math.round(claim),"paragraph",Math.round(writing));
  }
  await page(390,844);
  await home();await use("#startMetadata");await until(visible("#startReviews button"));await fits();
  await screenshot("metadata-phone");await use("#startReviews button");
  await until(visible("#utility[open] #librarySearch"));
  await keyboard("Escape",27);await until('!document.getElementById("utility").open');
  await until(visible("#open-claim-1"));
  await use("#open-claim-1");
  await until(visible("#backToDraft"));
  await home();await use("#startWorkflows");await until(visible("#startReviews button"));
  await screenshot("workflows-phone");await use("#startReviews button");
  await until(visible("#runMap[open] #node-screen"));
  await until(visible("#backToDraft"));
  await keyboard("Escape",27);
  await until('!document.getElementById("runMap").open');
  assert(await js(visible("#backToDraft")),"Closing a workflow must leave the restored source open");
  await until('document.activeElement.id==="backToDraft"');
  await use("#backToDraft");await until(visible("#open-claim-1"));
  console.log("PASS  workspace shortcuts, keyboard, reflow, reachable exits, evidence and writing");
}
