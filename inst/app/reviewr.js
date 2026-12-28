(() => {
  "use strict";
  const $ = id => document.getElementById(id);
  const el = (tag, text, cls) => {
    const x = document.createElement(tag);
    if (text != null) x.textContent = text;
    if (cls) x.className = cls;
    return x;
  };
  function button(label, onClick, cls = "") {
    const b = el("button", label, cls);
    b.type = "button";
    b.onclick = onClick;
    return b;
  }
  const names = window.reviewrWorkflow.labels;
  const verdict = {unreviewed:"Unreviewed", verified:"Verified", incorrect:"Incorrect",
    needs_investigation:"Needs investigation"};
  let job, selected = 0, request = 0, target = null, busy = false;
  let thread=[], threadOpen=false;
  let form;
  const tell = message => { $("announcement").textContent = message; };
  function send(op, data = {}) {
    $("warning").hidden = true;
    Shiny.setInputValue("command", {op, project:job?.id, ...data}, {priority:"event"});
  }
  function warn(text) {
    $("warning").replaceChildren(el("span",text),
      button("Dismiss",() => {$("warning").hidden = true;},"quiet"));
    $("warning").hidden = false;
  }
  const reading=window.reviewrReading, workflow=window.reviewrWorkflow;
  let place, incoming=null, restoring=false;
  const drafts=new Map();
  const context=window.reviewrContext({el,button,current:()=>job,queue:(id,choice)=>writer.fromDiscussion(id,choice),viewSource:c=>citation(c)});
  const writer=window.reviewrWriting({el,button,current:()=>job,place:()=>place,render,
    askParagraph:context.askParagraph,
    compare:(selection,select)=>projectTools.compare(selection,select),
    openSource:citation,leaveSource(){if(target || incoming)closeSource();},canSwitch:within=>!busy && !selected && (within || (!incoming && !target))});
  function remember() {
    if (!job || !place || restoring || !keyReady()) return;
    if (selected && selected!==5) {
      place.step=selected;
      place.stepY=scrollY;
    } else if (target) {
      reading.captureSource(target,form);
    } else if (writer.inEditor()) {
      if(place.cursor) place.cursor.y=scrollY;
    } else {
      place.draft.y=scrollY;
      place.draft.width=innerWidth;
      place.draft.exclusions=!!$("excluded")?.open;
      const active=document.activeElement;
      if (active?.classList.contains("citation")) place.draft.focus=active.id;
    }
    place.discussion=threadOpen;
    reading.defer();
  }
  function keyReady() {
    return job?.state==="complete" && !$("project").hidden;
  }
  window.addEventListener("scroll",remember,{passive:true});
  document.addEventListener("focusin",remember);
  document.addEventListener("selectionchange",()=>{
    if (!keyReady() || restoring || !place) return;
    if (target) { if (document.activeElement===form?.note) remember(); }
    else if (!selected && window.getSelection()?.anchorNode?.parentElement?.classList.contains("claim-text"))
      reading.captureDraft();
  });
  window.addEventListener("pagehide",()=>{remember();reading.write();});
  window.addEventListener("beforeunload", e => {
    if (!needsBackup() && !busy && !intake.active()) return;
    e.preventDefault();
    e.returnValue = "";
  });
  // Copied PDF and terminal text can hold a null character. The server's
  // reader stops there and would save only the words before it.
  window.addEventListener("input",e=>{
    const node=e.target;
    if (typeof node.value!=="string" || !node.value.includes("\0")) return;
    const clean=text=>text.replaceAll("\0","");
    const from=clean(node.value.slice(0,node.selectionStart ?? 0)).length;
    const to=clean(node.value.slice(0,node.selectionEnd ?? 0)).length;
    node.value=clean(node.value);
    if (node.selectionStart!=null) node.setSelectionRange(from,to);
  },true);
  // Nothing can be saved once the server stops. An open dialog covers the
  // page, so say it there too.
  window.jQuery(document).on("shiny:disconnected",()=>{
    if (document.querySelector(".stopped")) return;
    for (const place of [document.body,...document.querySelectorAll("dialog")]) {
      const note=el("div",null,"stopped");
      note.setAttribute("role","alert");
      note.append(el("strong","reviewr has stopped. New changes are not being saved."),
        el("span","Copy any text you still need, open reviewr again and reload this page."));
      place.prepend(note);
    }
  });
  const runMap=window.reviewrMap({el,button,current:()=>job,inspect,
    ready:()=>!busy && !needsBackup() && !incoming && !intake.active() && !writer.unsaved(),
    open:id=>{if(leaveProject())send("open",{id});}});
  const projectTools=window.reviewrTools({runMap,
    current:()=>job,problem:warn,
    ready:()=>!busy && !needsBackup() && !incoming && !intake.active(),
    open:id=>{if (leaveProject()) send("open",{id});},
    trial:()=>{if (leaveProject()) send("trial");}
  });
  // Only one render at a time. During a burst keep just the last destination.
  // A reply can release the slot without being allowed to update the screen.
  let sent=null, queued=null;
  function dispatchPage() {
    if (sent || !queued) return;
    sent=queued;
    queued=null;
    send("source",sent);
  }
  function askPage(claim,page,opening=false) {
    queued={id:claim.id,page,opening,project:job.id,request:++request};
    $("companion").setAttribute("aria-busy","true");
    $("sourceProgress").textContent="Opening page "+page+" · "+claim.name;
    dispatchPage();
  }
  function endProgress() {
    $("companion").removeAttribute("aria-busy");
    $("sourceProgress").textContent="";
  }
  function receivePage(data) {
    if (sent?.request!==data.request || sent?.project!==data.project) return false;
    sent=null;
    dispatchPage();
    if (data.request!==request || data.project!==job?.id) return false;
    endProgress();
    return true;
  }
  function cancelPage() {
    request++;
    queued=null;
    incoming=null;
    endProgress();
  }
  function resetPanel() {
    cancelPage();
    target=null;
    form=null;
    $("companion").hidden=true;
    $("work").classList.remove("split");
    $("companion").replaceChildren();
    document.querySelector(".citation[aria-current],.linked-source[aria-current]")?.removeAttribute("aria-current");
  }
  // Keep the mounted document, editor and source until the server has
  // checked the destination. A failed switch leaves the reader in place.
  let switching=false;
  function switchingToProject(value) {
    switching=value;
    for (const node of document.querySelectorAll("header,main")) node.inert=value;
    if (value) tell("Opening review…");
  }
  function leaveProject() {
    if (switching || busy || intake.active()) return false;
    if (needsBackup()) {
      $("warning").textContent="Your draft is still saving. Wait for confirmation before leaving.";
      $("warning").hidden=false;
      return false;
    }
    remember();
    switchingToProject(true);
    return true;
  }
  function finishSwitch() {
    switchingToProject(false);
    reading.detach();
    place=null;
    restoring=false;
    writer.reset();
    drafts.clear();
    resetPanel();
  }
  function alignCitation() {
    if (target && writer.inEditor()) return writer.locate();
    if (!target || $("companion").hidden || matchMedia("(max-width: 800px)").matches) return;
    const draft=$("document");
    const text=$("text-"+target.id);
    if (!text) return;
    const row=text.getBoundingClientRect(),bounds=draft.getBoundingClientRect();
    const available=Math.min(draft.clientHeight,innerHeight);
    if (row.top<bounds.top+12 || row.bottom>bounds.top+available-36)
      draft.scrollTop+=row.top-bounds.top-Math.max(16,(available-row.height)/3);
  }
  window.addEventListener("resize",alignCitation);
  function closeSource() {
    if (busy) return;
    const id=target?.id;
    restoring=true;
    resetPanel();
    place.source=null;
    if (writer.inEditor()) {
      writer.returnHere();
      restoring=false;
      reading.write();
      return;
    }
    refreshCoverage();
    const changed=id && place.draft.focus!=="open-"+id;
    if (id) place.draft.focus="open-"+id;
    reading.restoreDraft(place.draft.focus);
    if (changed) $(place.draft.focus)?.scrollIntoView({block:"nearest"});
    restoring=false;
    remember();
    reading.write();
  }
  function returnToWork() {
    selected=0;
    place.step=0;
    const src=place.source;
    render();
    if (src && form && target) {
      $("companion").hidden=false;
      $("work").classList.add("split");
      $("open-"+target.id)?.setAttribute("aria-current","true");
      reading.restoreSource(form,src);
      alignCitation();
    } else if (src) {
      const claim=[...job.claims,...job.findings].find(c=>c.id===src.id);
      if (claim) citation(claim,src);
    } else if (writer.inEditor()) writer.returnHere();
    else if (job.state==="complete") reading.restoreDraft();
    else $("step-"+job.step)?.focus();
    remember();
  }
  function inspect(i) {
    if (busy || incoming || writer.unsaved()) return;
    if (job.state==="complete" && i===5) {
      if (selected) returnToWork();
      else if (target) closeSource();
      return;
    }
    if (!selected && keyReady()) {
      if (target) reading.captureSource(target,form);
      else if(!writer.inEditor()) reading.captureDraft();
    }
    selected=i;
    place.step=i;
    $("companion").hidden=true;
    $("work").classList.remove("split");
    render();
    $("document").querySelector("h2")?.focus();
    remember();
  }
  function syncLink(id) {
    const url=new URL(location.href);
    if (!url.searchParams.has("project")) return;
    if (id) url.searchParams.set("project",id);
    else url.searchParams.delete("project");
    history.replaceState(history.state,"",url);
  }
  let landing=null;
  const start=window.reviewrStart({el,button,send,tools:projectTools,open(id,tool) {
    if(!leaveProject()) return;
    landing={id,tool};
    send("open",{id});
  }});
  function home(data) {
    syncLink(null);
    job = null;
    selected = 0;
    $("project").hidden = true;
    $("welcome").hidden = false;
    $("question").value = "";
    $("plan").disabled = true;
    $("example").disabled = false;
    landing=null;
    start.reset();
    intake.open(data);
    $("question").focus();
  }
  function hideHistory() {
    $("history").hidden = true;
    $("recent").setAttribute("aria-expanded","false");
  }
  $("new").onclick = () => {if (leaveProject()) { hideHistory(); send("new"); }};
  $("recent").onclick = () => {
    if (!$("history").hidden) return hideHistory();
    send("recent");
    $("history").hidden = false;
    $("recent").setAttribute("aria-expanded","true");
  };
  document.addEventListener("click", e => {
    if (!e.target.closest("#history,#recent")) hideHistory();
  });
  document.addEventListener("keydown", e => {
    // Native dialogs own Escape, including the workflow map over a restored PDF.
    if (switching || document.querySelector("dialog[open]")) return;
    if (e.key !== "Escape" || e.isComposing || e.target.closest("textarea,input,select,[contenteditable]")) return;
    if (!$("history").hidden) { hideHistory(); $("recent").focus(); }
    else if (selected) returnToWork();
    else if (target || incoming) closeSource();
    else if (place?.expanded) $("expand").click();
    else if ($("showWorkflow").offsetWidth && $("showWorkflow").getAttribute("aria-expanded")==="true") {
      $("showWorkflow").click();
      $("showWorkflow").focus();
    }
  });
  Shiny.addCustomMessageHandler("home",data=>{
    finishSwitch();
    home(data);
  });
  Shiny.addCustomMessageHandler("recent", data => {
    start.recent(data.reviews);
    const box = $("history");
    box.replaceChildren(el("p","Recent reviews","eyebrow"));
    if (!data.reviews.length) box.append(el("p","Your saved reviews will appear here.","muted"));
    for (const r of data.reviews) {
      const b = button(r.question, () => {
        if (leaveProject()) { hideHistory(); send("open", {id:r.id}); }
      });
      b.append(el("small",(r.restored?"Restored copy · ":r.linked?"Revision "+r.id.slice(0,7)+" · ":"")+new Date(r.created).toLocaleString()));
      box.append(b);
    }
  });
  const intake=window.reviewrIntake({el,button,send});
  Shiny.addCustomMessageHandler("problem", data => {
    const failedSwitch=["new","open","trial"].includes(data.op);
    if (failedSwitch) {
      landing=null;
      switchingToProject(false);
      tell(data.message);
    }
    if (data.op==="source") {
      if (!receivePage(data)) return;
      if (form) form.number.value=form.current;
      incoming=null;
      restoring=false;
      if (!target) place.source=null;
    }
    if (data.op==="backup") {
      const draft=drafts.get(data.id);
      if (job?.id!==data.project || !draft) return;
      if (target?.id===data.id && form) form.feedback.textContent="Draft save failed · Save review or copy your note";
    }
    if (data.op==="discard" && form && data.id===target?.id) lockForm(false);
    if (["save","restoreDecision"].includes(data.op) && form && data.id===target?.id && data.project===job?.id) {
      lockForm(false);
      form.feedback.textContent="Save failed · Retry";
      if (data.latest && data.latest.revision!==form.revision) {
        compare(data.latest);
        return;
      }
    }
    warn(data.message);
    if (data.op==="plan") intake.retry();
    if (!failedSwitch && job && !target && data.op!=="source") render();
  });
  function heading(text) {
    const h = el("h2", text);
    h.tabIndex = -1;
    return h;
  }
  function displayPapers(box, i) {
    const papers = job.papers;
    const matched = papers.filter(p => p.decision === "include").length;
    const desc = [
      "I’ll look for sentences that share words with your question, check their wording with harnessr and build a cited draft. You decide whether the evidence supports it.",
      "The worker copies text locally and keeps the page number for each passage.",
      "One matching sentence per source moves forward. Papers without a match stay visible for manual review.",
      "Each selected excerpt is checked against its source. You decide whether the words support the conclusion.",
      "The draft is assembled from literal passages. Check each one against its source."
    ];
    if (job.coded) {
      desc[0]="Check each claim and finding against its cited page. The trial runs locally. Only you can save a verdict.";
      desc[2]="Each coded source needs both passages on its cited page. Open unmatched papers for manual review.";
      desc[4]="Compare each statement with the original page. Save claim and finding decisions separately.";
    }
    let label = i === 1 ? (job.coded?"Local citation trial":"Your proposed review") : names[i-1];
    if (i === 2 && job.completed>=2) label = papers.length + (papers.length===1?" source gathered":" sources gathered");
    if (i === 3 && job.completed>=3) label = matched+" of "+papers.length+(papers.length===1?" source matched":" sources matched");
    if (i === 4 && job.completed>=4) label = job.coded?
      matched+(matched===1?" source checked":" sources checked"):
      matched+(matched===1?" excerpt checked":" excerpts checked");
    box.append(heading(label),el("p",desc[i-1],"lede"));
    if(selected || job.state==="planned") {
      const view=button("Inspect step",()=>runMap.reading("current",i),"quiet");
      view.id="inspectStep";box.append(view);
    }
    if (job.settings.revision && (i===1 || i===3)) {
      const pauses=["gather","screen","extract"].filter(k=>job.settings.effective[k])
        .map(k=>k[0].toUpperCase()+k.slice(1));
      const saved=["Settings v"+job.settings.revision];
      if (i===1) saved.push("Pause after "+(pauses.join(", ")||"no steps"));
      if (job.settings.uncoded) saved.push("Minimum matching words for uncoded papers · "+job.settings.values.minimum);
      box.append(el("p",saved.join(" · "),"muted"));
    }
    if (job.completed < i) box.append(el("p",workflow.describe(job,i-1).state,"tag"));
    for (const p of papers) {
      const row = el("div",null,"paper");
      row.append(el("strong",p.name));
      const note = i >= 3 && p.decision ?
        (p.decision === "include" ? "Page "+p.page+" · "+p.reason : p.reason) :
        p.count ? p.count + (p.count === 1 ? " page" : " pages") : "Local copy";
      row.append(el("small",note));
      box.append(row);
    }
    if (job.lineage && i===1) {
      box.append(el("p",(job.restored?"Copy of a revision. ":"Revision of "+job.lineage.parent.slice(0,7)+". ")+
        job.lineage.reason+" Start at "+names[job.lineage.first-1]+".","lede"));
    }
    if (job.state==="planned" && !job.lineage) {
      const label = el("label",null,"check");
      const check = el("input"); check.type = "checkbox"; check.id="manual"; check.checked=job.settings.values.pause;
      check.disabled=!job.settings.editable;
      check.onchange=()=>{const value=check.checked;check.checked=!value;context.quick(value);};
      label.append(check, document.createTextNode("Pause after each step"));
      box.append(label);
    }
  }
  function citation(c,src=null) {
    if (busy || !c || !c.available) return;
    if (!target && !src && !writer.inEditor()) reading.captureDraft("open-"+c.id);
    if (target?.id===c.id && form) {
      // A click on the already visible citation can supersede an in-flight
      // source or page change. Ignore its response even if no new load follows.
      cancelPage();
      if (form.current!==c.page) form.load(c.page);
      else centerQuote();
      if(writer.inEditor()) writer.locate();
      return;
    }
    incoming={claim:c,src};
    askPage(c,src?.page || c.page,true);
  }
  function badgeFor(c) {
    const badge=$("flag-"+c.id);
    if (!badge) return;
    const unsaved=drafts.has(c.id);
    badge.textContent=!c.available?"Source changed":unsaved?"Review pending":c.pending?"Draft available":verdict[c.verdict];
    badge.className="decision "+(unsaved?"needs_investigation":c.verdict);
  }
  const queue=window.reviewrQueue;
  const items=()=>queue.items(job,place);
  const visible=()=>queue.visible(job,place);
  function filterTo(filter) {
    if (busy || incoming || target) return;
    queue.filter(job,place,drafts,filter);
    render();
    $("filter").focus({preventScroll:true});
    reading.write();
  }
  function chooseKind(kind) {
    if (busy || incoming || kind===place.kind) return;
    if (target) {
      reading.captureSource(target,form);
      const other=(kind==="finding"?job.findings:job.claims).find(c=>c.index===target.index);
      if (other) citation(other,{...place.source,id:other.id,focus:"reviewType",revision:-1});
      return;
    }
    place.kind=kind;
    queue.filter(job,place,drafts,"all");
    place.draft={};
    render();
    $("reviewKind").focus({preventScroll:true});
    reading.write();
  }
  function kindSelect(id) {
    const select=el("select");
    select.id=id;
    select.setAttribute("aria-label","Review target");
    select.append(new Option("Claim support","claim"),new Option("Finding accuracy","finding"));
    select.value=place.kind;
    select.onchange=()=>{const kind=select.value;select.value=place.kind;chooseKind(kind);};
    return select;
  }
  function refreshCoverage() {
    if (!$("coverage") || !job || !place) return;
    const info=queue.summary(job,place,drafts);
    $("coverage").textContent=info.headline;
    $("coverageDetail").textContent=info.detail;
    const status=$("queueNotice");
    status.hidden=place.filter==="all";
    status.textContent=place.filter==="open" && !info.waiting?"No remaining items in this queue.":
      visible().length+" in this list. Refresh to include the latest changes.";
    for(const id of ["filter","reviewKind","refreshFilter"]) $(id).disabled=!!target;
    const next=$("nextUnresolved");
    next.hidden=!info.next || !!target;
    next.onclick=()=>{if(info.next)citation(info.next);};
  }
  function displayDraft(box) {
    box.append(heading(job.coded?"Check the statements":"Evidence for your review"));
    if (job.coded) box.append(el("p",job.exercise?
      "One practice claim goes beyond the evidence. Check each statement before opening the assessment.":
      "Open a citation to compare the statement with the paper. Claims and findings have separate verdicts.","muted"));
    const missing=job.papers.filter(p=>p.decision!=="include");
    const coverage=el("details",null,"coverage");
    const summary=el("summary");summary.id="coverage";
    const detail=el("p",null,"muted");detail.id="coverageDetail";
    const next=button("Open first unresolved",null,"quiet");
    next.id="nextUnresolved";
    coverage.append(summary,detail,next);
    const filter=el("select");filter.id="filter";filter.setAttribute("aria-label","Filter review items");
    for (const [value,label] of Object.entries(queue.filters)) filter.append(new Option(label,value));
    filter.value=place.filter;
    filter.onchange=()=>filterTo(filter.value);
    const notice=el("small");notice.id="queueNotice";
    const refresh=button("Refresh",()=>filterTo(place.filter),"quiet");refresh.id="refreshFilter";
    refresh.hidden=place.filter==="all";
    const bar=el("div",null,"bar queue-bar");
    bar.append(kindSelect("reviewKind"),filter,refresh);
    box.append(coverage,bar,notice);
    const list=visible();
    if (!job.claims.length) {
      box.append(el("p",job.coded?"No pair could be located. Check the papers below.":"No matching passage was located. Try a question that uses the words in your source, or check the document manually.","lede"));
    } else if (!list.length) {
      box.append(el("p","No items match this filter.","lede"),button("Show all items",()=>filterTo("all"),"quiet"));
    }
    list.forEach((c,i)=>{
      const row=el("div",null,"claim");
      const b=button(c.label+"  ·  p. "+c.page,()=>citation(c),"citation");
      b.disabled=!c.available;
      b.setAttribute("aria-label","Open "+c.kind+" "+(i+1)+", "+c.name+", page "+c.page);
      b.setAttribute("aria-controls","companion");
      if (!selected && target?.id===c.id) b.setAttribute("aria-current","true");
      b.id="open-"+c.id;
      const badge=el("span",verdict[c.verdict],"decision "+c.verdict);
      badge.id="flag-"+c.id;
      const text=el("p",c.statement || "“"+c.quote+"”","claim-text");
      text.id="text-"+c.id;
      row.append(text,b,badge);
      writer.backlinks(row,c);
      if (c.assessment) {
        const comparison=el("details",null,"trial-assessment");
        comparison.append(el("summary","Compare with trial assessment"),el("p",c.assessment),
          el("small","Record "+c.record+" · Your verdict is independent."));
        row.append(comparison);
      }
      box.append(row);
      badgeFor(c);
    });
    refreshCoverage();
    if (missing.length) {
      const details=el("details");
      details.id="excluded";details.open=!!place.draft.exclusions;
      details.ontoggle=()=>{if(details.isConnected) remember();};
      details.append(el("summary","Needs manual review ("+missing.length+")"));
      for (const p of missing) {
        const read=button("Read paper",()=>projectTools.manual(p.index),"quiet");
        read.id="read-unmatched-"+p.index;
        read.setAttribute("aria-label","Read "+p.name);
        details.append(el("p",p.name+" · "+p.reason,"muted"),read);
      }
      box.append(details);
    }
  }
  Shiny.addCustomMessageHandler("referenceLabels",updateLabels);
  // Another window saved something. Show it unless this window holds an edit
  // to the same item. Saving that edit then offers a comparison, as before.
  Shiny.addCustomMessageHandler("elsewhere",data=>{
    if (job?.id!==data.project || switching) return;
    writer.elsewhere(data.writing);
    if (!data.reviews) return;
    const saved=new Map(data.reviews.map(r=>[r.item_id,r]));
    for (const c of [...job.claims,...job.findings]) c.noted=!!saved.get(c.id)?.notes?.trim();
    updateLabels(data);
    const row=saved.get(target?.id);
    if (!row || !form || row.revision<=(form.saved?.revision ?? form.revision)) return;
    // An open comparison must offer this newer review.
    if (!busy && !form.conflict.hidden) {
      const active=document.activeElement;
      compare(row);
      if (active.isConnected && active!==document.body) active.focus({preventScroll:true});
      return;
    }
    // Discarding the edit then shows this newer review.
    if (busy || incoming || drafts.has(target.id)) {form.saved=row;return;}
    applyReview(row);
    form.feedback.textContent="Updated from another window";
  });
  function updateLabels(data) {
    if (job?.id!==data.project) return;
    for (const c of [...job.claims,...job.findings]) {
      const p=data.rows.find(r=>r.index===c.index);
      if (!p) continue;
      c.label=p.label;
      const latest=data.targets?.find(t=>t.id===c.id);
      if (latest) {
        c.available=p.available;
        c.recheck=latest.recheck;
        c.invalidLink=data.links.some(l=>l.target===c.id && !l.current);
        c.links=data.links.filter(l=>l.target===c.id).map(l=>l.id);
        c.verdict=c.recheck?"needs_investigation":latest.saved;
        c.judged=latest.saved!=="unreviewed";
        badgeFor(c);
        if (target?.id===c.id) {
          updateEvidenceButton(c);
          const draft=drafts.get(c.id);
          if (!draft) form.status.value=c.verdict;
          else if (differentLinks(draft.links,c.links)) {
            form.status.value="needs_investigation";
            dirty();
          }
        }
      }
      const b=$("open-"+c.id);
      if (b) {
        b.textContent=c.label+"  ·  p. "+c.page;
        b.disabled=!c.available;
      }
    }
    if (data.targets) refreshCoverage();
    writer.refresh();
  }
  function differentLinks(a,b) {
    return JSON.stringify([...(a||[])].sort())!==JSON.stringify([...(b||[])].sort());
  }
  function updateEvidenceButton(c) {
    const btn=$("linkedEvidence");
    if (btn) btn.textContent="Linked evidence ("+(c.links?.length || 0)+")"+(c.recheck?" · Recheck":"");
  }
  $("showWorkflow").onclick=()=>{
    const toggle=$("showWorkflow");
    toggle.setAttribute("aria-expanded",String(toggle.getAttribute("aria-expanded")!=="true"));
  };
  function render() {
    const running=job.state==="running", done=job.state==="complete", planned=job.state==="planned";
    const i=selected || (done ? 5 : planned ? 1 : job.state==="paused" ? job.completed : job.step);
    $("project").hidden=false; $("welcome").hidden=true; $("title").textContent=job.question;
    $("phase").textContent=(job.restored?"Restored copy · ":"")+({planned:"Review plan",running:job.stopping?"Stop requested":"Review in progress",paused:"Paused for inspection",
      stopped:"Review stopped",failed:"Step needs attention",interrupted:"Run interrupted",complete:"Draft · Your review"})[job.state];
    $("project").classList.toggle("review-ready",done && i===5);
    $("workflowRuns").hidden=!(done || job.lineage);
    workflow.render(job,i,k=>place.expanded?runMap.reading('current',k):inspect(k));
    const bar=$("controls");
    bar.replaceChildren();
    if (done && i===5) {
      writer.tabs(bar);
      const find=button("Find",()=>projectTools.find(target?.index || 0),"quiet");
      find.id="findPapers";
      find.append(el("span"," in papers"));
      find.setAttribute("aria-label","Find in papers");
      find.setAttribute("aria-haspopup","dialog");
      bar.append(find);
    }
    if (selected && i!==(done ? 5 : job.step))
      bar.append(button(writer.inEditor()?"← Back to writing":done?(place.source?"← Back to "+place.kind+" "+(visible().findIndex(c=>c.id===place.source.id)+1):"← Back to draft"):"← Current step",returnToWork,"quiet"));
    if (!done) {
      const blocked=!running && job.runBlock;
      bar.append(el("span",blocked || (planned?"No cost · "+job.papers.length+(job.papers.length===1?" source":" sources"):
        running?(job.stopping?"Stopping at a safe boundary…":names[job.step-1]+" · Running locally"):
        job.message || "Inspect the results, then continue."), "muted"),el("span","","spacer"));
      const action=button(running?"Stop":planned?(job.lineage?"Run revised steps →":"Start review →"):job.state==="paused"?"Continue →":"Resume review",()=>{
        action.disabled=true;selected=place.step=0;send(running?"stop":"run",{version:job.settings.version,expected:job.attempt});
      },running?"stop":"primary");
      action.disabled=!!job.stopping || !!blocked;
      bar.append(action);
    }
    const box=$("document");
    box.replaceChildren();
    if (done && i===5 && writer.inEditor()) {
      $("phase").textContent="Writing · Your review";
      writer.showWriter(box);
      return;
    }
    if (done && i===5) displayDraft(box);
    else displayPapers(box,i);
    if (i<=job.completed && (i!==5 || done)) showThread(box,i);
  }
  Shiny.addCustomMessageHandler("opened",data=>{
    finishSwitch();
    showJob(data);
    const action=landing;
    landing=null;
    if(action?.id===data.id && data.state==="complete") {
      const library=action.tool==="library";
      const dialog=$(library?"utility":"runMap");
      if(library) projectTools.evidence(null);
      else runMap.reading("current");
      // The launcher is on the now hidden home screen. A restored PDF
      // can finish loading after the dialog has already claimed focus.
      if(dialog.open) dialog.addEventListener("close",()=>{
        if(job?.id!==action.id || switching || document.querySelector("dialog[open]")) return;
        if(document.activeElement===document.body)
          ($("backToDraft") || $("document").querySelector("h2"))?.focus({preventScroll:true});
      },{once:true});
    }
  });
  Shiny.addCustomMessageHandler("job",data=>{
    // Progress messages are never confirmation of a project switch.
    if (job?.id===data.id) showJob(data);
  });
  function showJob(data) {
    intake.close();
    if (!Array.isArray(data.claims)) data.claims=[];
    if (!Array.isArray(data.findings)) data.findings=[];
    const entering=job?.id!==data.id || !place;
    const noChange=!entering && JSON.stringify(job)===JSON.stringify(data);
    if (noChange) return;
    job=data;
    runMap.update(job);
    if (entering) {
      syncLink(job.id);
      place=reading.open(job);
      $("showWorkflow").setAttribute("aria-expanded",String(place.expanded));
      selected=place.step;
      thread=[];
      threadOpen=place.discussion;
      workflow.setup(place,reading.write);
    }
    if (!target) {
      render();
      tell($("phase").textContent);
      if (entering && selected) window.scrollTo(0,place.stepY);
      else if (entering && place.source) {
        restoring=true;
        citation([...job.claims,...job.findings].find(c=>c.id===place.source.id),place.source);
      } else if (entering && writer.inEditor()) writer.returnHere();
      else if (entering && keyReady()) reading.restoreDraft();
      else if (entering) window.scrollTo(0,0);
    }
  }

  function fillThread(focus=false) {
    const history=$("conversation");
    if (!history) return;
    history.replaceChildren(el("strong","Your question"),el("p",job.question));
    for (const turn of thread) {
      history.append(el("strong",turn.label+" · "+turn.question),el("p",turn.answer));
    }
    if (focus || threadOpen) history.scrollTop=history.scrollHeight;
  }
  function showThread(box,step) {
    const details=el("details",null,"discussion");
    details.open=threadOpen;
    details.ontoggle=()=>{if(details.isConnected){threadOpen=details.open;fillThread();remember();}};
    const log=el("div");log.id="conversation";log.tabIndex=0;log.setAttribute("role","log");
    log.setAttribute("aria-label","Review conversation");
    const bar=el("div",null,"bar");
    for(const [type,label] of [["explain","How does this step work?"],["check","What should I check?"]])
      bar.append(button(label,()=>send("ask",{step,prompt:type})));
    bar.append(button("Ask about this step",()=>context.askStep(step),"quiet"));
    details.append(el("summary","Conversation · "+names[step-1]),log,
      el("small","Scripted answers · This review only"),bar);
    box.append(details);
    fillThread();
  }
  Shiny.addCustomMessageHandler("thread",data=>{
    if(data.project!==job?.id) return;
    thread=data.entries;
    fillThread(data.focus);
  });
  function centerQuote() {
    const view = form.viewport;
    const focus = view.querySelector(".page-art:not([hidden]) .pdf-hit,.page:not([hidden]) mark");
    view.scrollTo(0,0);
    if (focus) {
      const bounds=view.getBoundingClientRect(), rect=focus.getBoundingClientRect();
      view.scrollTo(Math.max(0,rect.left-bounds.left-22),Math.max(0,rect.top-bounds.top-60));
    }
  }
  function showPage(data) {
    const {page,viewport,overlay,mode,zoom,caption}=form;
    const active=document.activeElement;
    const pageName=target.name+", page "+data.page+" of "+target.count;
    viewport.setAttribute("aria-label",pageName);
    const text=data.text || "No extractable text on this page.";
    const atQuote=data.page===target.page;
    const pieces=atQuote ? text.split(target.quote) : [text];
    page.replaceChildren();
    pieces.forEach((s,i)=>{
      if(i>0) page.append(el("mark",target.quote));
      page.append(document.createTextNode(s));
    });
    const pdf=data.image?.png ? data.image : null;
    const located=pdf && pdf.boxes.length && pieces.length===2;
    overlay.replaceChildren();
    if (pdf) {
      const img=el("img");
      img.src="data:image/png;base64,"+pdf.png;
      img.width=pdf.width;img.height=pdf.height;
      img.alt=target.name+", page "+data.page+". Use Text view for accessible text.";
      overlay.append(img);
      if(located) for(const b of pdf.boxes){
        const hit=el("span",null,"pdf-hit");
        Object.assign(hit.style,{left:b.x*100+"%",top:b.y*100+"%",width:b.w*100+"%",height:b.h*100+"%"});
        overlay.append(hit);
      }
    }
    function refresh() {
      const show=!!pdf && form.preferPDF;
      overlay.hidden=!show;
      page.hidden=show;
      mode.hidden=!pdf;
      mode.textContent=show?"Text view":"PDF view";
      zoom.hidden=!show;
      zoom.textContent=form.large?"Fit page":"Enlarge";
      overlay.classList.toggle("large",form.large);
      viewport.classList.toggle("paper-view",show);
      let info=show?"PDF page":data.pdf?"Extracted page text":"Source text";
      if (data.pdf && !pdf) info+=" · PDF view unavailable";
      if (atQuote && pieces.length>2) info+=" · Wording repeats. Check all "+(pieces.length-1)+" matches in text view.";
      else if (atQuote && show && !located) info+=" · Position uncertain. Check the wording in text view.";
      else if (atQuote && pieces.length===1) info+=" · Wording unavailable";
      caption.textContent=info;
      centerQuote();
      remember();
    }
    mode.onclick=()=>{form.preferPDF=!form.preferPDF;refresh();};
    zoom.onclick=()=>{form.large=!form.large;refresh();};
    form.current=data.page;
    form.number.value=data.page;
    form.prev.disabled=data.page<=1;
    form.next.disabled=data.page>=target.count;
    form.jump.hidden=atQuote;
    linkControls();
    refresh();
    if ($("companion").contains(active) && (active.disabled || active.closest("[hidden]")))
      (target.count>1 ? form.number : viewport).focus();
    tell(pageName);
  }

  let serial=0;
  function needsBackup() {
    return writer.unsaved() || [...drafts.values()].some(d=>!d.confirmed);
  }
  function backupSoon(c,draft) {
    const previous=drafts.get(c.id);
    clearTimeout(previous?.timer);
    draft.links=c.links || [];
    draft.serial=++serial;
    draft.confirmed=false;
    draft.timer=setTimeout(()=>{
      if (drafts.get(c.id)!==draft) return;
      const {revision,status,notes,resultPage,serial,recovered}=draft;
      send("backup",{id:c.id,revision,status,notes,resultPage,serial,recovered,links:draft.links});
    },350);
    drafts.set(c.id,draft);
  }
  Shiny.addCustomMessageHandler("backedUp",data=>{
    if (data.project!==job?.id) return;
    const draft=drafts.get(data.id);
    if (!draft || data.serial!==draft.serial) return;
    draft.confirmed=true;
    if (!busy && form && target?.id===data.id && form.conflict.hidden)
      form.feedback.textContent="Draft saved · Review pending";
  });
  function discard(own,token) {
    if (busy || incoming || !confirm("Discard this unfinished review? Your saved decision will stay in place.")) return;
    clearTimeout(drafts.get(target.id)?.timer);
    lockForm(true);
    send("discard",{id:target.id,own,recovered:token});
  }
  Shiny.addCustomMessageHandler("discarded",data=>{
    if (data.project!==job?.id || data.id!==target?.id || !form) return;
    lockForm(false);
    if (data.own) applyReview(form.saved);
    recoveryOptions(data.backups);
  });
  function recoveryOptions(rows=[]) {
    const recovery=form.recovery;
    recovery.replaceChildren();
    recovery.hidden=!rows.length || drafts.has(target.id);
    target.pending=!!rows.length;
    badgeFor(target);
    refreshCoverage();
    if (recovery.hidden) return;
    recovery.append(el("strong","Unfinished review"),el("p","Your saved verdict stays in place until you save the review."));
    for (const row of rows) {
      const item=el("div",null,"draft-choice");
      item.append(el("small",new Date(row.time).toLocaleString()+" · "+verdict[row.status]+
        (row.resultPage?" · Result on p. "+row.resultPage:"")));
      if (row.notes) item.append(el("p",row.notes,"stored-note"));
      item.append(button("Restore draft",()=>{
        if (busy || drafts.has(target.id)) return;
        form.recovered=row.token;
        form.revision=row.revision;
        form.status.value=differentLinks(row.links,target.links)?"needs_investigation":row.status;
        form.note.value=row.notes;
        form.resultPage=row.resultPage ?? null;
        linkControls();
        dirty();
        if (form.revision!==form.saved.revision) compare(form.saved);
        else form.note.focus();
      }),button("Discard",()=>discard(false,row.token),"quiet"));
      recovery.append(item);
    }
  }
  function lockForm(state) {
    busy=state;
    if (state) form.returnFocus=document.activeElement;
    for (const name of ["save","status","note","revert","link","scope","undo"]) form[name].disabled=state;
    if (!state && document.activeElement===document.body && $("companion").contains(form.returnFocus))
      form.returnFocus.focus({preventScroll:true});
  }
  function dirty() {
    form.recovery.hidden=true;
    backupSoon(target,{revision:form.revision,status:form.status.value,notes:form.note.value,
      resultPage:form.resultPage,recovered:form.recovered});
    form.feedback.textContent="Saving draft…";
    form.revert.hidden=false;
    form.undo.hidden=true;
    form.history.open=false;
    refreshCoverage();
    badgeFor(target);
    remember();
  }
  function linkControls() {
    const {current,resultPage,link,goResult}=form;
    goResult.hidden=!resultPage || resultPage===current;
    goResult.textContent=resultPage?"View result · p. "+resultPage:"";
    link.hidden=current===target.page;
    link.disabled=busy;
    link.textContent=current===resultPage ? "Unlink result" :
      resultPage ? "Use p. "+current+" instead" : "Link as result";
  }
  function applyReview(row) {
    form.revision=row.revision;
    form.status.value=row.status;
    form.note.value=row.notes;
    form.resultPage=row.context?.result_page ?? null;
    form.feedback.textContent=row.revision?"Saved locally":"";
    form.revert.hidden=true;
    form.conflict.hidden=true;
    form.saved=row;
    form.recovered=null;
    form.save.disabled=false;
    clearTimeout(drafts.get(target.id)?.timer);
    drafts.delete(target.id);
    target.recheck=target.invalidLink || (row.revision>0 && differentLinks(row.context?.links,target.links));
    target.verdict=target.recheck?"needs_investigation":row.status;
    target.judged=row.status!=="unreviewed";
    form.status.value=target.verdict;
    updateEvidenceButton(target);
    target.noted=!!row.notes?.trim();
    refreshCoverage();
    refreshHistory();
    badgeFor(target);
    linkControls();
    workflow.render(job,5,inspect);
  }
  function compare(latest) {
    const box=form.conflict;
    form.saved=latest;
    form.feedback.textContent="Another window saved a change";
    form.save.disabled=true;
    const result=latest.context?.result_page;
    box.replaceChildren(el("strong","Compare your draft with the saved review"),
      el("p",verdict[latest.status]+(result?" · Result on p. "+result:" · No result link")),
      el("p",latest.notes || "No saved notes","stored-note"),
      button("Load saved review",()=>discard(true,form.recovered)),
      button("Keep my edits",()=>{
        form.revision=latest.revision;
        form.save.disabled=false;
        box.hidden=true;
        dirty();
        form.feedback.textContent="Your edits are ready to save";
      }));
    box.hidden=false;
    refreshHistory();
    box.focus();
  }
  function openHistory() {
    if (!target || !form || busy) return;
    send("history",{id:target.id});
  }
  function restoreRevision(prior) {
    if (!target || busy || incoming || drafts.has(target.id) || !form.conflict.hidden) return;
    lockForm(true);
    form.feedback.textContent="Restoring…";
    send("restoreDecision",{id:target.id,revision:form.revision,prior});
  }
  function refreshHistory() {
    if (!form || !target) return;
    const editing=drafts.has(target.id) || !form.conflict.hidden;
    form.undo.hidden=!form.revision || editing;
    form.history.hidden=!form.revision;
    if (form.history.open) openHistory();
  }
  Shiny.addCustomMessageHandler("history",data=>{
    if (data.project!==job?.id || data.id!==target?.id || !form) return;
    const body=form.historyRows;
    body.replaceChildren();
    for(const r of data.rows) {
      const item=el("div",null,"decision-row");
      item.append(el("strong","Revision "+r.revision+" · "+verdict[r.status]),
        el("small",new Date(r.updated_at).toLocaleString()+
          (r.reason==="restored"?" · Restored revision "+r.restored_from:" · Human review")),
        el("p",r.notes||"No notes","stored-note"));
      if (r.context.result_page) item.append(el("small","Linked result · p. "+r.context.result_page));
      if (r.revision<form.revision && !drafts.has(target.id))
        item.append(button("Restore this revision",()=>restoreRevision(r.revision),"quiet"));
      body.append(item);
    }
  });
  function showSource(data,claim,src) {
    resetPanel();
    if (!writer.inEditor() && place.kind!==claim.kind) {
      place.kind=claim.kind;
      queue.filter(job,place,drafts,"all");
      place.draft.focus="open-"+claim.id;
      render();
    }
    target=claim;
    target.links=data.links;
    target.recheck=data.recheck;
    target.invalidLink=data.invalidLink;
    target.verdict=target.recheck?"needs_investigation":data.review.status;
    target.judged=data.review.status!=="unreviewed";
    target.noted=!!data.review.notes?.trim();
    const panel=$("companion");
    panel.hidden=false;
    $("work").classList.add("split");
    $("open-"+target.id)?.setAttribute("aria-current","true");
    const close=button(writer.inEditor()?"← Back to writing":"← Back to draft",closeSource,"quiet");
    close.id="backToDraft";
    const list=visible(), noun=target.kind;
    const index=list.findIndex(c=>c.id===target.id);
    const before=list.slice(0,index).reverse().find(c=>c.available);
    const after=list.slice(index+1).find(c=>c.available);
    const claimBar=el("div",null,"claim-bar");
    const previousClaim=button("‹",()=>citation(before));
    const nextClaim=button("",()=>citation(after));
    nextClaim.append(el("span","Next "+noun+" ","wide-label"),"›");
    previousClaim.id="previousClaim";
    nextClaim.id="nextClaim";
    previousClaim.setAttribute("aria-label","Previous "+noun);
    nextClaim.setAttribute("aria-label","Next "+noun);
    previousClaim.disabled=!before?.available;
    nextClaim.disabled=!after?.available;
    claimBar.append(previousClaim,el("span",(noun==="claim"?"Claim ":"Finding ")+(index+1)+" of "+list.length),nextClaim);
    claimBar.hidden=writer.inEditor() || list.length<2;
    const top=el("div",null,"source-top");
    top.append(close,claimBar);
    const number=el("input");number.type="number";number.min=1;number.max=target.count;
    number.id="pageNumber";number.setAttribute("aria-label","Page number");number.className="page-number";
    const load=n=>{
      if (incoming || busy || n<1 || n>target.count) return;
      askPage(target,n);
    };
    const prev=button("‹",()=>load(form.current-1)),next=button("›",()=>load(form.current+1));
    prev.id="prevPage";next.id="nextPage";
    prev.setAttribute("aria-label","Previous page");next.setAttribute("aria-label","Next page");
    const jump=button("Go to quote",()=>load(target.page),"quiet");
    jump.id="goQuote";
    const goResult=button("",()=>load(form.resultPage),"quiet");
    goResult.id="goResult";
    const link=button("",()=>{
      if (busy) return;
      form.resultPage=form.current===form.resultPage?null:form.current;
      linkControls();
      dirty();
    },"quiet");
    link.id="linkResult";
    number.onchange=()=>{
      const requested=number.valueAsNumber;
      const valid=number.checkValidity() && Number.isInteger(requested);
      // The label always describes the mounted page, including during a
      // pending load or when navigation is paused while saving a review.
      number.value=form.current;
      if (valid && requested!==form.current) load(requested);
    };
    number.onkeydown=e=>{
      if (e.key==="Enter" && !e.isComposing) {
        e.preventDefault();
        number.onchange();
      }
    };
    const nav=el("div",null,"bar page-nav");
    nav.append(prev,number,el("span","of "+target.count,"muted"),next,jump,goResult,link);
    nav.hidden=target.count===1;
    const viewport=el("div",null,"viewport");viewport.tabIndex=0;
    viewport.id="sourcePage";
    viewport.onscroll=remember;
    viewport.setAttribute("role","region");
    viewport.setAttribute("aria-label","Source page");
    const page=el("div","","page"),overlay=el("div",null,"page-art");
    viewport.append(overlay,page);
    const tools=el("div",null,"bar view-options"),caption=el("small");
    const mode=button("Text view",null,"quiet"),zoom=button("Enlarge",null,"quiet");
    mode.id="mode";zoom.id="zoom";
    tools.append(caption,el("span","","spacer"),zoom,mode);
    const status=el("select");status.id="verdict";
    for(const [value,text] of Object.entries(verdict)) status.append(new Option(text,value));
    const draft=drafts.get(target.id);
    status.value=draft && differentLinks(draft.links,target.links)?"needs_investigation":(draft?.status ?? target.verdict);
    status.onchange=dirty;
    const note=el("textarea");note.id="note";note.rows=3;note.maxLength=8000;
    note.placeholder="What should you remember?";
    note.value=draft?.notes ?? data.review.notes;note.oninput=dirty;note.onscroll=remember;
    const feedback=el("span",draft?(draft.confirmed?"Draft saved · Review pending":"Saving draft…"):data.review.revision?"Saved locally":"","muted");
    feedback.setAttribute("role","status");
    const conflict=el("div",null,"conflict");
    conflict.hidden=true;conflict.tabIndex=-1;
    const recovery=el("div",null,"recovery");recovery.hidden=true;
    const revert=button("Discard edits",()=>discard(true,form.recovered),"quiet");
    revert.id="discard";revert.hidden=!draft;
    const save=button("Save review",()=>{
      if (busy || incoming) return;
      clearTimeout(drafts.get(target.id)?.timer);
      lockForm(true);
      feedback.textContent="Saving…";
      send("save",{id:target.id,notes:note.value,status:status.value,revision:form.revision,
        editLink:true,resultPage:form.resultPage,recovered:form.recovered,links:target.links || []});
    },"primary");
    save.id="save";
    const actions=el("div",null,"bar review-actions");actions.append(save,feedback,revert);
    const scope=kindSelect("reviewType");
    scope.className="scope";
    scope.hidden=writer.inEditor();
    const vlabel=el("label",target.statement?"Does the evidence support this "+target.kind+"?":target.kind==="finding"?"Is this excerpt accurate in context?":"Does this passage support the draft?");
    vlabel.htmlFor=status.id;
    const undo=button("Undo last save",()=>restoreRevision(form.revision-1),"quiet");
    undo.id="undo";
    actions.append(undo);
    const history=el("details",null,"review-history");
    const historyRows=el("div");
    history.id="versions";
    history.append(el("summary","Review history"),historyRows);
    history.ontoggle=()=>{if(history.isConnected&&history.open)openHistory();};
    const nlabel=el("label","Notes");nlabel.htmlFor=note.id;
    form={scope,undo,history,historyRows,page,number,prev,next,jump,save,status,note,feedback,revision:draft?.revision ?? data.review.revision,
      viewport,overlay,mode,zoom,caption,preferPDF:src?.preferPDF!==false,large:src?.large===true,
      resultPage:draft ? draft.resultPage : data.review.context?.result_page ?? null,
      goResult,link,load,revert,conflict,recovery,recovered:draft?.recovered,saved:data.review};
    const quote=el("p",target.statement || "“"+target.quote+"”","compact-quote");
    const evidence=button("Linked evidence",()=>projectTools.evidence(target.id),"quiet");
    evidence.id="linkedEvidence";
    const choices=el("div",null,"bar review-options");
    choices.append(scope,evidence);
    panel.replaceChildren(top,heading(target.name),quote,nav,tools,viewport,choices,recovery,vlabel,status,nlabel,note,actions,conflict,history);
    updateEvidenceButton(target);
    showPage(data);
    recoveryOptions(data.backups);
    refreshHistory();
    if (src) reading.restoreSource(form,src);
    else {
      close.focus({preventScroll:true});
      panel.scrollIntoView({block:"start"});
    }
    alignCitation();
    if (draft && draft.revision!==data.review.revision) compare(data.review);
    restoring=false;
    remember();
    reading.write();
  }
  Shiny.addCustomMessageHandler("source",data=>{
    if (!receivePage(data)) return;
    if (incoming?.claim.id===data.id) {
      showSource(data,incoming.claim,incoming.src);
    } else if (target?.id===data.id && form) {
      showPage(data);
    }
  });
  Shiny.addCustomMessageHandler("saved",data=>{
    if (data.project!==job?.id || data.id!==target?.id || !form) return;
    lockForm(false);
    applyReview(data.review);
    recoveryOptions(data.backups);
    form.feedback.textContent=data.exported?"Saved locally":"Saved locally · export pending";
    remember();
  });
})();
