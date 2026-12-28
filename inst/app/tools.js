// Project utilities are opened on demand. The draft and source stay mounted.
window.reviewrTools = options => {
  "use strict";
  const {current,ready,open,runMap}=options;
  const $=id=>document.getElementById(id);
  const dialog=$("utility"), content=$("toolsContent"), msg=$("toolsMsg");
  const names=["Plan","Gather","Screen","Extract","Draft"];
  const el=(tag,text,cls)=>{
    const node=document.createElement(tag);
    if(text!=null) node.textContent=text;
    if(cls) node.className=cls;
    return node;
  };
  function action(text,id,fn,cls="") {
    const b=el("button",text,cls);
    b.type="button";
    if(id) b.id=id;
    b.onclick=fn;
    return b;
  }
  function row(title,detail,id,fn) {
    const b=action(null,id,fn,"tool-row");
    const body=el("span");
    body.append(el("strong",title),el("small",detail));
    b.append(body,el("span","›","tool-arrow"));
    return b;
  }
  let pending=false,discardReply=false,view="",shortcut="";
  function notice(text,error=false) {
    msg.textContent=text;
    msg.hidden=!text;
    msg.classList.toggle("problem",error);
  }
  function loading(state,message) {
    pending=state;
    content.inert=state;
    content.setAttribute("aria-busy",String(state));
    $("toolsBack").disabled=state;
    notice(message);
  }
  function request(op,id,fields={}) {
    if(pending) return;
    loading(true,op==="snapshot"?"Saving and verifying a local backup…":
      op==="restore"?"Verifying and restoring a new copy…":"Loading…");
    Shiny.setInputValue("utility",{op,id,...fields,project:current()?.id},{priority:"event"});
  }
  // Ask for progress without blocking the panel. A click during the wait
  // still works, and its own reply replaces this one.
  function poll(op,id) {
    if(pending) return false;
    Shiny.setInputValue("utility",{op,id,project:current()?.id},{priority:"event"});
    return true;
  }
  // Forms that record a change mark their text fields. Closing or going back
  // would lose typed words, so ask first. A preview holds them until saved.
  // A field can drop a line break from its saved value, so ignore those.
  const plain=text=>text.replace(/[\r\n]/g,"");
  const fields=()=>Array.from(content.querySelectorAll("[data-keep]"));
  const altered=n=>plain(n.value)!==plain(n.defaultValue);
  const typed=()=>fields().some(altered);
  // A form set aside for its preview or a source page is still unsaved.
  let held=[];
  const release=()=>{held=[];};
  const hold=()=>{const was=held;held=[...was,...fields()];return ()=>{held=was;};};
  const waiting=()=>held.some(altered) || typed() || !!content.querySelector("[data-unsaved]");
  let discarding=false;
  function keep(e,leave) {
    e.preventDefault();
    e.stopImmediatePropagation();
    notice("Your changes are not saved. Keep editing, or discard them.",true);
    const drop=action("Discard changes","toolsDiscard",()=>{
      discarding=true;
      try {leave();} finally {discarding=false;}
    },"stop");
    msg.append(" ",drop);
    msg.scrollIntoView({block:"nearest"});
  }
  function show(name,title,back=menu) {
    view=name;
    // A home shortcut skips the tools menu. Escape returns to its launcher.
    if (shortcut===name && back===menu) back=null;
    content.classList.toggle("tool-menu",name==="menu");
    $("toolsBack").hidden=!back;
    $("toolsBack").onclick=back;
    $("toolsTitle").textContent=title;
    content.replaceChildren();
    dialog.scrollTop=0;
    $("toolsTitle").focus({preventScroll:true});
    notice("");
  }
  const library=window.reviewrLibrary({el,action,row,show,request,content,notice,current,ready,dialog,hold,release});
  const controls=window.reviewrControls({el,action,row,show,request,content,notice,current,ready});
  const runs=window.reviewrRuns({runMap,el,action,row,show,request,content,notice,current,ready,open,dialog});
  const patchesUI=window.reviewrPatch({runMap,el,action,row,show,request,poll,content,notice,dialog});
  function menu() {
    shortcut="";
    release();
    show("menu","Project tools",null);
    const job=current();
    const group=title=>content.append(el("h3",title,"tool-section"));
    if (job) {
      content.append(el("p",job.question,"tool-question"));
      if (job.state==="complete") {
        group("Evidence");
        content.append(row("Source library","Review metadata, group editions and link evidence.","library",()=>library.open()));
        controls.menu(job);
      }
      group("Workflow");
      content.append(row("Workflow runs","Compare runs or revise a workflow.","runs",()=>request("runs")),
        row("Run history","Inspect completed, stopped and interrupted attempts.","attempts",()=>request("attempts")));
    }
    group("Code");
    content.append(row("Review a patch","Check a proposed R or CSV change against its base.","patches",()=>request("patches")),
      row("Coding replay","Explore a worked repair or open a saved result.","coding",()=>request("coding")));
    group("Project");
    content.append(row("Backups","Save a local copy or restore a previous review.","backups",()=>request("backups")));
    if(job) controls.limits();
    content.append(row("Citation trial","Practice with three fictional reports.","citationTrial",trial),
      row("Earlier reader","Import a database backup and browse its review history.","archives",()=>request("archives")));
  }
  $("tools").onclick=()=>{
    if (!dialog.open) dialog.showModal();
    // Closing a reader does not cancel its server request. Keep the new
    // menu inert until that reply arrives, then discard the old view.
    discardReply=pending;
    menu();
    if(pending) notice("Finishing the previous request…");
  };
  $("workflowRuns").onclick=()=>{
    if (pending) return;
    dialog.showModal();
    show("runs","Workflow runs");
    request("runs");
  };
  dialog.addEventListener("close",()=>{
    release();
    if(view==="practice") {
      content.replaceChildren();
      Shiny.setInputValue("closeRehearsal",true,{priority:"event"});
    }
  });
  $("toolsBack").addEventListener("click",e=>{
    if(!discarding && typed()) keep(e,()=>$("toolsBack").click());
  },true);
  $("toolsDone").onclick=e=>{
    if(!discarding && waiting()) keep(e,()=>dialog.close());
    else dialog.close();
  };
  // Handle the key itself. The browser can close a dialog on a second Escape
  // without asking the page.
  // While a reply loads, the focus is on the page and not in the dialog.
  document.addEventListener("keydown",e=>{
    if(e.key!=="Escape" || e.isComposing || !dialog.open) return;
    if(e.target!==document.body && !dialog.contains(e.target)) return;
    if(!pending && view!=="menu" && !$("toolsBack").hidden) {e.preventDefault();$("toolsBack").click();}
    else if(waiting()) keep(e,()=>dialog.close());
  });
  window.addEventListener("beforeunload",e=>{
    if(!dialog.open || !waiting()) return;
    e.preventDefault();
    e.returnValue="";
  });
  dialog.oncancel=e=>{
    if (view!=="menu" && !pending && !$("toolsBack").hidden) { e.preventDefault(); $("toolsBack").click(); }
  };
  const time=v=>v?new Date(v).toLocaleString():"Time unavailable";
  function trial() {
    show("trial","Local citation trial");
    content.append(el("p","Compare two claims and two findings with the Harbor and Maple reports. Check why Orchard was left out."),
      el("p","You can reveal the assessment after each check. Only your own saved verdicts count toward progress.","hint"),
      action("Create practice review","prepareTrial",()=>{
        if (!ready()) return notice("Wait for your edits to finish saving, then try again.",true);
        dialog.close();
        options.trial();
      },"primary"),el("p","Creates a separate project. No external calls or charges.","muted"));
  }
  function manualPage(data) {
    if (data.project!==current()?.id || view!=="manualPage") return;
    show("manualPage",data.name,null);
    const bar=el("div",null,"bar");
    const load=page=>request("manualPage",data.index,{page});
    const previous=action("Previous","manualPrev",()=>load(data.page-1),"quiet");
    const next=action("Next","manualNext",()=>load(data.page+1),"quiet");
    previous.disabled=data.page===1;
    next.disabled=data.page===data.count;
    bar.append(previous,el("span","Page "+data.page+" of "+data.count),next);
    const text=el("p",data.text || "No text on this page.","manual-text");
    content.append(el("p",data.reason,"hint"),bar);
    if (data.image?.png) {
      const img=el("img",null,"manual-image");
      img.src="data:image/png;base64,"+data.image.png;
      img.alt=data.name+", page "+data.page+". Select Text view to read the extracted text.";
      content.append(img);
      text.hidden=true;
      const mode=action("Text view","manualMode",()=>{
        img.hidden=!img.hidden;
        text.hidden=!img.hidden;
        mode.textContent=img.hidden?"PDF view":"Text view";
      },"quiet");
      bar.append(mode);
    } else if (data.pdf) content.append(el("small","PDF view unavailable. Showing extracted text."));
    content.append(text);
  }
  function backups(data) {
    show("backups","Backups");
    const job=current();
    if (job) {
      const active=["running","dispatching"].includes(job.state);
      const save=action("Create backup","snapshot",()=>{
        if(!ready()) return notice("Wait for your edits to finish saving, then try again.",true);
        request("snapshot");
      },"primary");
      save.disabled=active;
      content.append(el("p",job.question,"tool-question"),save);
      if (active) content.append(el("p","Pause or stop this review before backing it up.","hint"));
    }
    if (data.saved) notice("Backup saved and verified.");
    content.append(el("p","These backups save one review. Find them under Backups in your projects folder.","hint"));
    const all=el("details");
    const choice=$("recovered")?"Back up a recovered copy":"Back up my usual workspace";
    all.append(el("summary","How do I back up all my reviews?"),
      el("p","Save your work and stop any active jobs. Stop the server with Control-C in Terminal. Open Manage backups.command in the reviewr folder and choose "+choice+". Keep another copy on a private drive.","hint"));
    content.append(all);
    if (!data.backups.length) content.append(el("p","No backups yet.","muted"));
    for (const b of data.backups) {
      const item=el("section",null,"tool-item");
      item.append(el("strong",b.question),el("small",time(b.created)+" · "+b.state+" · "+
        b.revisions+(b.revisions===1?" revision":" revisions")+(b.reason==="upgrade"?" · Before upgrade":"")));
      item.append(el("small","Folder · "+b.id),action("Restore as copy",null,()=>request("restore",b.id),"restore"));
      content.append(item);
    }
  }
  function restored(data) {
    show("restored","Copy restored",()=>request("backups"));
    content.append(el("p","The original review is unchanged. You can find the copy under Recent reviews."),
      action("Open restored review","openCopy",()=>{
        if (!ready()) return notice("Wait for your edits to finish saving.",true);
        dialog.close();
        open(data.id);
      },"primary"));
  }
  function attempts(data) {
    show("attempts","Run history");
    content.append(el("p","Most recent first. Only an explicit start or resume begins another attempt.","muted"),
      action("Refresh","refreshRuns",()=>request("attempts")));
    if (!data.runs.length) content.append(el("p","This review has not started yet."));
    data.runs.forEach((r,i)=>{
      const item=el("div",null,"tool-item");
      item.append(el("strong","Attempt "+(data.runs.length-i)+" · "+r.state),
        el("p",r.first?"Started at "+names[r.first-1]+" · Last step "+names[r.step-1]:"Earlier run · Step history unavailable"),
        el("small",time(r.started)+(r.finished?" to "+time(r.finished):"")),
        action("Inspect attempt","inspect-"+r.id,()=>runMap.reading(r.id,r.step)));
      content.append(item);
    });
  }
  function coding(data) {
    show("coding","Coding replay");
    const bar=el("div",null,"bar");
    bar.append(el("span",data.example?"Recorded example · Read only":"Local result · Read only","tag"),
      el("span","","spacer"),action("Open result.json","readResult",()=>$("codingFile").click()));
    content.append(bar,el("h3",data.title));
    const state=data.applied===true?"Applied by the original run":data.applied===false?"No patch applied":"Application unknown";
    const detail=data.example?"harnessr "+data.engine+" · "+data.test:
      (data.steps==null?"Step count unknown":data.steps+" steps")+" · "+(data.calls==null?"Call count unknown":data.calls+" calls");
    content.append(el("p",detail,"muted"),el("p","Run status · "+data.status+" · "+state,"hint"));
    const flow=el("div",null,"replay-steps");
    flow.setAttribute("role","group");
    flow.setAttribute("aria-label","Recorded attempts");
    const info=el("section",null,"attempt-info");
    info.setAttribute("aria-live","polite");
    const rounds=data.rounds||[];
    function select(i) {
      Array.from(flow.children).forEach((b,n)=>b.setAttribute("aria-pressed",String(i===n)));
      const r=rounds[i];
      const title=(i===0?"Initial attempt":"Repair "+i)+" · "+r.verdict;
      info.replaceChildren(el("strong",title),
        el("p",(r.step==null?"Step unknown":"Step "+r.step)+" · "+
          (r.fails==null?"Failure count unknown":r.fails===1?"1 failure":r.fails+" failures"),"muted"));
      if (data.example) {
        const before=i?data.changes[i-1]:data.base;
        info.append(el("small",data.path+" · Scripted change"),
          el("pre","− f <- function(x) "+before+"\n+ f <- function(x) "+data.changes[i]),
          el("p",r.detail));
      }
    }
    rounds.forEach((r,i)=>{
      const node=action("",null,()=>select(i),"round");
      node.append(el("strong","Attempt "+(r.round??i+1)),el("span",r.verdict,"decision "+(r.verdict==="passed"?"verified":r.verdict==="failed"?"incorrect":"")));
      flow.append(node);
    });
    if (rounds.length) {
      content.append(flow,info,action("Inspect attempts","inspectReplay",()=>runMap.coding(data.map,
        Array.from(flow.children).findIndex(b=>b.getAttribute("aria-pressed")==="true")+1)));
      select(rounds.length-1);
    } else content.append(el("p","No test attempts were recorded."));
    if (data.example) {
      const patch=el("details");
      patch.append(el("summary","Inspect returned patch"),el("pre",data.patch));
      content.append(patch,action("Try the independent checks","fromReplay",()=>request("patches")));
    } else {
      if(data.tasks?.length) {
        content.append(el("h3","Registered patches for this result"));
        for(const t of data.tasks) content.append(row(t.title,t.repo+" · Open independent checks",
          "registered-"+t.id,()=>request("patchOpen",t.id)));
      } else content.append(el("p","To check its patch, register this result with the local checkout and test plan using dev/prepare-code.R.","muted"));
      content.append(action("Return to example","showExample",()=>request("coding")));
    }
    content.append(el("p","These are the runner’s recorded outcomes. Reviewing them does not execute commands or certify the change.","hint"));
  }
  function archives(data) {
    show("archives","Earlier reader");
    content.append(el("p","Close the earlier reader first. Select a standalone backup of reviews.sqlite3 to copy all recorded revisions into a read-only archive."),
      action("Import database copy","chooseReader",()=>$("legacyFile").click(),"primary"),
      el("p","The old database remains untouched. PDF files are not included.","hint"));
    for (const a of data.archives) content.append(row(a.project,a.items+" items · "+a.revisions+" revisions · "+time(a.created),null,()=>request("archive",a.id)));
  }
  function archive(data) {
    show("archive","Review history",()=>request("archives"));
    if (data.imported && data.logged) notice("All revisions in this file were preserved. If the earlier reader was open or closed unexpectedly, "+
      "its newest decisions can be in a separate file. Check that the latest one is listed. If it is missing, open and close the reader, then import again.",true);
    else if (data.imported) notice("Database copy verified. All revisions were preserved.");
    const search=el("input");search.type="search";search.id="archiveFilter";
    search.placeholder="Search claims, findings or notes";
    search.setAttribute("aria-label",search.placeholder);
    const list=el("div"),count=el("p",null,"hint");
    content.append(search,count,list);
    function filter() {
      const term=search.value.toLowerCase();
      const rows=data.rows.filter(r=>[r.kind,r.id,r.status,r.text,r.quote,r.notes].join(" ").toLowerCase().includes(term));
      list.replaceChildren();
      count.textContent=rows.length+" of "+data.rows.length+" revisions · Read only";
      let shown=0;
      function more() {
        for(const r of rows.slice(shown,shown+30)) {
          const section=el("details",null,"record");
          section.append(el("summary",r.kind+" "+r.id+" · Revision "+r.revision+" · "+r.status.replaceAll("_"," ")));
          if (r.text) section.append(el("p",r.text));
          if (r.quote) section.append(el("p","“"+r.quote+"”"));
          section.append(el("small",(r.page?"Quote p. "+r.page+" · ":"")+(r.result?"Result p. "+r.result+" · ":"")+time(r.updated)),
            el("p",r.notes||"No note","stored-note"));
          list.append(section);
        }
        shown+=30;
        if (shown<rows.length) {
          const button=action("Show more",null,()=>{button.remove();more();});
          list.append(button);
        }
      }
      more();
    }
    search.oninput=filter;
    filter();
  }
  let uploading=false;
  for(const id of ["codingFile","legacyFile","originalFile"]) {
    $(id).addEventListener("change",()=>{
      if (!$(id).files.length) return;
      uploading=true;
      loading(true,"Checking the local file…");
    });
    // A refused upload never reaches our server code, so no reply will
    // release the dialog. Shiny reports it only on its own hidden control.
    new MutationObserver(()=>{
      const bar=$(id+"_progress").querySelector(".progress-bar-danger");
      if (!bar || !uploading) return;
      uploading=false;
      const text="This file could not be added. "+(bar.textContent.trim() || "The upload stopped")+". Files can be up to 61 MB.";
      $(id).value="";
      loading(false,"");
      if(discardReply || !dialog.open) {discardReply=false;options.problem(text);}
      else notice(text,true);
    }).observe($(id+"_progress"),{subtree:true,attributes:true,childList:true});
  }
  Shiny.addCustomMessageHandler("utility",message=>{
    if(message.view==="patchPoll") {
      if(!pending && dialog.open && view==="patch") patchesUI.patchPoll(message.data);
      return;
    }
    loading(false,"");
    uploading=false;
    const problem=message.view==="problem" && message.data.message;
    // Closing the dialog does not undo a request. Say so if it failed.
    if(discardReply || !dialog.open) {
      discardReply=false;
      if(problem && dialog.open) notice(problem,true);
      else if(problem) options.problem(problem);
      return;
    }
    if (problem) notice(problem,true);
    else ({backups,restored,attempts,coding,archives,archive,manualPage,...patchesUI,...controls.views,...library.views,...runs})[message.view](message.data);
  });
  return {code(op) {
    if(pending || !["patches","coding"].includes(op)) return;
    dialog.showModal();
    shortcut=op;
    show(op,op==="patches"?"Review a patch":"Coding replay");
    request(op);
  },find(index) {
    if(dialog.open) return;
    discardReply=pending;
    shortcut="";
    dialog.showModal();
    library.findPapers(index);
    if(pending) notice("Finishing the previous request…");
  },compare(selection,select) {
    if(pending || dialog.open) return false;
    shortcut="";
    dialog.showModal();
    library.compare(selection,select);
    return true;
  },evidence(id) {
    if (pending) return;
    shortcut=id==null?"library":"";
    dialog.showModal();
    library.open(id);
  },manual(index) {
    if (pending) return;
    dialog.showModal();
    show("manualPage","Unmatched paper",null);
    request("manualPage",index,{page:1});
  }};
};
