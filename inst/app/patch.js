// The tools dialog sits over the current page. Decisions refer only to the
// revision returned for this view. The browser never supplies a verdict.
window.reviewrPatch=options=>{
  "use strict";
  const {el,action,row,show,request,poll,notice,content,dialog,runMap}=options;
  const labels={ready:"Not checked",checking:"Checking…",incomplete:"Checks incomplete",
    blocked:"Approval blocked",passed:"Ready for review",approved:"Approved",declined:"Declined",repair:"Repair requested"};
  const bar=(...children)=>{const group=el("div",null,"bar");group.append(...children);return group;};
  function detail(title,...children) {
    const box=el("details",null,"patch-detail");
    box.append(el("summary",title),...children);
    return box;
  }
  const short=hash=>hash.slice(0,10);
  const value=(x,t)=>x==null?"Unavailable":t.column?JSON.stringify(x):
    x==="error"?"Unavailable":typeof x==="string" && Number.isFinite(Number(x))?String(Number(x)):String(x);
  const target=t=>t.column?"Row "+t.key+" · "+t.column:t.fn+"("+[t.input].flat().join(", ")+")";
  const task=id=>request("patchOpen",id);
  function patches(data) {
    show("patches","Review a patch");
    content.append(el("p","Check a saved proposal against a pinned Git revision. Only an approved patch can be downloaded. Your checkout stays untouched.","muted"));
    if(data.rows.length) {
      content.append(el("h3","Saved tasks"));
      for(const item of data.rows) content.append(row((item.repair?"Repair · ":"")+item.title,item.repo+" · "+labels[item.status]+" · "+
        new Date(item.created).toLocaleString(),"task-"+item.id,()=>task(item.id)));
    }
    content.append(el("h3","Practice with two changes"),
      el("p","Start with the replay’s fix for f and a second change to g. Look for a failure that the totals miss."),
      action("Open example","examplePatch",()=>request("patchExample"),data.rows.length?"":"primary"),
      row("Try a calculation and a CSV table","Check the daily rate and its unit. Request a repair for the failing file.","exampleTable",()=>request("patchTable")),
      detail("Use your own repository",el("p","Register a trusted Git revision, an independent test plan and a patch or saved result.json with dev/prepare-code.R. See the user guide under Review a patch.")));
  }
  function focusHunk(id) {
    const box=content.querySelector('[data-hunk="'+id+'"]');
    if(box){box.open=true;box.querySelector("summary").focus();box.scrollIntoView({block:"center"});}
  }
  function result(r,test,data) {
    const item=el("div",null,"patch-case");
    const status=el("strong",r.outcome,"case-"+r.outcome.split(" ")[0]);
    item.append(bar(status,el("span",test.label)),el("small",test.file+" · "+target(test)+" · Expected "+value(test.expected,test)),
      el("p","Base "+value(r.base,test)+" ("+r.before+")   →   Selected "+value(r.candidate,test)+" ("+r.after+")"));
    if(!r.expectedBase) item.append(el("p","Expected the base to "+test.base+". Check the revision and test contract.","patch-warning"));
    if(r.outcome!=="passed" && r.outcome!=="fixed") {
      const explanation=r.outcome==="new failure"?
        "This case passed on the base. A different fix cannot offset its failure. Inspect the selected changes in "+test.file+" or ask for a repair.":
        r.outcome==="existing failure"?"Both versions missed the expected value. This required check still blocks approval.":
        "A check was missing or inconsistent. Review the case and rerun the entire selection.";
      const details=detail("Ask about this failure",el("p",explanation,"muted"));
      for(const h of data.hunks.filter(h=>h.file===test.file && data.candidate.selected.includes(h.id))) {
        details.append(el("pre",h.text));
        if(!data.historical) details.append(action("View "+h.file+" · "+h.id,null,()=>focusHunk(h.id),"case-jump quiet"));
      }
      item.append(details);
    }
    return item;
  }
  function repair(data) {
    const plan=data.repair;
    if(!plan) return;
    const panel=el("section",null,"repair-panel");
    content.append(panel);
    if(data.decision.reason) panel.append(el("strong","Your request"),el("p",data.decision.reason));
    if(plan.child) {
      panel.append(action("Open repair","openRepair",()=>task(plan.child),"primary"));
      return;
    }
    const check=(mode,proposal)=>request("patchRepair",data.id,{revision:data.revision,mode,proposal});
    panel.append(el("p","A repair opens as a separate task. All original cases run twice in isolation."));
    if(plan.omit) {
      panel.append(el("p","Restore the base version of "+plan.omit.files.join(", ")+
        ". Keep the other selected changes. This removes every edit in the listed files."));
      panel.append(action("Check without failing files","omitFailures",()=>check("omit"),"primary"));
    }
    const input=Object.assign(el("textarea"),{id:"repairDiff",rows:7,spellcheck:false,placeholder:"diff --git a/… b/…"});
    input.setAttribute("aria-label","Replacement Git patch");
    input.dataset.keep="";
    const run=action("Check revised patch","checkRepair",()=>check("replace",input.value),"primary");
    run.disabled=true;
    input.oninput=()=>{run.disabled=!input.value.trim();};
    const manual=detail("Supply a revised patch",el("p","Paste the complete Git diff against "+short(data.base)+
      ", including its final newline. Use only the original files. This replaces the entire selection."),input,run);
    manual.open=!plan.omit;
    panel.append(manual);
  }
  function comparison(verdict,data) {
    const box=el("div");
    box.append(el("p",verdict.message));
    const rows=(verdict.rows||[]).slice();
    rows.sort((a,b)=>Number(a.after==="pass")-Number(b.after==="pass"));
    for(const r of rows) box.append(result(r,data.cases.find(t=>t.id===r.id),data));
    return box;
  }
  // Drawing the panel again would move the page and close what is open. While
  // checks run, do that only for new information, and put the reader back.
  let watched=null;
  function watch(data,line) {
    watched={id:data.id,seen:JSON.stringify(data),line};
    setTimeout(function again(){
      if(watched?.line!==line || !line.isConnected || !dialog.open) return;
      poll("patchPoll",data.id);
      watched.timer=setTimeout(again,650);
    },650);
  }
  const part=node=>node.dataset.hunk || node.querySelector("summary").textContent.replace(/ [·(].*/,"");
  const parts=()=>Array.from(content.querySelectorAll(":scope > details,[data-hunk]"));
  function patchPoll(data) {
    if(!watched?.line.isConnected || watched.id!==data.id) return;
    if(data.error) {watched=null;return notice(data.error,true);}
    if(JSON.stringify(data)===watched.seen) return;
    const active=document.activeElement, y=dialog.scrollTop;
    const opened=new Map(parts().map(n=>[part(n),n.open]));
    const at=active.matches("summary") ? part(active.parentElement) : null;
    patch(data);
    for(const n of parts()) if(opened.has(part(n))) n.open=opened.get(part(n));
    dialog.scrollTop=y;
    const same=at!=null ? parts().find(n=>part(n)===at)?.querySelector("summary") :
      active.isConnected ? active : active.id && document.getElementById(active.id);
    same?.focus({preventScroll:true});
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
    if(state==="repair") repair(data);
    if(data.parent) content.append(bar(el("strong","Repair"),action("Open original request","openParent",()=>task(data.parent.id),"quiet")));
    if(data.run) {
      const saved=data.run.summary;
      const log=detail("Saved harnessr run · "+saved.status,el("p","The recorded outcome cannot approve this patch. The local checks below decide whether it qualifies."));
      for(const [i,r] of saved.rounds.entries()) log.append(el("p","Attempt "+(i+1)+" · "+r.verdict+
        (r.fails==null?"":" · Failures "+r.fails)));
      content.append(log);
    }
    if(data.history.length && !checking)content.append(action("Inspect checks","inspectPatch",()=>runMap.patch(data,(file,selection)=>{
      const h=data.hunks.find(h=>h.file===file && selection.includes(h.id));
      if(h) focusHunk(h.id);
    })));
    if(data.dirty || data.head!==data.base) content.append(el("p",
      "Only the pinned commit is included. "+(data.dirty?"Uncommitted work was excluded. ":"")+
      (data.head!==data.base?"HEAD was "+short(data.head)+" at registration.":""),"patch-warning"));
    if(checking) {
      const active=el("p","Running the same cases twice on each version. You can close this panel.");
      content.append(active,action("Stop checks","stopChecks",()=>change("stop")));
      watch(data,active);
    } else if(run?.verdict) content.append(comparison(run.verdict,data));
    if(state==="ready" && data.history.length)
      content.append(el("p","Selection changed. Earlier checks no longer apply.","patch-warning"));
    const choices=el("fieldset",null,"patch-choices");
    choices.append(el("legend",c.selected.length+" of "+data.hunks.length+" changes selected"));
    for(const h of data.hunks) {
      const input=Object.assign(el("input"),{type:"checkbox",id:"patch-"+h.id,checked:c.selected.includes(h.id),
        disabled:decided || checking || (c.selected.length===1 && c.selected[0]===h.id)});
      input.onchange=()=>{
        const selected=data.hunks.filter(x=>document.getElementById("patch-"+x.id).checked).map(x=>x.id);
        // Keep displaying the saved selection if the server refuses the change.
        input.checked=c.selected.includes(h.id);
        change("select",{selected});
      };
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
      el("p","Two fresh runs per version with network access disabled. Check each R function and every changed CSV cell. Results cover these cases only."));
    for(const t of data.cases) contract.append(el("strong",t.label),el("p",t.id+" · "+t.file+" · "+target(t)+" should return "+value(t.expected,t)+". Expected base result · "+t.base));
    const proof=detail("Exact patch and revisions",el("pre",c.patch));
    for(const [name,v] of [["Base commit",data.base],["Base tree",data.baseTree],["Selected tree",c.tree],["Patch SHA-256",c.hash],["Test manifest",data.contract],["Runner",data.engine.runner]])
      proof.append(el("small",name),el("code",v));
    proof.append(el("p",data.engine.r+" · "+data.engine.platform+" · harnessr "+data.engine.harnessr,"muted"));
    if(data.run) proof.append(el("small","Registered result SHA-256"),el("code",data.run.result),
      el("small","Original patch SHA-256"),el("code",data.run.patch));
    if(data.parent) proof.append(el("small","Previous selection SHA-256"),el("code",data.parent.hash));
    content.append(contract,proof);
    if(data.history.length) {
      const log=detail("Check history ("+data.history.length+")");
      for(const item of data.history.slice().reverse()) {
        const prior=detail(labels[item.verdict.status]+" · "+new Date(item.created).toLocaleString(),
          el("small","Selected "+item.selected.join(", ")+" · Tree "+short(item.tree)),
          comparison(item.verdict,{...data,historical:true,candidate:{selected:item.selected}}));
        log.append(prior);
      }
      content.append(log);
    }
    const actions=bar();
    actions.classList.add("patch-actions");
    if(!decided && !checking) {
      const verify=action(run?"Run again":"Check selection","checkPatch",()=>change("check"),["blocked","passed"].includes(state)?"quiet":"primary");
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
        reason.dataset.keep="";
        reason.setAttribute("aria-label","Repair request");
        content.append(el("p","Save your reason to close this review. Then check a repair separately. The request stays on this computer."),reason,
          action("Save repair request","saveRepair",()=>change("repair",{reason:reason.value}),"primary"));
        reason.focus();
      },state==="blocked"?"primary":"quiet"),action("Decline","declinePatch",()=>{
        show("declinePatch","Decline this patch?",()=>patch(data));
        content.append(el("p","This ends the review. The proposal and check history stay available."),
          bar(action("Confirm decline","confirmDecline",()=>change("decline"),"primary"),action("Back","cancelDecline",()=>patch(data))));
      },"quiet"));
    } else if(decided) {
      content.append(el("p","Your decision · "+new Date(data.decision.created).toLocaleString()));
      if(data.decision.reason && !data.repair) content.append(el("p",data.decision.reason));
      if(state==="approved") actions.append(action("Download patch","downloadPatch",()=>document.getElementById("patchDownload").click(),"primary"));
    }
    content.append(actions);
  }
  return {patches,patch,patchPoll};
};
