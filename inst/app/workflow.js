// The connected strip and the expanded list use the same buttons and handlers.
window.reviewrWorkflow = (() => {
  "use strict";
  const $=id=>document.getElementById(id);
  const labels=["Plan","Gather","Screen","Extract","Draft"];
  let place, zoom=0, changed;
  function describe(job,k) {
    const n=job.papers.length;
    const included=job.papers.filter(p=>p.decision==="include").length;
    const pages=job.papers.reduce((sum,p)=>sum+p.count,0);
    const targets=window.reviewrQueue.items(job,place);
    const count=targets.filter(c=>c.available && c.verdict!=="unreviewed").length;
    const metrics=[n+(n===1?" file":" files"),
      Number.isFinite(pages)?pages+(pages===1?" page":" pages"):"Page count pending",
      included+" of "+n+" matched",included+(included===1?" passage":" passages"),
      count+" of "+targets.length+" "+(place.kind==="finding"?"findings":"claims")+" reviewed"];
    if (job.coded) metrics[3]=included+(included===1?" source checked":" sources checked");
    const notes=["No API calls","Read local text",n-included+" for manual review","Checked wording","Human decisions"];
    const current=job.step===k+1;
    const ready=k<job.completed && (k!==4 || job.state==="complete");
    let state=ready?(k===4?"Draft ready":"Complete"):"Waiting";
    if (current && job.state!=="complete") {
      state=({planned:"Ready",running:job.stopping?"Stopping":"Running",paused:"Paused",
        interrupted:"Interrupted",stopped:"Stopped",failed:"Needs attention"})[job.state] || "Waiting";
    }
    if (ready && job.lineage && k>0 && k+1<job.lineage.first) state="Reused";
    return {state,metric:ready?metrics[k]:"",note:ready?notes[k]:"",
      available:ready||current,done:ready&&job.state!=="planned"};
  }
  function update() {
    const expanded=!!place.expanded, flow=$("flow");
    $("expand").setAttribute("aria-expanded",String(expanded));
    $("expand").textContent=expanded?"Collapse workflow":"Expand workflow";
    $("flowTools").hidden=!expanded;
    flow.classList.toggle("expanded",expanded);
    flow.classList.toggle("closer",expanded && zoom>0);
    flow.style.setProperty("--node-width", (186+zoom*40)+"px");
    $("smaller").disabled=zoom===0;
    $("larger").disabled=zoom===3;
    $("fit").disabled=zoom===0;
    flow.scrollLeft=expanded ? place.pan||0 : 0;
  }
  function setup(view,remember) {
    place=view;
    changed=remember;
    zoom=Number.isInteger(place.zoom)?place.zoom:0;
    $("expand").onclick=()=>{
      place.expanded=!place.expanded;
      update();
      changed();
    };
    function scale(n) {
      zoom=place.zoom=Math.max(0,Math.min(3,n));
      if (!zoom) place.pan=0;
      update();
      if (zoom) $("flow").querySelector('[aria-current="step"]')?.scrollIntoView({block:"nearest",inline:"center"});
      changed();
    }
    $("larger").onclick=()=>scale(zoom+1);
    $("smaller").onclick=()=>scale(zoom-1);
    $("fit").onclick=()=>scale(0);
    $("flow").onscroll=()=>{
      if (place.expanded && zoom) {place.pan=$("flow").scrollLeft;changed();}
    };
  }
  function render(job,current,inspect) {
    const flow=$("flow"),previous=document.activeElement;
    const keep=flow.contains(previous)?previous.id:null;
    const steps=labels.map((label,k)=>{
      const info=describe(job,k);
      const b=document.createElement("button");
      b.type="button";b.className="step";b.id="step-"+(k+1);
      b.setAttribute("aria-current",current===k+1?"step":"false");
      b.setAttribute("aria-disabled",String(!info.available));
      b.setAttribute("aria-label",["Step "+(k+1),label,info.state,info.metric,info.note].filter(Boolean).join(", "));
      function part(text,cls) {
        const span=document.createElement("span");
        span.className=cls;span.textContent=text;b.append(span);
      }
      part(info.done?"✓":String(k+1),"num");part(label,"step-name");
      part(info.state,"stage-state");part(info.metric,"stage-metric");part(info.note,"stage-detail");
      b.onclick=()=>{if(info.available) inspect(k+1);};
      b.onkeydown=e=>{
        if (e.altKey || e.ctrlKey || e.metaKey || e.shiftKey || e.isComposing) return;
        const position=({ArrowRight:k+1,ArrowDown:k+1,ArrowLeft:k-1,ArrowUp:k-1,Home:0,End:4})[e.key];
        if (position===undefined) return;
        e.preventDefault();
        steps[Math.min(4,Math.max(0,position))].focus();
      };
      return b;
    });
    flow.replaceChildren(...steps);
    update();
    if (keep) $(keep)?.focus({preventScroll:true});
  }
  return {setup,render,labels,describe};
})();
