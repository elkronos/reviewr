// Each shortcut opens an existing project tool. Keep the unfinished paper
// form mounted when switching tasks, including a question without files.
window.reviewrStart=({el,button,send,tools,open})=>{
  const $=id=>document.getElementById(id);
  const choices=Array.from($("startChoices").querySelectorAll("button"));
  let choice;
  // The two project shortcuts share a list. Keep separate labels so a
  // late reply always offers the task that is currently selected.
  function select(id) {
    choice=id;
    const panel=$(id).getAttribute("aria-controls");
    for(const b of choices) {
      b.setAttribute("aria-pressed",String(b.id===id));
      const target=b.getAttribute("aria-controls");
      $(target).hidden=target!==panel;
    }
    if(panel==="reviewStart") {
      const metadata=id==="startMetadata";
      $("startSubtitle").textContent=metadata?
        "Choose a completed review to correct source details and group duplicate papers.":
        "Choose a completed review to inspect its steps, results and recorded timings.";
      $("startReviews").replaceChildren(el("p","Finding completed reviews…","muted"));
      send("recent");
    }
  }
  for(const b of choices) b.onclick=()=>select(b.id);
  $("startReturn").onclick=()=>{select("startPapers");$("question").focus();};
  $("startPatch").onclick=()=>tools.code("patches");
  $("startReplay").onclick=()=>tools.code("coding");
  return {
    reset:()=>{
      select("startPapers");
      $("startReviews").replaceChildren();
    },
    recent(reviews) {
      if($("welcome").hidden || $("reviewStart").hidden) return;
      const list=$("startReviews"), rows=reviews.filter(r=>r.complete);
      list.replaceChildren();
      if(!rows.length) list.append(el("p","No completed reviews yet. Run a sample review with the bundled papers or add your own.","muted"));
      for(const r of rows) {
        const metadata=choice==="startMetadata";
        const b=button("",()=>open(r.id,metadata?"library":"map"));
        b.setAttribute("aria-haspopup","dialog");
        const label=r.restored?"Restored copy":r.linked?"Revision":"Review";
        b.append(el("strong",r.question),el("small",label+" · "+new Date(r.created).toLocaleString()+
          (metadata?" · Open source library":" · Inspect workflow")));
        list.append(b);
      }
    }
  };
};
