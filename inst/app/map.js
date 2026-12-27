// One modal overlays the mounted page, editor, replay or diff. A response
// belongs to the generation that requested it, even across close and reopen.
window.reviewrMap=options=>{
  "use strict";
  const {el,button,current,ready,open,inspect}=options;
  const $=id=>document.getElementById(id);
  const dialog=$("runMap"),body=$("mapBody"),title=$("mapTitle"),msg=$("mapMsg");
  const unknown="Unavailable";
  const value=x=>x==null || x===""?unknown:String(x);
  let map,selected,zoom=0,vertical=false,ticket=0,callback,place,origin,goHunk;
  const action=(label,id,fn,cls="")=>{
    const b=button(label,fn,cls);
    if(id)b.id=id;
    return b;
  };
  const row=(...parts)=>{const bar=el("div",null,"map-bar");bar.append(...parts);return bar;};
  function fact(name,val) {
    const item=el("div",null,"map-fact");
    item.append(el("small",name),el("strong",value(val)));
    return item;
  }
  function select(label,choices,active,id) {
    const box=el("select");
    box.setAttribute("aria-label",label);
    box.id=id;
    for(const [key,text] of choices) box.add(new Option(text,key));
    box.value=active;
    return box;
  }
  function note(text="",error=false) {
    msg.textContent=text;msg.hidden=!text;msg.classList.toggle("problem",error);
  }
  function send(op,fields,then) {
    callback=then;
    body.inert=true;
    note("Checking saved records…");
    Shiny.setInputValue("mapAction",{op,request:++ticket,project:current()?.id,...fields},{priority:"event"});
  }
  Shiny.addCustomMessageHandler("mapReply",r=>{
    if(!dialog.open || r.request!==ticket || !callback)return;
    const done=callback;callback=null;body.inert=false;note();
    if(r.data.error)return note(r.data.error,true);
    done(r.data);
  });
  function remember() {
    if(!map || !place)return;
    const trace=$("mapTrace");
    try {sessionStorage.setItem(place,JSON.stringify({
      key:map.nodes[selected]?.id,zoom,vertical,pan:trace?.scrollLeft||0,top:trace?.scrollTop||0,
      attempt:map.latest?"current":map.attempt
    }));}catch{}
  }
  function restore() {
    try{return JSON.parse(sessionStorage.getItem(place))||{};}catch{return {};}
  }
  function close() {
    remember();ticket++;callback=null;
    dialog.close();body.replaceChildren();body.inert=false;note();
    if(origin.el?.isConnected)origin.el.focus({preventScroll:true});
    if(origin.dialog?.open)origin.dialog.scrollTop=origin.scroll;
    map=null;
  }
  dialog.oncancel=e=>{e.preventDefault();close();};
  $("mapClose").onclick=close;
  function start(key,back) {
    const copy=document.querySelector('meta[name="reviewr-recovery"]')?.content;
    place="reviewr.map."+(copy?copy+".":"")+key;
    const parent=$("utility");
    origin={el:document.activeElement,dialog:parent,scroll:parent.scrollTop};
    map=null;goHunk=null;body.replaceChildren();note();
    $("mapKind").textContent="WORKFLOW";
    title.textContent="Run map";$("mapClose").textContent=back;
    dialog.showModal();title.focus();
  }
  function reading(attempt,step) {
    start("reading."+current().id,$("utility").open?"Back to tools":"Back to review");
    const saved=restore();
    load(attempt||saved.attempt||"current",step);
  }
  function load(attempt,step) {
    send("read",{attempt},r=>display(r.map,step));
  }
  function coding(data,step) {
    start("coding."+data.id,"Back to replay");
    display(data,step);
  }
  function patch(data,jump) {
    start("patch."+data.id,"Back to patch");
    goHunk=jump;
    send("patch",{id:data.id,revision:data.revision},r=>display(r.map));
  }
  function display(data,step) {
    map=data;
    const saved=restore();
    const isReview=map.type==="reading";
    const nodes=map.nodes;
    if(!nodes.length)return note("No recorded attempts are available.");
    zoom=Number.isInteger(saved.zoom)?Math.max(0,Math.min(3,saved.zoom)):0;
    vertical=saved.vertical===true;
    const last=nodes.findIndex(n=>n.id===saved.key);
    selected=step?step-1:last>=0?last:map.step-1;
    if(!Number.isInteger(selected) || !nodes[selected])selected=0;
    body.replaceChildren();dialog.scrollTop=0;
    $("mapKind").textContent=isReview?"REVIEW WORKFLOW":map.type==="patch"?"PATCH CHECKS":"CODING REPLAY";
    title.textContent=map.title;
    const toolbar=row();
    if(isReview) {
      const choices=[["current","Latest run"],...map.choices.filter(c=>c.id!==map.attempt || !map.latest).map(c=>[c.id,c.label])];
      const history=select("Inspect attempt",choices,map.latest?"current":map.attempt,"mapAttempts");
      history.onchange=()=>{remember();load(history.value);};
      toolbar.append(history,action("Refresh","mapRefresh",()=>{remember();load(map.latest?"current":map.attempt);},"quiet"));
    } else toolbar.append(el("small","Recorded order · Read only"));
    const layout=action("List","mapList",()=>{vertical=!vertical;layoutMap(true);});
    const scale=(label,id,delta)=>action(label,id,()=>{
      zoom=delta?Math.max(0,Math.min(3,zoom+delta)):0;
      vertical=false;layoutMap(true);
    });
    const minus=scale("−","mapMinus",-1),plus=scale("+","mapPlus",1);
    minus.setAttribute("aria-label","Zoom out");plus.setAttribute("aria-label","Zoom in");
    toolbar.append(el("span","","spacer"),layout,minus,scale("Fit","mapFit",0),plus);
    const canvas=el("div");canvas.id="mapTrace";
    canvas.setAttribute("role","group");canvas.setAttribute("aria-label",isReview?"Workflow steps":"Recorded checks");
    const panel=el("section");panel.id="mapPanel";panel.setAttribute("aria-label","Step inspector");
    body.append(toolbar,canvas,panel);
    const pick=(i,focus=false)=>{
      selected=i;
      for(const [k,b] of buttons.entries()) {
        b.setAttribute("aria-pressed",String(k===i));
        b.classList.toggle("feeds",nodes[i].inputs.some(t=>t.from===nodes[k].id));
      }
      buttons[i].scrollIntoView({block:"nearest",inline:"nearest"});
      note();remember();details(focus);
    };
    const buttons=nodes.map((n,i)=>{
      const b=action("","node-"+n.id,e=>pick(i,e.detail===0 || e.detail===2 || e.pointerType==="touch"),"map-node");
      b.ondblclick=()=>pick(i,true);
      b.onkeydown=e=>{
        if(e.isComposing || e.ctrlKey || e.altKey || e.metaKey || e.shiftKey)return;
        if(e.key==="Enter"){e.preventDefault();pick(i,true);return;}
        const j=({ArrowDown:i+1,ArrowRight:i+1,ArrowLeft:i-1,ArrowUp:i-1,Home:0,End:nodes.length-1})[e.key];
        if(j===undefined)return;
        e.preventDefault();buttons[Math.min(nodes.length-1,Math.max(0,j))].focus();
      };
      const warn=["failed","blocked","interrupted","Unconfirmed","Check records","incomplete","error","stopped"].includes(n.state);
      b.classList.toggle("attention",warn);
      b.classList.toggle("waiting",["Waiting","unknown"].includes(n.state));
      const badge=el("span",n.state,"map-state");
      b.append(badge,el("strong",n.name),el("span",value(n.metric),"map-count"),
        el("small",n.metrics.ms==null?"Time unavailable":n.metrics.ms+" ms","map-extra"));
      canvas.append(b);return b;
    });
    function layoutMap(center) {
      canvas.classList.toggle("vertical",vertical);
      canvas.classList.toggle("detailed",zoom>0);
      canvas.classList.toggle("fits",zoom===0 && nodes.length<=5);
      canvas.classList.toggle("ordered",!isReview);
      canvas.style.setProperty("--node",(156+zoom*48)+"px");
      layout.textContent=vertical?"Map":"List";
      layout.setAttribute("aria-pressed",String(vertical));
      minus.disabled=zoom===0;plus.disabled=zoom===3;
      if(center){buttons[selected].scrollIntoView({block:"nearest",inline:"center"});remember();}
    }
    function details(focus) {
      const node=nodes[selected];
      panel.replaceChildren();
      const name=el("h3",node.name);name.tabIndex=-1;name.id="mapStep";
      const heading=row(name,el("span",node.state,"map-state"),el("span","","spacer"));
      if(isReview && map.latest && node.ready && node.step<5 && !origin.dialog.open)
        heading.append(action("View in review","mapView",()=>{if(!ready())return note("Finish saving first.",true);close();inspect(node.step);},"quiet"));
      heading.classList.toggle("attention",buttons[selected].classList.contains("attention"));
      panel.append(heading);
      const tabs=row();tabs.classList.add("map-tabs");
      const detail=el("div");detail.id="mapInfo";
      const switchTo=(label,render)=>{
        note();
        for(const b of tabs.children)b.setAttribute("aria-pressed",String(b.textContent===label));
        detail.replaceChildren();render(detail,node,pick);
      };
      const tab=(label,id,render)=>tabs.append(action(label,id,()=>switchTo(label,render)));
      tab("Overview","mapOverview",overview);
      tab(isReview?"Inputs & outputs":"Results","mapIO",records);
      tab("Event log","mapEvents",events);
      tab("Settings","mapSettings",settings);
      if(isReview)tab("Ask locally","mapAsk",ask);
      panel.append(tabs,detail);switchTo("Overview",overview);
      if(focus){name.focus({preventScroll:true});name.scrollIntoView({block:"nearest"});}
    }
    layoutMap(false);
    pick(selected);
    if(saved.key===nodes[selected].id) {
      canvas.scrollLeft=Number(saved.pan)||0;canvas.scrollTop=Number(saved.top)||0;
    }
    let drag;
    canvas.onpointerdown=e=>{
      if(e.pointerType==="mouse" && e.button===0)drag={x:e.clientX,pan:canvas.scrollLeft};
    };
    canvas.onpointermove=e=>{
      if(!drag || !e.buttons || vertical)return;
      if(Math.abs(drag.x-e.clientX)>6) {
        canvas.setPointerCapture(e.pointerId);
        canvas.scrollLeft=drag.pan+drag.x-e.clientX;
      }
    };
    canvas.onpointercancel=canvas.onpointerup=canvas.onpointerleave=()=>{drag=null;};
    canvas.onscroll=remember;
    dialog.scrollTop=0;title.focus({preventScroll:true});
  }
  function overview(box,n) {
    box.append(el("p",n.summary));
    for(const warning of n.warnings||[])box.append(el("p",warning,"map-warning"));
    if(n.producer)box.append(action("Inspect producing attempt","mapProducer",()=>{
      remember();load(n.producer,n.step);
    }));
    const m=n.metrics;
    const facts=el("div",null,"map-facts");
    facts.append(fact("Result",n.metric),fact("Duration",m.ms==null?null:m.ms+" ms"),
      fact("Recorded calls",m.calls),fact("Recorded cost",m.usd==null?null:"$"+m.usd));
    box.append(facts);
    const fn=row(fact("Function",n.fun),fact("harnessr",map.engine));
    box.append(fn);
    if(n.fingerprint) {
      const key=el("details");key.append(el("summary",map.type==="patch"?"Selected tree":"Step version"),el("code",n.fingerprint));
      box.append(key);
    }
  }
  function records(box,n,pick) {
    if(n.inputs.length) {
      const bar=row(el("strong","From"));
      for(const input of n.inputs)bar.append(action(input.label+" · "+input.type,null,
        ()=>pick(map.nodes.findIndex(t=>t.id===input.from),true)));
      box.append(bar);
    }
    box.append(el("h4",n.output));
    const items=n.papers||n.records||[];
    if(!items.length)box.append(el("p",n.ready?"No matching records.":"No confirmed records for this attempt.","muted"));
    for(const item of items) {
      const card=row(el("strong",item.name),el("span",item.info));card.classList.add("map-record");
      if(goHunk)for(const id of item.hunks||[])card.append(action(
        item.hunks.length===1?"View change":"View "+id,null,()=>{
          const jump=goHunk;close();jump(item.file,[id]);
        }));
      box.append(card);
    }
  }
  function events(box,n) {
    if(map.type!=="reading") {
      box.append(el("p","Saved summary only. Raw logs are unavailable.","muted"));
      for(const r of n.records||[])box.append(row(el("strong",r.name),el("span",r.info)));
      return;
    }
    box.append(el("p","Only recorded operations and confirmed input references are shown. Messages and paths stay private.","muted"));
    if(!n.events?.length)return box.append(el("p","Event log unavailable for this step and attempt."));
    const names={ingest:"Read excerpt",segment:"Split into chunks",preflight:"Check inputs",
      "screen.decide":"Screen passage","extract.chunk":"Extract passage"};
    const sources=map.nodes[0].papers||[];
    const filter=select("Filter events",[["all","All inputs"],...Array.from(new Set(n.events.map(e=>e.source).filter(Boolean))).map(i=>[i,"Paper "+i])],"all","eventSource");
    const log=el("div");
    function render() {
      log.replaceChildren();
      for(const e of n.events) {
        if(filter.value!=="all" && String(e.source)!==filter.value)continue;
        const entry=el("details",null,"map-record");
        const input=sources.find(s=>s.index===e.source);
        const actionName=names[e.label]||e.label;
        entry.append(el("summary","#"+e.seq+" · "+actionName+" · "+e.event+(input?" · "+input.name:"")),
          row(fact("Operation",e.label),fact("Time (UTC)",e.time?.slice(11,-1)),fact("Calls so far",e.calls),
              fact("Outcome",e.ok==null?null:e.ok?"OK":"Failed")));
        if(names[e.label]) {
          entry.append(el("p",input?"Input · excerpt from "+input.name+" (paper "+input.index+")":"Input source unavailable."));
          const result=n.papers?.find(s=>s.index===e.source);
          if(result)entry.append(el("small","Step output · "+result.info));
        }
        log.append(entry);
      }
    }
    filter.onchange=render;
    box.append(filter,log);render();
  }
  function field(box,label,input) {
    const l=el("label",label,"run-field");l.append(input);box.append(l);
  }
  function submit(box,n,op,fields) {
    send(op,{attempt:map.attempt,version:map.version,state:map.state,step:n.step,...fields},result=>{
      if(result.answer)box.append(el("p",result.answer));
      if(!result.view)return;
      const view=result.view,preview=el("div",null,"map-preview");preview.id="mapPreview";
      preview.append(el("h4",result.revision?"Preview revision":"Preview settings"));
      for(const d of view.diff)preview.append(el("p",d.label+" · "+d.before+" → "+d.after));
      for(const r of view.rows||[])preview.append(row(el("strong",r.step),el("span",r.action)));
      preview.append(el("p",view.reason||view.impact),el("p",view.cost||"New linked run · Local only · No charges. The original review stays intact.","muted"));
      const controls=Array.from(box.children);
      const again=()=>{
        box.replaceChildren(...controls);
        box.querySelector("input,select")?.focus();
      };
      const save=action(result.revision?"Save revision":"Save settings","mapSave",()=>send("save",{token:result.token},r=>{
        if(r.applied){remember();load("current",n.step);return;}
        box.replaceChildren(el("p","Revision saved. Check the plan before starting the revised steps."),
          action("Open revision","mapOpenRevision",()=>{
            if(!ready())return note("Finish saving before opening the revision.",true);
            close();if($("utility").open)$("utility").close();open(r.saved);
          },"primary"));
      }),"primary");
      preview.append(row(save,action("Edit again","mapAgain",again)));
      box.replaceChildren(preview);save.focus();
    });
  }
  function settings(box,n) {
    for(const s of n.settings)box.append(fact(s.name,s.value));
    if(!map.editable || n.step===5)return box.append(el("p",map.type!=="reading"?"Saved checks are read only.":
      n.step===5?"Human review is required.":"Only the latest unstarted plan or a completed review can be revised.","muted"));
    const key=n.id,v=map.values;
    const control=n.step===1?select("Pause after each step",[["true","On"],["false","Off"]],String(v.pause),"mapPause"):
      select("Pause after this step",[["inherit","Inherit"],["pause","Pause"],["continue","Continue"]],v[key],"mapPause");
    field(box,n.step===1?"Pause after each step":"Pause after this step",control);
    let minimum;
    if(n.step===3 && map.uncoded) {
      minimum=Object.assign(el("input"),{id:"mapMinimum",type:"number",min:1,step:1,value:v.minimum});
      field(box,"Minimum matching words · uncoded papers",minimum);
    }
    box.append(action("Preview changes","mapPropose",()=>{
      const patch=n.step===1?{pause:control.value==="true"}:{[key]:control.value};
      if(minimum)patch.minimum=Number(minimum.value);
      submit(box,n,"preview",{patch});
    },"primary"));
  }
  function ask(box,n) {
    const input=Object.assign(el("input"),{id:"mapQuestion",maxLength:500,type:"text",value:"What happened here?"});
    const hint=n.step===3 && map.uncoded?"Require 3 matching words":n.step===1?"Pause after each step":"Pause after this step";
    field(box,"Ask about "+n.name,input);
    box.append(el("p","Local rules use the selected attempt. Questions are saved to this review."+
      (map.editable && n.step<5?" Try “"+hint+"”.":""),"muted"),
      action("Ask locally","mapSend",()=>submit(box,n,"ask",{question:input.value}),"primary"));
    input.focus();input.select();
  }
  $("inspectMap").onclick=()=>reading();
  function update(job) {
    if(!dialog.open || map?.type!=="reading" || !map.latest || job.id!==map.id || callback)return;
    if(job.attempt===map.attempt && job.state===map.state && job.settings.version===map.version && job.step===map.step)return;
    if($("mapOverview")?.getAttribute("aria-pressed")==="true"){
      remember();load("current",selected+1);
    } else note("The run changed. Refresh to inspect the latest records.");
  }
  return {reading,coding,patch,update};
};
