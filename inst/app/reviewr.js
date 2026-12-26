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
  const names = ["Plan", "Gather", "Screen", "Extract", "Draft"];
  const verdict = {unreviewed:"Unreviewed", verified:"Verified", incorrect:"Incorrect",
    needs_investigation:"Needs investigation"};
  let job, selected = 0, request = 0, target = null, changes = false, busy = false;
  let thread=[], threadOpen=false;
  let demo = false, hasFiles = false, manual = false, form, lastButton;
  const tell = message => { $("announcement").textContent = message; };
  function send(op, data = {}) {
    $("warning").hidden = true;
    Shiny.setInputValue("command", {op, project:job?.id, ...data}, {priority:"event"});
  }
  function canLeave() {
    return !busy && (!changes || confirm("Leave this source and discard the unsaved note or verdict?"));
  }
  window.addEventListener("beforeunload", e => {
    if (!changes && !busy) return;
    e.preventDefault();
    e.returnValue = "";
  });
  function closeSource() {
    if (!canLeave()) return false;
    changes = false;
    target = null;
    request++;
    $("companion").hidden = true;
    $("work").classList.remove("split");
    $("companion").replaceChildren();
    if (lastButton?.isConnected) lastButton.focus();
    return true;
  }
  function home() {
    job = null;
    selected = 0;
    demo = false;
    hasFiles = false;
    manual = false;
    $("project").hidden = true;
    $("welcome").hidden = false;
    $("question").value = "";
    $("plan").disabled = true;
    $("example").disabled = false;
    $("filenames").replaceChildren();
    $("question").focus();
  }
  function hideHistory() {
    $("history").hidden = true;
    $("recent").setAttribute("aria-expanded","false");
  }
  $("new").onclick = () => {if (closeSource()) { hideHistory(); send("new"); }};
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
    if (e.key !== "Escape" || e.isComposing || e.target.closest("textarea,input,select,[contenteditable]")) return;
    if (!$("history").hidden) { hideHistory(); $("recent").focus(); }
    else if (target) closeSource();
    else if (selected) { selected = 0; render(); }
  });
  Shiny.addCustomMessageHandler("home", data => home());
  Shiny.addCustomMessageHandler("recent", data => {
    const box = $("history");
    box.replaceChildren(el("p","Recent reviews","eyebrow"));
    if (!data.reviews.length) box.append(el("p","Your saved reviews will appear here.","muted"));
    for (const r of data.reviews) {
      const b = button(r.question, () => {
        if (closeSource()) { hideHistory(); send("open", {id:r.id}); }
      });
      b.append(el("small", new Date(r.created).toLocaleString()));
      box.append(b);
    }
  });
  $("choose").onclick = () => $("papers").click();
  $("question").oninput = () => { $("plan").disabled = !hasFiles || $("question").value.trim().length < 3; };
  $("papers").addEventListener("change", () => {
    hasFiles = false; $("plan").disabled = true;
    $("filenames").textContent = "Copying to the local session…";
  });
  Shiny.addCustomMessageHandler("files", data => {
    demo = false;
    hasFiles = data.names.length > 0;
    $("filenames").replaceChildren(...data.names.map(n => el("span",n,"tag")));
    $("question").oninput();
  });
  function plan(e) {
    if (e) e.preventDefault();
    $("example").disabled = $("plan").disabled = true;
    send("plan",{question:$("question").value.trim(),demo});
  }
  $("example").onclick = () => {
    demo = true;
    $("question").value = "How did weekend visits change after libraries extended their hours?";
    plan();
  };
  $("start").onsubmit = plan;
  Shiny.addCustomMessageHandler("problem", data => {
    $("warning").replaceChildren(el("span",data.message),
      button("Dismiss",() => {$("warning").hidden = true;},"quiet"));
    $("warning").hidden = false;
    $("example").disabled = false;
    $("question").oninput();
    busy = false;
    if (form) form.save.disabled = form.status.disabled = form.note.disabled = false;
    if (job && !target) render();
  });
  function inspect(i) {
    if (!closeSource()) return;
    selected = i;
    render();
    $("document").querySelector("h2")?.focus();
  }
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
    let label = i === 1 ? "Your proposed review" : names[i-1];
    if (i === 2 && job.completed>=2) label = papers.length + (papers.length===1?" source gathered":" sources gathered");
    if (i === 3 && job.completed>=3) label = matched+" of "+papers.length+(papers.length===1?" source matched":" sources matched");
    if (i === 4 && job.completed>=4) label = matched+(matched===1?" excerpt checked":" excerpts checked");
    box.append(heading(label),el("p",desc[i-1],"lede"));
    if (job.completed < i) box.append(el("p","Waiting for this step to finish.","tag"));
    for (const p of papers) {
      const row = el("div",null,"paper");
      row.append(el("strong",p.name));
      const note = i >= 3 && p.decision ?
        (p.decision === "include" ? "Page "+p.page+" · "+p.reason : p.reason) :
        p.count ? p.count + (p.count === 1 ? " page" : " pages") : "Local copy";
      row.append(el("small",note));
      box.append(row);
    }
    if (job.state==="planned") {
      const label = el("label",null,"check");
      const check = el("input"); check.type = "checkbox"; check.id="manual"; check.checked=manual;
      check.onchange=()=>{manual=check.checked;};
      label.append(check, document.createTextNode("Pause after each step so I can inspect it"));
      box.append(label);
    }
  }
  function citation(c,b) {
    if (!closeSource()) return;
    lastButton=b;
    target=c;
    send("source",{id:c.id,page:c.page,request:++request});
  }
  function displayDraft(box) {
    box.append(heading("Evidence for your review"));
    const missing = job.papers.filter(p => p.decision !== "include");
    box.append(el("p",job.claims.length+(job.claims.length===1?" quoted passage":" quoted passages")+" · "+
      missing.length+(missing.length===1?" source needs manual review":" sources need manual review"), "muted"));
    if (!job.claims.length) {
      box.append(el("p","No matching passage was located. Try a question that uses the words in your source, or check the document manually.","lede"));
    }
    job.claims.forEach((c,i)=>{
      const row=el("div",null,"claim");
      const b=button(c.name+"  ·  p. "+c.page,()=>citation(c,b),"citation");
      b.id="open-"+c.id;
      const badge=el("span",verdict[c.verdict],"decision "+c.verdict);
      badge.id="flag-"+c.id;
      row.append(el("p","“"+c.quote+"”"),b,badge);
      box.append(row);
    });
    if (missing.length) {
      const details=el("details");
      details.append(el("summary","Needs manual review ("+missing.length+")"));
      for (const p of missing) details.append(el("p",p.name+" · "+p.reason,"muted"));
      box.append(details);
    }
  }
  function render() {
    const running=job.state==="running", done=job.state==="complete", planned=job.state==="planned";
    const i=selected || (done ? 5 : planned ? 1 : job.state==="paused" ? job.completed : job.step);
    $("project").hidden=false; $("welcome").hidden=true; $("title").textContent=job.question;
    $("phase").textContent=({planned:"Review plan",running:"Review in progress",paused:"Paused for inspection",
      stopped:"Review stopped",failed:"Step needs attention",interrupted:"Run interrupted",complete:"Draft · Your review"})[job.state];
    const flow=$("flow");
    flow.replaceChildren();
    names.forEach((n,k)=>{
      const number=k+1, b=button("",()=>inspect(number),"step");
      b.disabled=number>job.completed && !(!done && number===job.step);
      b.setAttribute("aria-current",number===i ? "step" : "false");
      const complete=number<=job.completed;
      b.append(el("span",complete && !(number===1&&planned)?"✓":number,"num"),document.createTextNode(n));
      flow.append(b);
    });
    const bar=$("controls");
    bar.replaceChildren();
    if (selected && i!==(done ? 5 : job.step))
      bar.append(button(done?"← Back to draft":"← Current step",()=>{selected=0;render();},"quiet"));
    if (!done) {
      bar.append(el("span",planned?"No cost · "+job.papers.length+(job.papers.length===1?" source":" sources"):
        running?(job.stopping?"Stopping at a safe boundary…":names[job.step-1]+" · Running locally"):
        job.message || "Inspect the results, then continue.", "muted"),el("span","","spacer"));
      const action=button(running?"Stop":planned?"Start review →":job.state==="paused"?"Continue →":"Resume review",()=>{
        action.disabled=true;selected=0;send(running?"stop":"run",{manual});
      },running?"stop":"primary");
      action.disabled=!!job.stopping;
      bar.append(action);
    }
    const box=$("document");
    box.replaceChildren();
    if (done && i===5) displayDraft(box);
    else displayPapers(box,i);
    if (i<=job.completed && (i!==5 || done)) showThread(box,i);
  }
  Shiny.addCustomMessageHandler("job", data => {
    if (!Array.isArray(data.claims)) data.claims=[];
    if (job?.id!==data.id) {selected=0;manual=!!data.manual;thread=[];threadOpen=false;}
    const noChange=JSON.stringify(job)===JSON.stringify(data);
    job=data;
    if (!noChange && !target) {
      render();
      tell($("phase").textContent);
    }
  });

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
    details.ontoggle=()=>{if(details.isConnected){threadOpen=details.open;fillThread();}};
    const log=el("div");log.id="conversation";log.tabIndex=0;log.setAttribute("role","log");
    log.setAttribute("aria-label","Review conversation");
    const bar=el("div",null,"bar");
    for(const [type,label] of [["explain","How does this step work?"],["check","What should I check?"]])
      bar.append(button(label,()=>send("ask",{step,prompt:type})));
    details.append(el("summary","Ask about "+names[step-1]),log,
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
    const focus = view.querySelector(".pdf-hit,mark");
    view.scrollTo(0,0);
    if (focus) {
      const bounds=view.getBoundingClientRect(), rect=focus.getBoundingClientRect();
      view.scrollTo(Math.max(0,rect.left-bounds.left-22),Math.max(0,rect.top-bounds.top-60));
    }
  }
  function showPage(data) {
    const {page,viewport,overlay,mode,zoom,caption}=form;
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
    }
    mode.onclick=()=>{form.preferPDF=!form.preferPDF;refresh();};
    zoom.onclick=()=>{form.large=!form.large;refresh();};
    form.current=data.page;
    form.number.value=data.page;
    form.prev.disabled=data.page<=1;
    form.next.disabled=data.page>=target.count;
    form.jump.hidden=atQuote;
    refresh();
  }
  function dirty() {
    changes=true;
    form.feedback.textContent="Unsaved review";
  }
  Shiny.addCustomMessageHandler("source", data=>{
    if (job?.id!==data.project || target?.id!==data.id || data.request!==request) return;
    const panel=$("companion");
    if (!panel.hidden) {showPage(data);return;}
    panel.hidden=false;
    $("work").classList.add("split");
    const close=button("← Back to draft",closeSource,"quiet");
    const number=el("input");number.type="number";number.min=1;number.max=target.count;
    number.setAttribute("aria-label","Page number");number.className="page-number";
    const load=n=>send("source",{id:target.id,page:n,request:++request});
    const prev=button("‹",()=>load(form.current-1)),next=button("›",()=>load(form.current+1));
    prev.setAttribute("aria-label","Previous page");next.setAttribute("aria-label","Next page");
    const jump=button("Go to quote",()=>load(target.page),"quiet");
    number.onchange=()=>{
      if(number.value && number.checkValidity() && Number(number.value)!==form.current) load(Number(number.value));
      else number.value=form.current;
    };
    number.onkeydown=e=>{if(e.key==="Enter") number.blur();};
    const nav=el("div",null,"bar");
    nav.append(prev,number,el("span","of "+target.count,"muted"),next,jump);
    nav.hidden=target.count===1;
    const viewport=el("div",null,"viewport");viewport.tabIndex=0;
    const page=el("div","","page"), overlay=el("div",null,"page-art");
    viewport.append(overlay,page);
    const tools=el("div",null,"bar view-options"),caption=el("small");
    const mode=button("Text view",null,"quiet"),zoom=button("Enlarge",null,"quiet");
    mode.id="mode";zoom.id="zoom";
    tools.append(caption,el("span","","spacer"),zoom,mode);
    const status=el("select");status.id="verdict";
    for(const [value,text] of Object.entries(verdict))status.append(new Option(text,value));
    status.value=data.review.status;status.onchange=dirty;
    const note=el("textarea");note.id="note";note.rows=3;note.maxLength=8000;
    note.placeholder="What should you remember?";note.value=data.review.notes;note.oninput=dirty;
    const feedback=el("span",data.review.revision ? "Saved" : "","muted");
    feedback.setAttribute("role","status");
    const save=button("Save review",()=>{
      busy=save.disabled=status.disabled=note.disabled=true;
      feedback.textContent="Saving…";
      send("save",{id:target.id,notes:note.value,status:status.value,revision:form.revision});
    },"primary");
    save.id="save";
    const actions=el("div",null,"bar");actions.append(save,feedback);
    const vlabel=el("label","Does this passage support the draft?");vlabel.htmlFor=status.id;
    const nlabel=el("label","Notes");nlabel.htmlFor=note.id;
    form={page,number,prev,next,jump,save,status,note,feedback,revision:data.review.revision,
      viewport,overlay,mode,zoom,caption,preferPDF:true,large:false};
    panel.replaceChildren(close,heading(target.name),nav,tools,viewport,vlabel,status,nlabel,note,actions);
    showPage(data);
    close.focus({preventScroll:true});
    if (matchMedia("(max-width: 800px)").matches || panel.getBoundingClientRect().top < 0)
      panel.scrollIntoView({block:"start"});
  });
  Shiny.addCustomMessageHandler("saved", data=>{
    busy=false;
    if (data.project!==job?.id || data.id!==target?.id) return;
    changes=false;
    form.save.disabled=form.status.disabled=form.note.disabled=false;
    form.revision=data.review.revision;
    form.feedback.textContent=data.exported?"Saved locally":"Saved locally · export pending";
    target.verdict=data.review.status;
    const badge=$("flag-"+data.id);
    badge.textContent=verdict[target.verdict];badge.className="decision "+target.verdict;
  });
})();
