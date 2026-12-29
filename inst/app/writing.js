// The browser owns the active selection and unacknowledged keystrokes.
// SQLite owns the version, links, text and suggested changes.
window.reviewrWriting = options => {
  "use strict";
  const {el,button,current,place,openSource,leaveSource,canSwitch,render,askParagraph}=options;
  const $=id=>document.getElementById(id);
  const doc=()=>current().manuscript.doc;
  const revision=()=>current().manuscript.revision;
  const block=id=>doc().blocks.find(b=>b.id===id);
  const active=()=>block(place().cursor?.block) || doc().blocks[0];
  const area=id=>$("paragraph-"+id);
  const sources=()=>[...current().claims,...current().findings];
  const source=key=>sources().find(t=>t.id===key);
  const label=t=>t.label+" · p. "+t.page+" · "+t.kind;
  const action=(name,id,fn,cls="")=>{
    const b=button(name,fn,cls);
    if (id) b.id=id;
    return b;
  };
  const bar=(...children)=>{const b=el("div",null,"bar");b.append(...children);return b;};
  const spacer=()=>el("span","","spacer");
  const modal=$("writeDialog"),content=$("writeBody");
  const changed=new Map();
  let nextToken=0, pending=null, timer, afterSave=null, failure=null, moving=null;
  let composing=null;
  // Figure marks belong to one saved text. Keep that text beside them so that
  // typing can move or drop a mark before the next answer arrives.
  const marks=new Map();
  let markToken=0, markTimer, markSent=0, markTook=0;
  const unsaved=()=>!!pending || !!changed.size || !!failure || !!composing;
  const inEditor=()=>!!place()?.writing;
  const caret=(b=active())=>{
    const input=area(b.id);
    if (!input) return;
    place().cursor={block:b.id,start:input.selectionStart,end:input.selectionEnd,
      y:scrollY,top:input.scrollTop};
    window.reviewrReading.defer();
  };
  function range(b) {
    const t=area(b.id),v=t.value;
    return {from:[...v.slice(0,t.selectionStart)].length,to:[...v.slice(0,t.selectionEnd)].length};
  }
  function focus(id,at) {
    const t=area(id);
    if (!t) return;
    const c=place().cursor;
    const same=c?.block===id && at==null;
    t.focus({preventScroll:true});
    t.setSelectionRange(same?c.start:at??0,same?c.end:at??0);
    if (same) t.scrollTop=c.top||0;
    caret(block(id));
  }
  function size(t) {
    t.style.height="auto";
    t.style.height=(t.scrollHeight+3)+"px";
  }
  function resize() {
    for(const t of document.querySelectorAll(".manuscript-input")) if(t.clientWidth) {size(t);fitLayer(t);}
  }
  window.addEventListener("resize",resize);
  function returnHere() {
    const c=place().cursor;
    resize();
    if(c) window.scrollTo(0,c.y);
    focus(active().id);
  }
  function show(title) {
    if(!modal.open) modal.showModal();
    content.replaceChildren();
    $("writeHeading").textContent=title;
    $("writeHeading").focus({preventScroll:true});
    $("writeError").hidden=true;
    modal.scrollTop=content.scrollTop=0;
  }
  const unfinished=()=>modal.open && $("suggestText")?.dataset.edited==="true";
  function closeDialog() {
    if(unfinished()) {
      message("Save your suggestion before closing, or discard these unsaved edits.");
      if(!$("discardProposal")) content.append(action("Discard unsaved edits","discardProposal",()=>modal.close(),"stop"));
    } else modal.close();
  }
  // A decision can open the next change before the prior close event fires.
  // Remove old controls only if this dialog stayed closed.
  modal.onclose=()=>{if(!modal.open) content.replaceChildren();};
  $("writeClose").onclick=closeDialog;
  modal.oncancel=e=>{e.preventDefault();closeDialog();};
  window.addEventListener("beforeunload",e=>{
    if(unfinished()){e.preventDefault();e.returnValue="";}
  });
  function message(text) {
    const m=modal.open?$("writeError"):$("writingError");
    if(!m) return;
    m.hidden=false;
    m.textContent=text;
  }
  function status() {
    if(!$("writingState")) return;
    $("writingState").textContent=failure?"Save needs attention":composing?"Composing…":unsaved()?"Saving…":
      revision()?"Saved locally · v"+revision():"Tracking on";
    const prefix=el("span","Review ","wide-label");
    $("reviewChanges").replaceChildren(prefix,document.createTextNode("changes ("+doc().pending.length+")"));
    $("reviewChanges").setAttribute("aria-label","Review changes ("+doc().pending.length+")");
    $("reviewChanges").disabled=!failure && !doc().pending.length;
    $("writeHistory").disabled=!revision();
  }
  function send(action,data={},done) {
    if(pending) return;
    const token=++nextToken;
    pending={token,action,done};
    if(action!=="edit") {
      if($("writingSheet")) $("writingSheet").inert=true;
      content.inert=true;
    }
    status();
    Shiny.setInputValue("writing",{project:current().id,revision:revision(),token,action,...data},{priority:"event"});
  }
  function ready(fn) {
    if(failure) return conflict();
    if(pending && pending.action!=="edit") return;
    if(!changed.size && !pending && !composing) return fn();
    afterSave=fn;
    flush();
  }
  // Autosave can finish after focus has moved. Remember the paragraph and
  // Unicode range now, then use the committed version of that paragraph.
  function atParagraph(fn) {
    const b=active(), text=area(b.id).value, span=range(b);
    ready(()=>{
      const saved=block(b.id);
      if(!saved || saved.text!==text) {
        message("The paragraph changed while saving. Select the text again.");
        return;
      }
      $("writingError").hidden=true;
      fn(saved,span);
    });
  }
  function delta(original,newText) {
    const a=Array.from(original), b=Array.from(newText);
    let left=0,right=0;
    while(left<a.length && a[left]===b[left]) left++;
    while(right<a.length-left && right<b.length-left && a[a.length-1-right]===b[b.length-1-right])right++;
    return {from:left,to:a.length-right,before:a.slice(left,a.length-right).join(""),
      after:b.slice(left,b.length-right).join("")};
  }
  const figureNote={absent:"not found as written in the linked evidence",
    sign:"sign or direction differs from the linked evidence",
    unit:"unit or currency is written differently in the linked evidence",
    elsewhere:"in another linked passage, not the one cited here",
    split:"read from separate passages. Compare their context",
    unlinked:"no linked evidence",unavailable:"its source changed or is unavailable"};
  const layer=t=>t.parentElement.querySelector(".figure-layer");
  // The layer repeats the paragraph with invisible letters, so an underline
  // falls under the same characters. A scrollbar narrows the text beside it.
  function fitLayer(t) {
    const l=layer(t);
    // Whole pixels can wrap a line that only just fits. Keep the fraction.
    l.style.width=t.getBoundingClientRect().width-(t.offsetWidth-t.clientWidth)+"px";
    l.style.height=t.clientHeight+"px";
    l.scrollTop=t.scrollTop;
  }
  function placed(id,text) {
    const saved=marks.get(id);
    if(!saved) return [];
    if(saved.text===text) return saved.rows;
    const d=delta(saved.text,text), shift=[...d.after].length-[...d.before].length;
    return saved.rows.flatMap(f=>f.to<d.from?[f]:f.from>d.to?[{...f,from:f.from+shift,to:f.to+shift}]:[]);
  }
  function drawMarks(id) {
    const t=area(id), note=$("figures-"+id);
    if(!t || !note) return;
    const rows=placed(id,t.value), chars=Array.from(t.value), l=layer(t);
    l.replaceChildren();
    let at=0;
    for(const f of rows) {
      if(f.from<at) continue;
      const m=el("span",chars.slice(f.from,f.to).join(""),"figure-mark "+f.state);
      l.append(chars.slice(at,f.from).join(""),m);
      at=f.to;
    }
    // A final line break needs something after it to take up its line.
    if(rows.length) l.append(chars.slice(at).join("")+"\u200b");
    fitLayer(t);
    const quiet=rows.filter(f=>f.state==="unlinked" || f.state==="unavailable"), open=rows.filter(f=>!quiet.includes(f));
    const items=open.map((f,i)=>{
      const b=action(f.text+" · "+figureNote[f.state],"figure-"+id+"-"+i,()=>checkFigure(id,f),"figure-note");
      b.setAttribute("aria-label","Check figure "+f.text+" · "+figureNote[f.state]);
      return b;
    });
    const focused=note.contains(document.activeElement)?document.activeElement.id:null;
    if(items.length>4) {
      const more=el("details"), wasOpen=note.querySelector("details")?.open;
      more.open=!!wasOpen;
      more.append(el("summary",(items.length-3)+" more figures to check"),...items.slice(3));
      note.replaceChildren(...items.slice(0,3),more);
    } else note.replaceChildren(...items);
    if(quiet.length) note.append(el("small",quiet.length+(quiet.length===1?" figure: ":" figures: ")+figureNote[quiet[0].state],"muted"));
    note.hidden=!rows.length;
    if(focused) $(focused)?.focus({preventScroll:true});
  }
  // Select the figure as it stands now, then open the passage to compare.
  function checkFigure(id,f) {
    ready(()=>{
      const b=block(id), t=area(id);
      const now=b && placed(id,b.text).filter(x=>x.text===f.text && x.state===f.state)
        .sort((x,y)=>Math.abs(x.from-f.from)-Math.abs(y.from-f.from))[0];
      if(!t || !now) return message("This figure changed. Wait for the marks to update.");
      const chars=Array.from(b.text), start=chars.slice(0,now.from).join("").length;
      t.focus({preventScroll:true});
      t.setSelectionRange(start,start+chars.slice(now.from,now.to).join("").length);
      caret(b);
      const l=b.links.find(x=>x.id===now.link), item=l && source(l.target);
      if(l && (f.state==="unavailable" || !item?.available))
        return message("The source of this figure changed or is unavailable. Restore the original, or check the citation in Check & export.");
      if(!item?.available || !canSwitch(true)) return;
      place().link=l.id;
      openSource(item);
    });
  }
  // Reading marks never blocks a save. Ask only about text that is saved.
  function askMarks(wait=400) {
    clearTimeout(markTimer);
    markTimer=setTimeout(()=>{
      if(!current()?.manuscript || !$("writingSheet") || failure) return;
      if(unsaved()) return askMarks();
      markSent=performance.now();
      Shiny.setInputValue("figures",{project:current().id,revision:revision(),token:++markToken},{priority:"event"});
    },Math.max(wait,Math.min(5000,3*markTook)));
  }
  Shiny.addCustomMessageHandler("figures",msg=>{
    if(msg.project!==current()?.id || msg.token!==markToken) return;
    markTook=performance.now()-markSent;
    // Another window can save between the question and the answer.
    if(msg.revision!==revision() || !(msg.figures || msg.failed)) return;
    marks.clear();
    const note=$("figureState");
    if(note) {
      note.hidden=!msg.failed;
      note.textContent=msg.failed?"Figures could not be checked. Open Check & export to see why.":"";
    }
    if(msg.failed) {for(const b of doc().blocks) drawMarks(b.id);return;}
    for(const b of doc().blocks) marks.set(b.id,{text:b.text,rows:msg.figures.filter(f=>f.block===b.id)});
    for(const b of doc().blocks) drawMarks(b.id);
  });
  function flush() {
    clearTimeout(timer);
    if(pending || failure || composing) return;
    for(const [id,value] of changed) {
      const original=block(id).text;
      if(original===value) {changed.delete(id);continue;}
      send("edit",{block:id,...delta(original,value)},()=>{
        if(changed.get(id)===value) changed.delete(id);
        links(block(id));
        askMarks();
        flush();
      });
      return;
    }
    status();
    const next=afterSave;
    afterSave=null;
    if(next) next();
  }
  function conflict() {
    show("Save needs attention");
    $("writingError").hidden=true;
    content.append(el("p",failure.error));
    const newer=failure.latest;
    if(newer) {
      for(const [id,value] of changed) {
        content.append(el("h3","Latest saved text"),el("p",newer.doc.blocks.find(b=>b.id===id)?.text??"Paragraph removed","version"),
          el("h3","Your unsaved text"),el("p",value,"version"));
      }
      const reload=()=>{
        current().manuscript=newer;
        failure=null;
        changed.clear();
        modal.close();
        draw();
      };
      if(changed.size) content.append(action("Keep my edits as new paragraphs","writeMerge",()=>{
        const copies=Array.from(changed.values());
        send("recover",{revision:newer.revision,copies},()=>{
          failure=null;
          changed.clear();
          modal.close();
          draw();
          focus(current().manuscript.block);
        });
      },"primary"));
      content.append(action(changed.size?"Discard my unsaved edits":"Load latest version","writeReload",reload));
    } else content.append(action("Retry","writeRetry",()=>{failure=null;modal.close();flush();}));
  }
  Shiny.addCustomMessageHandler("writing",msg=>{
    if(msg.project!==current()?.id || pending?.token!==msg.token) return;
    const request=pending, data=msg.data;
    pending=null;
    content.inert=false;
    if($("writingSheet")) $("writingSheet").inert=false;
    if(data.error) {
      afterSave=null;
      if(request.action==="edit" || request.action==="recover" || data.latest) {failure=data;conflict();}
      else message(data.error);
      status();
      return;
    }
    if(data.row && request.action!=="version") current().manuscript=data.row;
    status();
    request.done?.(data);
  });
  function mutate(op,x={},done) {
    ready(()=>send(op,x,data=>{
      modal.close();
      draw();
      const id=data.row.block;
      if(id && area(id)) {
        focus(id);
        area(id).scrollIntoView({block:"nearest"});
      }
      done?.(data.row);
    }));
  }
  // Word-level changes separated by unchanged words can be judged independently.
  // Use a single replacement for very long selections to bound memory.
  function differences(original,revised) {
    // Match writing_numbers in R. Keep signed decimals and compound units
    // in one decision so a partial acceptance cannot manufacture a value.
    const unit=/(?:percentage\s+points?|percent|hours?|minutes?|seconds?|days?|weeks?|months?|years?|thousand|million|billion|trillion|[°º]\s?[CF]|℃|℉|mm\s?Hg|mcg|IU|k?U|fold|miles?|acres?|hectares?|degrees\s(?:C|F|Celsius|Fahrenheit)|(?:kilo|centi|milli|micro|nano)?(?:grams?|lit(?:re|er)s?|met(?:re|er)s?|moles?)|[kMGT]B|ppm|ppb|[kmnµμp]?mol|[kmcnµμ]?m|[kmµμcnp]?g|[mdµμn]?[Ll]|[mµμnpf]?M|[mµμn]?s|[kMG]?Hz|[khM]?Pa|[kM]?J|kcal|[kM]?W|[mk]?V|m?Sv|m?Gy|hrs?|min|h|d|wk|yrs?)[²³]?(?![\p{L}\p{M}\p{N}_])/u.source;
    const digits=/(?:(?:\d{1,3}(?:[ \u202f\u00a0\u2009]\d{3}(?!\d))+|\d+)(?:[.,·⋅]\d+)*|[.·⋅]\d+)/u.source;
    const raised="(?:\\^[+−-]?\\d+|[⁺⁻]?[⁰¹²³⁴-⁹]+)";
    const number=String.raw`(?:[<>≤≥⩽⩾]=?\s*)?(?:[+−-]\s*|(?<![\p{L}\p{N}%°)]|\d\s)[\u00ad‐-–])?`+digits+String.raw`(?:[eE][+−-]?\d+|\s*[x×*·⋅]\s*10`+raised+"|"+raised+")?";
    const tokens=new RegExp(number+String.raw`(?:(?:\s*|[-‐‑])(?:%|`+unit+String.raw`)(?:\s*(?:\/|per\s)\s*`+unit+
      String.raw`|\s*[.·⋅]?\s*`+unit+String.raw`[⁻-][¹²³])*)?|\s+|[\p{L}\p{M}\p{N}]+|[^\s]`,"gu");
    const parts=s=>s.match(tokens)||[];
    const a=parts(original), b=parts(revised);
    if(original===revised) return [];
    if((a.length+1)*(b.length+1)>250000 || !a.length || !b.length)
      return [delta(original,revised)];
    const l=Array.from({length:a.length+1},()=>new Uint32Array(b.length+1));
    for(let i=a.length-1;i>=0;i--) for(let j=b.length-1;j>=0;j--)
      l[i][j]=a[i]===b[j]?l[i+1][j+1]+1:Math.max(l[i+1][j],l[i][j+1]);
    const changes=[];
    let i=0,j=0,pos=0,hunk=null;
    while(i<a.length || j<b.length) {
      if(i<a.length && a[i]===b[j]) {
        if(hunk) {changes.push(hunk);hunk=null;}
        pos+=[...a[i++]].length;j++;
      } else {
        hunk??={from:pos,to:pos,before:"",after:""};
        if(j===b.length || (i<a.length && l[i+1][j]>=l[i][j+1])) {
          pos+=[...a[i]].length;
          hunk.before+=a[i++];hunk.to=pos;
        } else hunk.after+=b[j++];
      }
    }
    if(hunk) changes.push(hunk);
    return changes;
  }
  function suggest(b,replaces) {
    show(replaces?"Rework against the latest paragraph":"Suggest edits");
    const edit=el("textarea"),reason=el("input");
    edit.id="suggestText";edit.rows=6;edit.value=b.text;
    reason.id="suggestReason";reason.value=replaces?.reason||"";
    reason.placeholder="Why change this? (optional)";
    reason.setAttribute("aria-label","Reason for edit");
    edit.setAttribute("aria-label","Proposed paragraph");
    if(replaces) {
      content.append(el("p","Your earlier suggestion","muted"),mark(replaces),
        el("p","Edit the current paragraph below. Saving replaces the earlier proposal and keeps its history."));
    } else content.append(el("p","Edit a copy of this paragraph. You can review independent changes separately.","muted"));
    edit.oninput=()=>{edit.dataset.edited=String(edit.value!==b.text);};
    const submit=action("Save suggestions","writePropose",()=>{
      const changes=differences(b.text,edit.value);
      if(!changes.length) return message("Edit the text before saving a suggestion.");
      mutate("propose",{block:b.id,changes,reason:reason.value,replaces:replaces?.id},reviewGroup);
    },"primary");
    content.append(edit,reason,submit);
    edit.focus();
  }
  function mark(r) {
    const p=el("p",null,"version");
    if(r.before) p.append(el("span","Removed text ","sr"),el("del",r.before));
    if(r.after) p.append(el("span","New text ","sr"),el("ins",r.after));
    return p;
  }
  function reviewGroup(row) {
    const index=doc().pending.findIndex(r=>r.group===row.detail.group);
    if(index<0) return message("This suggestion is unavailable. Reopen Review changes.");
    review(index);
  }
  function author(who) {
    return who==="harnessr"?"Offline check with harnessr":who==="local rules"?"Local rules":"You";
  }
  function review(index) {
    const rows=doc().pending;
    if(!rows.length) return versions(revision());
    index=Math.min(index,rows.length-1);
    const r=rows[index], b=block(r.block);
    show("Change "+(index+1)+" of "+rows.length);
    const group=rows.filter(x=>x.group===r.group);
    content.append(el("small",author(r.author)+" · Suggested against v"+r.basis+
      (group.length>1?" · "+group.length+" remaining in this group":"")),
      el("p",r.reason||"Suggested wording"));
    const p=mark(r);
    if(!r.conflict) {
      p.prepend(document.createTextNode([...b.text].slice(0,r.from).join("")));
      p.append(document.createTextNode([...b.text].slice(r.to).join("")));
    } else content.append(el("p","The text or its citations changed. Compare the current version before reworking.","writing-warning"),
      el("p",b.text,"version"));
    content.append(p);
    const refs=r.evidence.map(l=>source(l.target)).filter(Boolean);
    content.append(el("p",refs.length?refs.map(label).join(" · "):"No evidence linked when proposed.","muted"));
    if(r.editorial && !r.conflict) content.append(el("small","Accepting keeps the citation and leaves your verdict unchanged."));
    else if(r.attach?.length) content.append(el("small","Accept to link "+r.attach.length+" quoted passage"+(r.attach.length===1?"":"s")+" to this paragraph."));
    if(r.evidence.length && !r.editorial) {
      const details=el("details");
      details.append(el("summary","Compare source wording"));
      for(const l of r.evidence) details.append(el("small",label(source(l.target))),el("p",l.quote,"version"));
      content.append(details);
    }
    const decide=op=>mutate(op,{proposal:r.id},()=>{if(doc().pending.length)review(index);});
    const accept=r.conflict?action("Rework","writeRework",()=>suggest(b,r),"primary"):
      action("Accept","writeAccept",()=>decide("accept"),"primary");
    const next=action("Next","writeNext",()=>review((index+1)%rows.length),"quiet");
    next.hidden=rows.length<2;
    const actions=bar(accept,action("Reject","writeReject",()=>decide("reject")),spacer(),next);
    actions.classList.add("decision-actions");
    content.append(actions);
  }

  function versions(n) {
    send("version",{prior:n},({row})=>{
      show("Version history");
      const previous=action("‹ Earlier","writeEarlier",()=>versions(n-1));
      const next=action("Later ›","writeLater",()=>versions(n+1));
      previous.disabled=!n;next.disabled=n>=revision();
      const names={recover:"Recovered edits",edit:"Edited text",start:"Blank manuscript",add:"Added paragraph",delete:"Deleted paragraph",
        style:"Changed style",move:"Moved paragraph",cite:"Linked evidence",relocate:"Moved citation",unlink:"Removed citation",
        fromDiscussion:"Suggested wording",editorial:"Suggested quotation",propose:"Suggested edits",accept:"Accepted suggestion",reject:"Rejected suggestion",restore:"Restored version "+row.detail?.prior};
      content.append(bar(previous,el("strong","v"+n+" of "+revision()),next),
        el("p",names[row.action]+" · "+author(row.actor)+(row.created?" · "+new Date(row.created).toLocaleString():"")));
      if(row.action==="edit") content.append(mark(row.detail));
      if(row.detail?.proposal) content.append(el("small","Proposed by "+author(row.detail.proposal.author).toLowerCase()),
        mark(row.detail.proposal),el("p",row.detail.proposal.reason));
      if(["propose","fromDiscussion","editorial"].includes(row.action)) for(const r of row.doc.pending.filter(r=>r.group===row.detail.group)) content.append(mark(r));
      const body=el("details");
      body.append(el("summary","Text at this version · "+row.doc.pending.length+" pending"));
      for(const b of row.doc.blocks) {
        body.append(el("p",b.text,"version "+b.style));
        for(const l of b.links) body.append(el("small",label(source(l.target))+" · "+l.from+"–"+l.to));
      }
      content.append(body);
      if(n<revision()) content.append(action("Restore this version","writeRestore",()=>mutate("restore",{prior:n}),"primary"));
      else if(n>0) content.append(action("Undo last change","writeUndo",()=>mutate("restore",{prior:n-1})));
      content.append(el("small","Restoring saves a new version. Later edits remain in history."));
    });
  }
  function linkPicker(b,span) {
    show("Cite evidence");
    const query=el("input"), list=el("div");
    query.type="search";query.placeholder="Search papers or statements";query.setAttribute("aria-label",query.placeholder);
    const kind=el("select");
    kind.id="linkKind";kind.setAttribute("aria-label","Evidence type");
    kind.append(new Option("Findings","finding"),new Option("Claims","claim"));
    const selected=[...b.text].slice(span.from,span.to).join("");
    content.append(el("p",selected?"For “"+selected+"”":"Cite at the cursor. Select text first to link a specific passage.","muted"),
      bar(kind,query),list);
    const filter=()=>{
      list.replaceChildren();
      const items=sources().filter(t=>t.kind===kind.value && [t.label,t.statement,t.quote].join(" ").toLowerCase().includes(query.value.toLowerCase()));
      if(!items.length) list.append(el("p","No matching evidence.","muted"));
      for(const t of items) {
        const btt=action("","cite-"+t.id,()=>mutate("cite",{block:b.id,...span,target:t.id}),"source-choice");
        btt.disabled=!t.available;
        btt.append(el("strong",label(t)),el("small",t.available?t.verdict.replaceAll("_"," "):"Unavailable"),
          el("p",t.statement || t.quote));
        list.append(btt);
      }
    };
    kind.onchange=query.oninput=filter;
    filter();query.focus();
  }
  function selectCitation(b,l) {
    modal.close();
    const t=area(b.id),chars=Array.from(b.text);
    t.focus();
    t.setSelectionRange(chars.slice(0,l.from).join("").length,chars.slice(0,l.to).join("").length);
    t.scrollIntoView({block:"center"});
    caret(b);
  }
  function compare(b,l) {
    if(!options.compare({revision:revision(),block:b.id,link:l.id},()=>selectCitation(b,l)))
      message("Wait for the source reader to finish loading, then compare again.");
  }
  function manage(b,l) {
    show("Citation details");
    const t=source(l.target);
    content.append(el("strong",label(t)),el("p","“"+l.quote+"”","version"),
      el("p",l.anchor?"Selected text when linked · "+l.anchor:"Linked at the cursor.","muted"));
    if(l.recheck) content.append(el("p","The linked text changed. Check the source and move this citation to the intended wording.","writing-warning"));
    const move=action("Move citation","moveCitation",()=>{
      moving={source:b.id,link:l.id};
      modal.close();draw();
    },"primary");
    move.disabled=!t.available;
    const find=action("Select text","findCitation",()=>selectCitation(b,l));
    content.append(action("Compare passages","compareCitation",()=>compare(b,l)));
    content.append(bar(find,move,action("Remove link","unlinkCitation",()=>mutate("unlink",{source:b.id,link:l.id,block:b.id}),"quiet")));
  }
  function links(b) {
    const box=$("links-"+b.id);
    if(!box) return;
    box.replaceChildren();
    for(const l of b.links) {
      const t=source(l.target);
      const open=action(label(t),"linked-"+l.id,()=>ready(()=>{
        if(!canSwitch(true))return;
        if(!place().source || place().cursor?.block!==b.id) caret(b);
        place().link=l.id;
        openSource(t);
      }),"linked-source");
      if(place().link===l.id && place().source?.id===t.id && !$("companion").hidden)
        open.setAttribute("aria-current","true");
      open.disabled=!t.available;
      open.title=l.anchor || l.quote;
      const more=action("…","options-"+l.id,()=>ready(()=>{
        // The latest edit may have moved this link since the button was drawn.
        const saved=block(b.id), link=saved?.links.find(x=>x.id===l.id);
        if(link) manage(saved,link);
        else message("The citation changed. Reopen the paragraph.");
      }),"link-options");
      more.setAttribute("aria-label","Manage citation "+label(t));
      const wrap=el("span",null,"link-pair");
      wrap.append(open,more);
      if(!t.available || l.recheck) wrap.append(el("small",!t.available?"Unavailable":"Recheck text","writing-warning"));
      box.append(wrap);
    }
  }
  function locate() {
    const link=$("linked-"+place().link);
    if(!link) return;
    resize();
    document.querySelectorAll(".linked-source[aria-current]").forEach(b=>b.removeAttribute("aria-current"));
    link.setAttribute("aria-current","true");
    if(link.clientWidth) {
      const sheet=$("document"),r=link.getBoundingClientRect(),d=sheet.getBoundingClientRect();
      if(r.bottom>d.bottom || r.top<d.top)sheet.scrollTop+=r.top-d.top-sheet.clientHeight*.65;
    }
  }
  function check() {
    send("check",{},data=>{
      show("Check & export");
      content.append(el("p","Local checks compare each paragraph with the linked excerpts. "+data.unchecked,"muted"));
      if(data.links.length) {
        const list=el("div");
        for(const ref of data.links) {
          const b=block(ref.block),l=b.links.find(x=>x.id===ref.id);
          const name="¶ "+(doc().blocks.indexOf(b)+1)+" · "+ref.label+" · p. "+ref.page+" · "+ref.target.split("-")[0];
          const btn=action("Compare passages",null,()=>compare(b,l),"check-link compare-link");
          const words=Array.from(b.text).slice(l.from,l.to);
          btn.append(el("small",name+" · "+ref.comparison.passages.length+" "+
            (ref.comparison.passages.length===1?"passage":"passages")),
            el("span",words.length>88?words.slice(0,85).join("")+"…":words.join("")||"Linked at the cursor"));
          list.append(btn);
        }
        if(data.links.length>2) {
          const group=el("details");
          group.append(el("summary","Compare passages by citation ("+data.links.length+")"),list);
          content.append(group);
        } else content.append(list);
      }
      if(!data.flags.length) content.append(el("p","No issues found by the available checks."));
      for(const f of data.flags) {
        content.append(action("¶ "+f.position+" · "+f.type+" · "+f.message,null,()=>{
          modal.close();focus(f.block);area(f.block).scrollIntoView({block:"center"});
        },"check-link"));
        if(f.offer) {
          const id=f.offer.pending;
          const quote=action(id?"Review saved quotation":"Suggest exact quotation",null,()=>{
            if(!id) return mutate("editorial",{block:f.block,link:f.offer.link},reviewGroup);
            const index=doc().pending.findIndex(r=>r.id===id);
            if(index<0) return message("Reopen Review changes to see the latest suggestions.");
            review(index);
          },"check-quote");
          quote.setAttribute("aria-label",quote.textContent+" for paragraph "+f.position+" · "+f.message);
          content.append(quote);
        }
      }
      content.append(el("p","Markdown includes current text and citations. The separate JSON files include the full history, rejected and pending suggestions, and checks. Personal review notes stay out.","hint"),
        el("p","Each footnote says whether a person has verified the cited claim or finding.","hint"),
        bar(action("Create local export","writeExport",()=>send("export",{},exported),"primary"),
          action("Make a clean copy","writeClean",()=>send("clean",{},clean),"quiet")));
    });
  }
  function exported(meta) {
    show("Manuscript saved");
    content.append(el("p","Version "+meta.revision+" · "+meta.pending+" pending suggestions"),
      el("p",meta.status_labels?"Footnotes show review status.":"Clean copy. Footnotes do not show review status. manifest.json records this choice."),
      el("p","Saved in your project folder under Manuscripts/"+meta.id,"muted"),
      action("Download ZIP","writeZip",()=>$("writingDownload").click(),"primary"));
  }
  // A clean copy hides what is still open, so show that list first.
  function clean(open) {
    show("Make a clean copy");
    const total=open.citations.length+open.figures.length+open.warnings.length;
    const some=(n,one,many)=>n+" "+(n===1?one:many);
    content.append(el("p",total?"The clean copy leaves out review status. These items are still open:":
      !open.cited?"This manuscript has no citations, so no review status is left out.":
      "Every citation is verified, and the checks marked no cited figure or quotation. The clean copy leaves out review status."));
    const list=el("ul",null,"clean-list");
    for(const c of open.citations) list.append(el("li","¶ "+c.position+" · "+c.label+", p. "+c.page+" · "+c.status));
    for(const f of open.figures) list.append(el("li","¶ "+f.position+" · "+f.text+" · "+figureNote[f.state]));
    for(const w of open.warnings) list.append(el("li","¶ "+w.position+" · "+w.type+" · "+w.message));
    if(total) content.append(list);
    const loose=open.uncited, notes=[];
    if(loose.paragraphs) notes.push(some(loose.paragraphs,"paragraph has","paragraphs have")+" no linked evidence, with "+
      some(loose.figures,"figure","figures")+" that nobody can compare.");
    if(open.causal) notes.push(some(open.causal,"cited paragraph uses","cited paragraphs use")+" causal wording. Check that the study design supports it.");
    for(const n of notes) content.append(el("p",n,"clean-count"));
    content.append(bar(action(total?"Make clean copy anyway":"Make clean copy","writeCleanConfirm",
      ()=>send("export",{status:false,seen:open.key},exported),total?"":"primary"),
      action("Export with status","writeWithStatus",()=>send("export",{},exported),total?"primary":"quiet")));
  }
  function blockMenu(b) {
    const n=doc().blocks.indexOf(b);
    show("Paragraph "+(n+1));
    const style=el("select");style.id="writeStyle";style.setAttribute("aria-label","Paragraph style");
    for(const key of ["paragraph","heading","subheading","quotation"])
      style.append(new Option(key[0].toUpperCase()+key.slice(1),key));
    style.value=b.style;
    style.onchange=()=>mutate("style",{block:b.id,style:style.value});
    const move=position=>mutate("move",{block:b.id,position});
    const up=action("Move up","writeUp",()=>move(n)),down=action("Move down","writeDown",()=>move(n+2));
    up.disabled=n===0;down.disabled=n===doc().blocks.length-1;
    const remove=action("Delete paragraph","writeDelete",()=>{
      show("Delete this paragraph?");
      content.append(el("p",b.text,"version"),el("p","The text and citations remain in version history."),
        action("Delete paragraph","confirmWriteDelete",()=>mutate("delete",{block:b.id}),"stop"));
    },"stop");
    remove.disabled=doc().blocks.length===1;
    content.append(bar(style,up,down),remove);
  }
  function draw() {
    const sheet=$("writingSheet");
    if(!sheet) return;
    sheet.replaceChildren();
    if(moving) {
      sheet.append(bar(el("span","Select the new text or place the cursor."),
        action("Move here","writeHere",()=>atParagraph((b,span)=>{
          if(!moving) return;
          const x={...moving,block:b.id,...span};
          moving=null;mutate("relocate",x);
        }),"primary"),action("Cancel",null,()=>{moving=null;draw();},"quiet")));
    } else {
      const tools=bar(action("+ Paragraph","writeAdd",()=>mutate("add",{block:active().id})),
        action("Cite","writeCite",()=>atParagraph(linkPicker)),
        action("Suggest edits","writeSuggest",()=>atParagraph(b=>suggest(b))),
        action("Ask about this paragraph","askParagraph",()=>atParagraph((b,span)=>askParagraph(b.id,revision(),span)),"quiet"),
        action("Paragraph options","writeOptions",()=>atParagraph(blockMenu),"quiet"));
      const ask=tools.querySelector("#askParagraph");
      ask.setAttribute("aria-label",ask.textContent);
      ask.replaceChildren("Ask",el("span"," about this paragraph","wide-label"));
      tools.classList.add("write-tools");
      tools.setAttribute("role","group");
      tools.setAttribute("aria-label","Paragraph actions");
      sheet.append(tools);
    }
    doc().blocks.forEach((b,i)=>{
      const wrap=el("div",null,"writing-block");
      const t=el("textarea",null,"manuscript-input "+b.style);
      t.id="paragraph-"+b.id;t.rows=1;
      t.setAttribute("aria-label","Paragraph "+(i+1));
      t.placeholder=i?"Continue writing…":"Start writing here. Select text and choose Cite to link evidence.";
      t.value=changed.get(b.id)??b.text;
      // A pause in an input method can outlast the autosave delay. Only
      // commit the chosen text, including when a previous edit finishes.
      t.addEventListener("compositionstart",()=>{
        composing=t;
        clearTimeout(timer);
        status();
      });
      t.addEventListener("compositionend",()=>{
        if(composing!==t) return;
        composing=null;
        t.oninput();
      });
      t.oninput=()=>{
        if(area(b.id)!==t)return;
        changed.set(b.id,t.value);
        size(t);
        drawMarks(b.id);
        if(document.activeElement===t) caret(b);
        clearTimeout(timer);
        if(!failure && !composing) timer=setTimeout(flush,350);
        status();
      };
      // A queued select can fire after focus moves to another block. Never
      // let that event change the paragraph used by Ask, Cite or Suggest edits.
      t.onfocus=t.onselect=t.onkeyup=t.onclick=()=>{
        if(document.activeElement===t && area(b.id)===t) caret(b);
      };
      t.onblur=()=>{
        if(area(b.id)===t && place()?.cursor?.block===b.id) caret(b);
        if(changed.has(b.id))flush();
      };
      t.onkeydown=e=>{
        if(e.key==="s" && (e.ctrlKey||e.metaKey)) {e.preventDefault();flush();}
      };
      const citations=el("div",null,"writing-links");
      citations.id="links-"+b.id;
      const field=el("div",null,"manuscript-field"), shown=el("div",null,"figure-layer "+b.style);
      shown.setAttribute("aria-hidden","true");
      t.onscroll=()=>fitLayer(t);
      field.append(t,shown);
      const note=el("div",null,"figure-notes");
      note.id="figures-"+b.id;note.hidden=true;
      note.setAttribute("role","group");note.setAttribute("aria-label","Figures to check in paragraph "+(i+1));
      wrap.append(field,note,citations);sheet.append(wrap);
      links(b);
    });
    resize();
    for(const b of doc().blocks) drawMarks(b.id);
    askMarks(50);
    status();
    if(place().source && !$("companion").hidden) locate();
    if(failure)message("Save needs attention. Choose Review changes to compare versions.");
  }
  function showWriter(box) {
    const state=el("small");state.id="writingState";state.setAttribute("role","status");
    const title=el("h2","Manuscript");
    const head=bar(title,spacer(),state);
    const controls=bar(action("Review changes","reviewChanges",()=>ready(()=>review(0))),
      action("History","writeHistory",()=>ready(()=>versions(revision())),"quiet"),
      action("Check & export","writeCheck",()=>ready(check),"quiet"));
    controls.classList.add("write-tools","document-tools");
    head.classList.add("manuscript-head");
    const error=el("p",null,"writing-warning");error.id="writingError";error.hidden=true;
    const unread=el("p",null,"writing-warning");
    unread.id="figureState";unread.hidden=true;unread.setAttribute("role","status");
    const sheet=el("div");sheet.id="writingSheet";
    const mast=el("div",null,"manuscript-tools");
    mast.append(head,controls);
    box.append(mast,error,unread,sheet);
    draw();
  }
  function switchView(value,id) {
    // An open source belongs to the current view. Close it on the way.
    if(!canSwitch(true)) return;
    leaveSource();
    if(!canSwitch()) return;
    ready(()=>{
      if(!canSwitch())return;
      if(value) window.reviewrReading.captureDraft();
      else moving=null;
      place().writing=value;
      render();
      if(value) {
        if(id) {focus(id);area(id).scrollIntoView({block:"center"});}
        else returnHere();
      } else window.reviewrReading.restoreDraft();
      window.reviewrReading.write();
    });
  }
  function tabs(barNode) {
    const evidence=action("Evidence","readEvidence",()=>{if(inEditor())switchView(false);});
    const writing=action("Write","writeManuscript",()=>{if(!inEditor())switchView(true);});
    evidence.setAttribute("aria-pressed",String(!inEditor()));
    writing.setAttribute("aria-pressed",String(inEditor()));
    const toggle=el("div",null,"write-switch");
    toggle.append(evidence,writing);
    barNode.append(toggle);
  }
  function backlinks(row,item) {
    doc().blocks.forEach((b,i)=>{
      if(b.links.some(l=>l.target===item.id))
        row.append(action("¶ "+(i+1)+" in manuscript",null,()=>switchView(true,b.id),"quiet"));
    });
  }
  function reset() {
    clearTimeout(timer);
    composing=null;
    changed.clear();pending=null;failure=null;afterSave=null;moving=null;
    clearTimeout(markTimer);marks.clear();markToken++;
    if(modal.open)modal.close();
  }
  // Never redraw under the cursor. Offer the newer version instead.
  function elsewhere(saved) {
    if(saved<=revision() || unsaved() || modal.open) return;
    const load=()=>ready(()=>send("latest",{},()=>{if(inEditor()) {draw();$("writingError").hidden=true;}}));
    if(!inEditor()) return load();
    message("Another window saved this manuscript. ");
    $("writingError").append(action("Load the latest version","writeLatest",load));
  }
  return {inEditor,elsewhere,showWriter,tabs,backlinks,unsaved,reset,returnHere,locate,
    fromDiscussion:(id,choice)=>mutate("fromDiscussion",{turn:id,choice},reviewGroup),
    refresh:()=>{if(inEditor()){doc().blocks.forEach(links);askMarks();}}};
};
