// Keep the visible order stable while someone works through a filtered list.
window.reviewrQueue = (() => {
  "use strict";
  const filters={all:"All items",open:"Needs review",flagged:"Flagged",notes:"With notes",verified:"Verified"};
  function items(job,place) {
    return place.kind==="finding"?job.findings:job.claims;
  }
  function match(c,filter,drafts) {
    const pending=c.pending || drafts.has(c.id);
    if(filter==="open") return pending || !c.available || c.verdict!=="verified";
    if(filter==="flagged") return ["incorrect","needs_investigation"].includes(c.verdict);
    if(filter==="notes") return c.noted;
    if(filter==="verified") return c.available && c.verdict==="verified";
    return true;
  }
  function filter(job,place,drafts,choice) {
    place.filter=Object.hasOwn(filters,choice)?choice:"all";
    place.queue=items(job,place).filter(c=>match(c,place.filter,drafts)).map(c=>c.id);
  }
  function restore(job,place,saved) {
    place.kind=saved?.kind==="finding"?"finding":"claim";
    place.filter=Object.hasOwn(filters,saved?.filter)?saved.filter:"all";
    const list=items(job,place);
    place.queue=list.filter(c=>place.filter==="all" || !Array.isArray(saved?.queue) ||
      saved.queue.includes(c.id) || c.id===saved?.source?.id).map(c=>c.id);
  }
  function visible(job,place) {
    return items(job,place).filter(c=>place.filter==="all" || place.queue.includes(c.id));
  }
  function summary(job,place,drafts) {
    const all=items(job,place);
    const total=all.length;
    const unmatched=job.papers.filter(p=>p.decision!=="include").length;
    const unavailable=all.filter(c=>!c.available).length;
    const reviewed=all.filter(c=>c.available && c.verdict!=="unreviewed").length;
    const pending=all.filter(c=>c.pending || drafts.has(c.id)).length;
    const verify=all.filter(c=>c.available && c.verdict==="verified").length;
    const flagged=all.filter(c=>match(c,"flagged",drafts)).length;
    const level=!reviewed?"Not checked":reviewed===total&&!unmatched&&!pending&&!unavailable?"Checked":"Partly checked";
    const label=place.kind==="finding"?"findings":"claims";
    const waiting=visible(job,place).filter(c=>match(c,"open",drafts)).length;
    return {
      headline:level+" · "+reviewed+" of "+total+" "+label+" reviewed",
      detail:verify+" verified · "+flagged+" flagged · "+pending+" drafts · "+unavailable+
        " unavailable · "+unmatched+" sources without a match",
      waiting,
      next:visible(job,place).find(c=>c.available && match(c,"open",drafts))
    };
  }
  return {filters,items,restore,filter,visible,summary};
})();
