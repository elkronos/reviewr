// Only navigation coordinates and opaque identifiers go into browser storage.
// Review text and decisions are owned by the project database.
window.reviewrReading = (() => {
  "use strict";
  const $ = id => document.getElementById(id);
  let key, place, timer, pendingSelection;
  const clamp = value => Number.isFinite(value) ? Math.max(0,Math.round(value)) : 0;

  function write() {
    clearTimeout(timer);
    if (!key) return;
    try { localStorage.setItem(key, JSON.stringify(place)); }
    catch { $("footer").textContent="Browser storage unavailable · Your place is remembered for this session only"; }
  }
  function defer() {
    clearTimeout(timer);
    timer=setTimeout(write,120);
  }
  function open(job) {
    clearTimeout(timer);
    const copy=document.querySelector('meta[name="reviewr-recovery"]')?.content;
    key="reviewr.place.v1."+(copy?copy+".":"")+job.id;
    let saved;
    try { saved=JSON.parse(localStorage.getItem(key)); } catch {}
    place={draft:{},source:null,step:0,stepY:0,expanded:false,discussion:false};
    window.reviewrQueue.restore(job,place,saved);
    if (saved && typeof saved==="object") {
      if (saved.draft && typeof saved.draft==="object") place.draft=saved.draft;
      place.writing=job.state==="complete" && saved.writing===true;
      if (saved.cursor && job.manuscript?.doc.blocks.some(b=>b.id===saved.cursor.block)) {
        const c=saved.cursor;
        place.cursor={block:c.block,start:clamp(c.start),end:clamp(c.end),y:clamp(c.y),top:clamp(c.top)};
      }
      place.link=saved.link;
      const src=saved.source;
      const claim=(place.writing?[...job.claims,...job.findings]:window.reviewrQueue.items(job,place)).find(c=>c.id===src?.id);
      if (claim?.available && claim.version===src.version && Number.isInteger(src.page) &&
          src.page>0 && src.page<=claim.count) place.source=src;
      if (job.state==="complete" && Number.isInteger(saved.step) && saved.step>0 && saved.step<5) {
        place.step=saved.step;
        place.stepY=clamp(saved.stepY);
      }
      place.discussion=saved.discussion===true;
      place.expanded=saved.expanded===true;
      place.zoom=Math.min(3,clamp(saved.zoom));
      place.pan=clamp(saved.pan);
    }
    pendingSelection=null;
    return place;
  }
  function detach() {
    write();
    key=null;
  }
  // The citation button takes focus on pointer down. Capture the text range first.
  function selection() {
    const range=window.getSelection();
    const node=range?.anchorNode;
    const para=node?.parentElement;
    if (!para?.classList.contains("claim-text") || range.focusNode!==node ||
        node.nodeType!==Node.TEXT_NODE || range.isCollapsed) return null;
    return {id:para.id,start:range.anchorOffset,end:range.focusOffset};
  }
  document.addEventListener("pointerdown",event=>{
    pendingSelection=event.target.closest(".citation,.step") ? selection() : null;
  },true);
  function captureDraft(id) {
    if (!place) return;
    const focus=id || document.activeElement?.id;
    const active=$("document").contains($(focus)) ? focus : "";
    place.draft={y:scrollY,width:innerWidth,focus:active,
      range:pendingSelection || selection(),exclusions:!!$("excluded")?.open};
    pendingSelection=null;
    write();
  }
  function restoreDraft(id) {
    // Returning focus can synchronously trigger a save of the narrower
    // layout's scroll position. Keep the pre-citation coordinates intact.
    const d={...place.draft};
    if ($("excluded")) $("excluded").open=!!d.exclusions;
    const b=$(id || d.focus);
    if (b && $("document").contains(b)) b.focus({preventScroll:true});
    const range=d.range, node=$(range?.id)?.firstChild;
    if (node?.nodeType===Node.TEXT_NODE && node.parentElement.classList.contains("claim-text")) {
      const offset=n=>Math.min(node.length,clamp(n));
      window.getSelection().setBaseAndExtent(node,offset(range.start),node,offset(range.end));
    }
    window.scrollTo(0,clamp(d.y));
    if (b && d.width!==innerWidth) b.scrollIntoView({block:"nearest"});
  }
  function captureSource(claim,form) {
    if (!claim || !form?.current || $("companion").hidden) return;
    const f=document.activeElement;
    place.source={id:claim.id,version:claim.version,page:form.current,
      preferPDF:form.preferPDF,large:form.large,left:form.viewport.scrollLeft,top:form.viewport.scrollTop,
      width:innerWidth,y:scrollY,focus:$("companion").contains(f) ? f.id : "",
      start:form.note.selectionStart,end:form.note.selectionEnd,noteScroll:form.note.scrollTop,
      revision:form.revision};
    defer();
  }
  function restoreSource(form,src) {
    if (src.width===innerWidth) {
      form.viewport.scrollTo(clamp(src.left),clamp(src.top));
      window.scrollTo(0,clamp(src.y));
    } else $("companion").scrollIntoView({block:"start"});
    const control=$(src.focus);
    const dest=control && $("companion").contains(control) && !control.disabled && !control.hidden ?
      control : $("backToDraft");
    dest.focus({preventScroll:true});
    if (src.revision===form.revision) {
      form.note.setSelectionRange(clamp(src.start),clamp(src.end));
      form.note.scrollTop=clamp(src.noteScroll);
    }
  }
  if ("scrollRestoration" in history) history.scrollRestoration="manual";
  return {open,detach,write,defer,captureDraft,restoreDraft,captureSource,restoreSource};
})();
