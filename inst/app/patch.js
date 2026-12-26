// The tools dialog sits over the current page. Decisions refer only to the
// revision returned for this view. The browser never supplies a verdict.
window.reviewrPatch=options=>{
  "use strict";
  const {el,action,row,show,request,content,dialog,runMap}=options;
  const labels={ready:"Not checked",checking:"Checking…",incomplete:"Checks incomplete",
    blocked:"Approval blocked",passed:"Ready for review",approved:"Approved",declined:"Declined",repair:"Repair requested"};
  const bar=(...children)=>{const group=el("div",null,"bar");group.append(...children);return group;};
  function detail(title,...children) {
    const box=el("details",null,"patch-detail");
    box.append(el("summary",title),...children);
    return box;
  }
  const short=hash=>hash.slice(0,10);
  const value=x=>x==null || x==="error"?"Unavailable":
    typeof x==="string" && Number.isFinite(Number(x))?String(Number(x)):String(x);
  function patches(data) {
    show("patches","Review a patch");
    content.append(el("p","Check a saved proposal against a pinned Git revision. Only an approved patch can be downloaded. Your checkout stays untouched.","muted"));
    if(data.rows.length) {
      content.append(el("h3","Saved tasks"));
      for(const item of data.rows) content.append(row(item.title,item.repo+" · "+labels[item.status]+" · "+
        new Date(item.created).toLocaleString(),"task-"+item.id,()=>request("patchOpen",item.id)));
    }
    content.append(el("h3","Practice with two changes"),
      el("p","Start with the replay’s fix for f and a second change to g. Look for a failure that the totals miss."),
      action("Open example","examplePatch",()=>request("patchExample"),data.rows.length?"":"primary"),
      detail("Use your own repository",el("p","Register a trusted local Git revision, a patch and an independent check list with dev/prepare-code.R. Reopen this list to choose the task. See the guide in README.md.")));
  }
  function result(r,test,data) {
    const item=el("div",null,"patch-case");
    const status=el("strong",r.outcome,"case-"+r.outcome.split(" ")[0]);
    item.append(bar(status,el("span",test.label)),el("small",test.file+" · "+test.fn+"("+test.input+") · Expected "+value(test.expected)),
      el("p","Base "+value(r.base)+" ("+r.before+")   →   Selected "+value(r.candidate)+" ("+r.after+")"));
    if(!r.expectedBase) item.append(el("p","Expected the base to "+test.base+". Check the revision and test contract.","patch-warning"));
    if(r.outcome!=="passed" && r.outcome!=="fixed") {
      const explanation=r.outcome==="new failure"?
        "This case passed on the base. A different fix cannot offset its failure. Inspect the selected changes in "+test.file+" or ask for a repair.":
        r.outcome==="existing failure"?"Both versions missed the expected value. This required check still blocks approval.":
        "A check was missing or inconsistent. Review the case and rerun the entire selection.";
      const details=detail("Ask about this failure",el("p",explanation,"muted"));
      for(const h of data.hunks.filter(h=>h.file===test.file && data.candidate.selected.includes(h.id)))
        details.append(el("pre",h.text));
      item.append(details);
    }
    return item;
  }
  function comparison(verdict,data) {
    const box=el("div");
    box.append(el("p",verdict.message));
    const rows=(verdict.rows||[]).slice();
    rows.sort((a,b)=>Number(a.after==="pass")-Number(b.after==="pass"));
    for(const r of rows) box.append(result(r,data.cases.find(t=>t.id===r.id),data));
    return box;
  }
  function patch(data) {
    const c=data.candidate, state=data.status, run=data.attempt;
    const checking=state==="checking", decided=!!data.decision;
    const change=(name,fields={})=>request("patchChange",data.id,{action:name,revision:data.revision,...fields});
    const back=()=>request("patches");
    const open=new Set(Array.from(content.querySelectorAll("[data-hunk][open]"),n=>n.dataset.hunk));
    show("patch","Review a patch",back);
    const banner=el("strong",labels[state],"patch-state "+state);
    banner.id="patchStatus";
    banner.setAttribute("role","status");
    content.append(bar(banner,el("small",data.repository+" · "+short(data.base))),
      el("h3",data.title),el("p","Local only · No cost · No automatic edits","muted"));
    if(data.history.length && !checking)content.append(action("Inspect checks","inspectPatch",()=>runMap.patch(data,(file,selection)=>{
      const h=data.hunks.find(h=>h.file===file && selection.includes(h.id));
      const target=h && content.querySelector('[data-hunk="'+h.id+'"]');
      if(target){target.open=true;target.querySelector("summary").focus();target.scrollIntoView({block:"center"});}
    })));
    if(data.dirty || data.head!==data.base) content.append(el("p",
      "Only the pinned commit is included. "+(data.dirty?"Uncommitted work was excluded. ":"")+
      (data.head!==data.base?"HEAD was "+short(data.head)+" at registration.":""),"patch-warning"));
    if(checking) {
      const active=el("p","Running the same cases twice on each version. You can close this panel.");
      content.append(active,action("Stop checks","stopChecks",()=>change("stop")));
      setTimeout(()=>{if(active.isConnected && dialog.open) request("patchOpen",data.id);},650);
    } else if(run?.verdict) content.append(comparison(run.verdict,data));
    if(state==="ready" && data.history.length)
      content.append(el("p","Selection changed. Earlier checks no longer apply.","patch-warning"));
    const choices=el("fieldset",null,"patch-choices");
    choices.append(el("legend",c.selected.length+" of "+data.hunks.length+" changes selected"));
    for(const h of data.hunks) {
      const input=Object.assign(el("input"),{type:"checkbox",id:"patch-"+h.id,checked:c.selected.includes(h.id),
        disabled:decided || checking || (c.selected.length===1 && c.selected[0]===h.id)});
      input.onchange=()=>change("select",{selected:data.hunks.filter(x=>
        document.getElementById("patch-"+x.id).checked).map(x=>x.id)});
      const label=el("label");
      label.append(input,el("span",h.file));
      const lines=h.text.trimEnd().split("\n");
      const pre=el("pre");
      for(const line of lines.slice(1)) pre.append(el("span",line+"\n",
        line.startsWith("+")?"added":line.startsWith("-")?"removed":""));
      const chunk=detail(lines[0],pre);
      chunk.dataset.hunk=h.id;
      chunk.open=open.has(h.id) || (data.hunks.length<=2 && lines.length<=8);
      choices.append(label,chunk);
    }
    content.append(choices);
    const contract=detail("Test plan · "+data.cases.length+" required cases",
      el("p","Two fresh runs per version. Only one-argument scalar R functions are supported. Network access is denied. Each file must have cases for every function."));
    for(const t of data.cases) contract.append(el("strong",t.label),el("p",t.id+" · "+t.file+" · "+t.fn+"("+t.input+") should return "+t.expected+". Expected base result · "+t.base));
    const proof=detail("Exact patch and revisions",el("pre",c.patch));
    for(const [name,v] of [["Base commit",data.base],["Base tree",data.baseTree],["Selected tree",c.tree],["Patch SHA-256",c.hash],["Test manifest",data.contract],["Runner",data.engine.runner]])
      proof.append(el("small",name),el("code",v));
    proof.append(el("p",data.engine.r+" · "+data.engine.platform+" · harnessr "+data.engine.harnessr,"muted"));
    content.append(contract,proof);
    if(data.history.length) {
      const log=detail("Check history ("+data.history.length+")");
      for(const item of data.history.slice().reverse()) {
        const prior=detail(labels[item.verdict.status]+" · "+new Date(item.created).toLocaleString(),
          el("small","Selected "+item.selected.join(", ")+" · Tree "+short(item.tree)),
          comparison(item.verdict,{...data,candidate:{selected:item.selected}}));
        log.append(prior);
      }
      content.append(log);
    }
    const actions=bar();
    actions.classList.add("patch-actions");
    if(!decided && !checking) {
      const verify=action(run?"Run again":"Check selection","checkPatch",()=>change("check"),state==="passed"?"quiet":"primary");
      if(state==="passed") actions.append(action("Review for approval","reviewPatch",()=>{
        show("confirmPatch","Approve this patch?",()=>patch(data));
        content.append(el("p","All "+data.cases.length+" cases passed twice. Approval records your decision and enables a download. It does not edit, commit or publish any files."),
          el("pre",c.patch),el("small","Patch SHA-256"),el("code",c.hash),
          bar(action("Approve patch","approvePatch",()=>change("approve",{confirmed:true,attempt:run.id,hash:c.hash}),"primary"),
              action("Back","cancelApproval",()=>patch(data),"quiet")));
      },"primary"));
      actions.append(verify,action("Request repair","repairPatch",()=>{
        show("requestRepair","Request a repair",()=>patch(data));
        const reason=Object.assign(el("textarea"),{id:"repairReason",maxLength:240,rows:3,placeholder:"What should change?"});
        reason.setAttribute("aria-label","Repair request");
        content.append(el("p","Save a request with this patch. No message will be sent. Register a new proposal to compare the repair."),reason,
          action("Save repair request","saveRepair",()=>change("repair",{reason:reason.value}),"primary"));
        reason.focus();
      },"quiet"),action("Decline","declinePatch",()=>{
        show("declinePatch","Decline this patch?",()=>patch(data));
        content.append(el("p","This ends the review. The proposal and check history stay available."),
          bar(action("Confirm decline","confirmDecline",()=>change("decline"),"primary"),action("Back","cancelDecline",()=>patch(data))));
      },"quiet"));
    } else if(decided) {
      content.append(el("p","Your decision · "+new Date(data.decision.created).toLocaleString()));
      if(data.decision.reason) content.append(el("p",data.decision.reason));
      if(state==="approved") actions.append(action("Download patch","downloadPatch",()=>document.getElementById("patchDownload").click(),"primary"));
    }
    content.append(actions);
  }
  return {patches,patch};
};
