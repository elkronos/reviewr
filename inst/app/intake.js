// Use Shiny's file transport for one file at a time. Only the server's
// acknowledged list can become a project. Never retain paper data in storage.
window.reviewrIntake=options=>{
  "use strict";
  const {el,button,send}=options;
  const $=id=>document.getElementById(id);
  const pick=$("papers"),question=$("question"),plan=$("plan"),choose=$("choose");
  const list=$("filenames"),status=$("uploadStatus"),issues=$("fileIssues");
  let state,files=[],errors=[],serial=0,waiting=null,posting=false,planning=false,used=false;
  let delay,watch,stale=false;
  // A question with no papers yet is not saved on disk. Keep it while this
  // page is open, so looking at another review does not lose it.
  let unsent="";
  const mb=bytes=>bytes<1024*1024?Math.max(1,Math.ceil(bytes/1024))+" KB":
    (bytes/1024/1024).toFixed(1)+" MB";
  const active=()=>!!waiting || !!files.length || planning;
  const questionPending=()=>!!state?.items.length && !stale && question.value!==state.question;
  const blocked=()=>active() || questionPending();
  function buttons() {
    const busy=active();
    plan.disabled=busy || stale || !state?.items.length || question.value.trim().length<3;
    choose.disabled=busy || stale || !state || state.items.length>=state.limits.files;
    choose.textContent=state?.items.length?"+ Add more papers":"+ Add papers";
    for (const id of ["example","new","recent","tools","startPapers","startMetadata","startCode","startWorkflows"])
      $(id).disabled=blocked();
    question.disabled=planning || !!state?.problem;
  }
  function render() {
    if (!state) return;
    const n=state.items.length, bytes=state.items.reduce((sum,f)=>sum+f.size,0);
    status.replaceChildren();
    status.hidden=!n && !active();
    const progress=waiting?.file?"Adding "+waiting.file.name+(files.length?" · "+files.length+" remaining":""):
      planning?"Preparing plan…":stale?"Reload required":waiting || questionPending()?"Saving…":n?"Saved locally":"";
    status.append(el("strong",n+" "+(n===1?"paper":"papers")+(n?" · "+mb(bytes):"")),el("small",progress));
    if (files.length) status.append(button("Stop after this file",()=>{files=[];render();},"quiet"));
    else if (n && !active() && !stale) {
      const clear=button("Clear list",()=>{
        if (confirm("Remove all saved papers from this unfinished import? Original files will stay in place."))
          request("clear");
      },"quiet");
      clear.id="clearPapers";
      status.append(clear);
    }
    list.replaceChildren();
    for (const f of state.items) {
      const row=el("div",null,"file-row");
      const remove=button("Remove",()=>request("remove",f.id),"quiet remove-paper");
      remove.disabled=active() || stale;
      remove.setAttribute("aria-label","Remove "+f.name);
      row.append(el("span",f.name),el("small",mb(f.size)),remove);
      list.append(row);
    }
    if (waiting?.file) list.scrollTop=list.scrollHeight;
    issues.hidden=!errors.length;
    issues.replaceChildren();
    if (errors.length) {
      const details=el("details");
      details.open=errors.length<4;
      details.append(el("summary",errors.length===1?"Import notice":errors.length+" import notices"));
      for (const text of errors) details.append(el("p",text));
      issues.append(details);
      if (stale) issues.append(button("Reload saved list",()=>send("new"),"quiet"));
      else issues.append(button("Dismiss",()=>{errors=[];render();},"quiet"));
    }
    buttons();
  }
  function request(op,item=null,file=null) {
    if (!state || waiting || stale || planning) return;
    clearTimeout(delay);
    const data={op,revision:state.revision,question:question.value,item,token:++serial};
    waiting={...data,file};
    render();
    watch=setTimeout(()=>{
      if (waiting?.token!==data.token) return;
      stale=true;waiting=null;files=[];
      errors.push("The import did not respond. Reload the page and check the saved list.");
      render();
    },120000);
    if (!file) return Shiny.setInputValue("intake",data,{priority:"event"});
    Shiny.setInputValue("uploadIntent",data,{priority:"event"});
    const transfer=new DataTransfer();
    transfer.items.add(file);
    pick.files=transfer.files;
    posting=true;
    try {pick.dispatchEvent(new Event("change",{bubbles:true}));}
    finally {posting=false;}
  }
  function advance() {
    if (!state || waiting || planning || stale) return;
    while (files.length) {
      const file=files.shift();
      if (!/\.(pdf|txt)$/i.test(file.name) || !file.size || file.size>state.limits.fileMB*1024**2) {
        errors.push(file.name+" · Choose a nonempty PDF or TXT up to "+state.limits.fileMB+" MB.");
        continue;
      }
      if (state.items.length>=state.limits.files) {
        errors.push("This plan is full. "+(files.length+1)+" more files were not added.");
        files=[];break;
      }
      return request("add",null,file);
    }
    render();
    if (state.items.length && question.value!==state.question) scheduleQuestion();
  }
  function scheduleQuestion(){
    clearTimeout(delay);
    if (!active() && state?.items.length && !stale && question.value!==state.question)
      delay=setTimeout(()=>request("question"),500);
  }
  choose.onclick=()=>{pick.value="";pick.click();};
  pick.addEventListener("change",e=>{
    if (posting) return;
    e.stopImmediatePropagation();
    if (!pick.files.length || active() || !state) return;
    errors=[];
    files=Array.from(pick.files);
    advance();
  },true);
  Shiny.addCustomMessageHandler("intake",data=>{
    if (!waiting || data.token!==waiting.token) return;
    clearTimeout(watch);
    const action=waiting;
    waiting=null;
    if (data.error) {
      errors.push((action.file?action.file.name+" · ":"")+data.error);
      if (!action.file || data.error.includes("another window")) {
        stale=true;files=[];render();return;
      }
    } else state=data.summary;
    advance();
  });
  question.oninput=()=>{
    if (!active() && !stale && state?.items.length)
      status.querySelector("small").textContent=questionPending()?"Saving…":"Saved locally";
    buttons();
    scheduleQuestion();
  };
  function submit(demo) {
    if (active() || !state || (!demo && plan.disabled)) return;
    clearTimeout(delay);
    planning=true;
    used=!demo;
    render();
    send("plan",{question:demo?"How did weekend visits change after libraries extended their hours?":question.value,
      demo,revision:state.revision});
  }
  $("start").onsubmit=e=>{e.preventDefault();submit(false);};
  $("example").onclick=()=>submit(true);
  function close() {
    clearTimeout(delay);clearTimeout(watch);
    if(state) unsent=used || state.items.length ? "" : question.value;
    used=false;
    state=null;files=[];errors=[];waiting=null;stale=false;planning=false;
    pick.value="";
    buttons();
  }
  function open(data) {
    close();
    state=data;
    if (state.problem) {
      stale=true;
      errors=[state.problem];
    }
    const lim=state.limits;
    $("capacity").textContent="Up to "+lim.files+" PDF or TXT files · "+lim.fileMB+" MB each · "+lim.totalMB+" MB total";
    $("sourceRules").textContent="Use PDFs with selectable text (up to "+lim.pages+" pages) or UTF-8 text files. Up to "+
      lim.characters.toLocaleString()+" extracted characters per file.";
    question.value=state.question || (state.items.length ? "" : unsent);
    render();
  }
  return {active:blocked,open,close,retry(){planning=used=false;render();}};
};
