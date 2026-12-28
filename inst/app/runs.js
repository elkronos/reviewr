// The browser edits a proposal. Only the server chooses which outputs match.
window.reviewrRuns = options=>{
  "use strict";
  const {el,action,show,request,content,notice,ready,open,dialog,runMap}=options;
  const steps=["Plan","Gather","Screen","Extract","Draft"];
  const short=id=>id.slice(0,7);
  const refresh=()=>request("runs");
  const group=(...nodes)=>{const g=el("div",null,"run-actions");g.append(...nodes);return g;};
  function field(box,title,input,id) {
    const label=el("label",title,"run-field");
    input.id=id;
    label.append(input);box.append(label);
    return input;
  }
  function select(options,value) {
    const input=el("select");
    for (const [val,text] of options) input.add(new Option(text,val));
    input.value=value;
    return input;
  }
  function input(type,value) {
    const box=el("input");box.type=type;
    if (type==="checkbox") box.checked=value;
    else box.value=value;
    return box;
  }
  function go(id) {
    if (!ready()) return notice("Finish saving before switching reviews.",true);
    dialog.close();open(id);
  }
  function identify(run) {
    return short(run.id)+" · "+new Date(run.created).toLocaleString()+" · "+run.state;
  }
  let back=refresh;
  function runs(data) {
    show("runs","Workflow runs");
    const {run,others,editable,templates}=data;
    content.append(el("strong",run.question),el("p","This run · "+identify(run),"muted"));
    if (run.reason) content.append(el("p",run.reason));
    const complete=run.state==="complete";
    const actions=group();
    if (complete) actions.append(action("Revise workflow","reviseRun",()=>edit(data),"primary"));
    else content.append(el("p","Complete this run to revise or compare it."));
    actions.append(action("Inspect run","runInspector",()=>runMap.reading()));
    const parent=others.find(r=>r.id===run.parent);
    if (parent) actions.append(action("Return to parent","returnParent",()=>go(parent.id)));
    content.append(actions);
    if (others.length) {
      content.append(el("h3","Related runs"),el("p","Open an earlier run to return to its settings and work. Each run keeps its own decisions and writing.","muted"));
      for (const r of others) {
        const item=el("article",null,"tool-item");
        item.append(el("strong",r.question),el("small",(r.id===run.parent?"Parent · ":r.parent===run.id?"Revision · ":"")+identify(r)));
        const buttons=group(action("Open run","open-"+r.id,()=>go(r.id)));
        if (complete && r.state==="complete")
          buttons.append(action("Compare","compare-"+r.id,()=>request("compareRuns",r.id),"compare-run"));
        item.append(buttons);content.append(item);
      }
    }
    const section=el("details",null,"run-section");
    section.append(el("summary","Workflow templates"),el("p","Save the step order and settings only. Papers, questions, costs and reviews stay in this project."));
    if (data.unavailable) section.append(el("p","Unreadable or incompatible templates skipped · "+data.unavailable));
    section.open=!!data.saved || !!data.applied || (editable && !!templates.length);
    const name=field(section,"Template name",input("text",""),"templateName");
    name.maxLength=80;
    section.append(action("Save as template","saveTemplate",()=>request("saveTemplate",null,{version:run.version,name:name.value})));
    if (templates.length && (editable || complete)) {
      const pick=field(section,"Saved templates",select(templates.map(t=>[t.id,t.name+" · "+new Date(t.created).toLocaleString()]),templates[0].id),"runTemplate");
      section.append(action(complete?"Revise with template":"Preview settings","loadTemplate",()=>{
        if (complete) edit(data,templates.find(t=>t.id===pick.value).values);
        else {back=refresh;request("previewTemplate",pick.value,{version:run.version});}
      }));
    }
    content.append(section);
    if (data.saved) notice("Saved template “"+data.saved+"”.");
    if (data.applied) notice("Template settings saved. Start when ready.");
  }
  function edit(data,initial=data.run.values,prior=null) {
    show("revise","Revise workflow",refresh);
    const run=data.run;
    content.append(el("p","A new run keeps the original intact. To add new papers, start a new review."));
    const question=field(content,"Review question",el("textarea"),"runQuestion");
    question.defaultValue=run.question;
    question.value=prior?.question??run.question;
    question.dataset.keep="";
    question.maxLength=600;question.rows=3;
    const files=el("details",null,"run-section"),summary=el("summary");
    files.append(summary);content.append(files);
    const checks=data.papers.map(p=>{
      const box=input("checkbox",!prior || prior.indices.includes(p.index));
      const label=el("label",null,"check");
      label.append(box,document.createTextNode(p.name+(p.coded?" · coded":"")));
      files.append(label);
      return box;
    });
    const min=field(content,"Minimum matching words · uncoded papers only",input("number",initial.minimum),"runMinimum");
    min.min=1;min.step=1;
    const options=el("details",null,"run-section");options.append(el("summary","Pauses and restart point"));
    const pause=field(options,"Pause after each step",select([["false","Off"],["true","On"]],String(initial.pause)),"runPause");
    const choices={};
    for (const label of steps.slice(1,4)) {
      const key=label.toLowerCase();
      choices[key]=field(options,label+" · Pause after this step",select([["inherit","Inherit"],["pause","Pause"],["continue","Continue"]],initial[key]),"run"+label);
    }
    const restart=field(options,"Start at",select([["Auto","First step that needs to run"],...steps.slice(1).map(s=>[s,s])],prior?.restart||"Auto"),"runRestart");
    content.append(options);
    const chosen=()=>data.papers.filter((_,i)=>checks[i].checked);
    const preview=action("Preview revision","previewRun",()=>{
      const values={pause:pause.value==="true",minimum:min.disabled?1:Number(min.value)};
      for (const [k,box] of Object.entries(choices)) values[k]=box.value;
      const proposal={question:question.value,indices:chosen().map(p=>p.index),restart:restart.value,values};
      back=()=>edit(data,values,proposal);
      request("previewRun",null,{edit:proposal,version:run.version});
    },"primary");
    function update() {
      const include=chosen();
      summary.textContent="Papers · "+include.length+" of "+data.papers.length;
      min.disabled=!include.some(p=>!p.coded);
      preview.disabled=!include.length;
    }
    for (const check of checks) check.onchange=update;
    update();content.append(preview);
  }
  function runPreview({view,revision,token}) {
    show("previewRun",revision?"Preview revision":"Preview template",back);
    if (revision) {
      content.append(el("strong",view.question));
      if (view.previous!==view.question) content.append(el("p","Previously · "+view.previous));
      for (const file of view.removed) content.append(el("p","Remove · "+file));
    }
    for (const d of view.diff) content.append(el("p",d.label+" · "+d.before+" → "+d.after));
    if (revision) {
      const list=el("div",null,"run-steps");
      for (const row of view.rows) {
        const item=el("div",null,row.action==="Reuse"?"reuse":"");
        item.append(el("strong",row.step),el("small",row.action));list.append(item);
      }
      const b=view.budget;
      content.append(list,el("p",view.reason),el("p","Citation corrections carry over. Notes, verdicts and writing stay with the original."),
        el("p","Local only · No charges. "+(b?"Shared simulation · "+b.remaining+"¢ remaining, "+b.spent+"¢ spent, "+b.held+"¢ held.":
          "The shared simulation is unavailable because the original review is missing."),"muted"));
    } else content.append(el("p",view.impact),el("p",view.cost));
    content.append(group(action(revision?"Save revision":"Save settings","saveRun",()=>request("saveRun",token),"primary"),
      action("Edit again","editAgain",back)));
    // A new question stays in this preview until it is saved.
    if(revision && view.previous!==view.question) document.getElementById("saveRun").dataset.unsaved="";
  }
  function runSaved({id}) {
    show("runSaved","Revision saved",refresh);
    content.append(el("p","Open this revision to check the plan and run the revised steps. The original is unchanged."),
      group(action("Open revision","openRevision",()=>go(id),"primary"),action("Stay here","stayHere",()=>dialog.close())));
  }
  function runComparison({before:a,after:b,rows,thread,settings,asked}) {
    show("comparison","Compare runs",refresh);
    const pair=(left,right)=>{
      const item=el("div",null,"run-pair");
      item.append(el("span",left||"Not included"),el("span",right||"Not included"));content.append(item);
    };
    const describe=r=>r.question+" · "+short(r.id)+" · Minimum "+r.values.minimum;
    pair("Selected · "+describe(a),"Current · "+describe(b));
    for (let i=0;i<steps.length;i++) {
      const text=r=>steps[i]+" · "+r.metrics[i]+(i && i+1<r.first?" · reused":"");
      pair(text(a),text(b));
    }
    for (const s of settings) content.append(el("p",s.label+" · "+s.before+" → "+s.after));
    content.append(el("h3","Evidence by paper"));
    for (const r of rows) {
      const box=el("details",null,"run-section");
      box.append(el("summary",r.name+" · "+r.change),el("p","Selected · "+(r.before||"Not included")),el("p","Current · "+(r.after||"Not included")));
      box.open=r.change!=="Same";content.append(box);
    }
    content.append(action("Open selected run","openCompared",()=>go(a.id)),el("h3","Step discussion"));
    const pick=field(content,"Ask what changed",select(steps.map(s=>[s,s]),"Screen"),"compareStep");
    content.append(action("Ask locally","discussRuns",()=>request("discussRuns",a.id,
      {version:b.version,peerVersion:a.version,step:pick.value})));
    for (const entry of thread) {
      const item=el("article",null,"tool-item");
      item.append(el("small",short(entry.run)+" · "+entry.label),el("strong",entry.question),el("p",entry.answer));
      content.append(item);
      if (asked && entry.id===asked) {
        item.tabIndex=-1;
        item.focus();
        item.scrollIntoView({block:"nearest"});
      }
    }
  }
  return {runs,runPreview,runSaved,runComparison};
};
