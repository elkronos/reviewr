// The server owns the pinned version, excerpts and preview. Dismissal
// invalidates a pending response without moving the underlying workspace.
window.reviewrContext=options=>{
  "use strict";
  const {el,button,current,queue}=options;
  const $=id=>document.getElementById(id);
  const modal=$("contextDialog"), body=$("contextBody"), title=$("contextTitle");
  const drafts=new Map(), stages=["Workflow","Gather","Screen","Extract"];
  const action=(text,id,fn,cls="")=>Object.assign(button(text,fn,cls),{id});
  const bar=(...children)=>{const row=el("div",null,"bar");row.append(...children);return row;};
  let seq=0, pending;
  function message(text="") {
    $("contextStatus").hidden=!text;
    $("contextStatus").textContent=text;
  }
  function dismiss() {
    pending=null;
    body.inert=false;
    modal.close();
    body.replaceChildren();
  }
  $("contextClose").onclick=dismiss;
  modal.oncancel=e=>{e.preventDefault();dismiss();};
  function show(label) {
    title.textContent=label;
    message();
    body.replaceChildren();
    if(!modal.open) modal.showModal();
    title.focus();
    modal.scrollTop=0;
  }
  function send(op,values,done) {
    if(pending) return;
    message();
    const request=++seq, project=current().id;
    pending={request,project,done};
    body.inert=true;
    Shiny.setInputValue("contextAction",{op,request,project,...values},{priority:"event"});
  }
  Shiny.addCustomMessageHandler("contextReply",({project,request,data})=>{
    if(pending?.request!==request || pending.project!==project) return;
    const {done}=pending;
    pending=null;
    body.inert=false;
    if(project!==current()?.id) return dismiss();
    if(data.error) return message(data.error);
    done(data);
  });
  function diff(p) {
    const rows=el("div",null,"change-list");
    for(const row of p.diff) {
      const label=stages.slice(1).includes(row.label)?row.label+" · Pause after this step":
        row.key==="minimum"?"Screen · "+row.label:row.label;
      rows.append(bar(el("strong",label),el("span",row.before+" → "+row.after)));
    }
    return rows;
  }
  function preview(offer,back) {
    const p=offer.proposal;
    show("Preview changes");
    body.append(el("small","Settings revision "+p.revision+" · "+(offer.method==="form"?"Form":"Local suggestion")),
      diff(p),el("p",p.impact),el("strong","Pause after · "+p.pauses),
      el("p",p.cost,"muted"),
      bar(action("Save settings","saveSettings",()=>send("commit",{token:offer.token},dismiss),"primary"),
        action("Back","previewBack",back,"quiet")));
  }
  function select(label,id,entries,selected) {
    const input=el("select");
    input.id=id;
    for(const [value,text] of entries) input.add(new Option(text,value));
    input.value=selected;
    const row=el("label",label);
    row.append(input);
    return row;
  }
  function settings(scope=1,unsaved) {
    show("Workflow settings");
    send("settings",{},info=>{
      const v=info.editable && unsaved?.version===info.version?
        {...info.values,...unsaved.patch}:info.values;
      const fields=el("div");
      const which=select("Show settings for","settingsScope",stages.map((s,i)=>[i+1,s]),scope);
      body.append(which,fields);
      function draw(){
        fields.replaceChildren();
        message();
        const step=Number($("settingsScope").value),key=stages[step-1].toLowerCase();
        const group=el("fieldset");
        group.disabled=!info.editable;
        if(step===1) {
          group.append(select("Pause after each step","defaultPause",[["off","Off"],["on","On"]],v.pause?"on":"off"));
        } else {
          group.append(el("legend","Step settings"),select("Pause after this step","stepPause",
            [["inherit","Inherit ("+(v.pause?"pause":"continue")+")"],["pause","Pause"],["continue","Continue"]],v[key]));
          if(step===3){
            const minimum=el("label","Minimum matching words");
            minimum.append(Object.assign(el("input"),{type:"number",min:1,step:1,required:true,
              id:"minimumWords",value:v.minimum,disabled:!info.uncoded}));
            group.append(minimum,el("small",info.uncoded?
              "Uncoded papers only. Count shared question words per sentence.":
              "All papers are coded. Screen checks the supplied page and wording."));
          }
        }
        const pauses=stages.slice(1).filter(s=>info.effective[s.toLowerCase()]);
        fields.append(group,el("p","Saved pauses · "+(pauses.join(", ")||"None")));
        const actions=bar();
        if(info.editable) actions.append(action("Preview changes","previewSettings",()=>{
          const patch=step===1?{pause:$("defaultPause").value==="on"}:{[key]:$("stepPause").value};
          if(step===3 && info.uncoded){
            if(!$("minimumWords").reportValidity()) return;
            patch.minimum=$("minimumWords").valueAsNumber;
          }
          send("preview",{version:info.version,patch},offer=>preview(offer,()=>settings(step,{patch,version:info.version})));
        },"primary"));
        else fields.append(el("p","Read only. This run’s settings are fixed."));
        actions.append(action("Ask about this step","askStep",()=>askStep(step),"quiet"));
        fields.append(actions);
      }
      $("settingsScope").onchange=draw;
      draw();
      body.append(el("p","Models, spending and external access are locked.","muted"));
      if(info.history?.length){
        const history=el("details");
        history.append(el("summary","Saved revisions ("+info.revision+")"));
        for(const row of info.history.slice().reverse())
          history.append(el("small","Revision "+row.revision+" · You · "+row.method),diff(row));
        body.append(history);
      }
    });
  }
  $("workflowSettings").onclick=()=>settings();
  function quick(pause) {
    show("Preview changes");
    send("preview",{version:current().settings.version,patch:{pause}},offer=>preview(offer,()=>settings(1,{patch:{pause},version:offer.proposal.version})));
  }
  function prompts(c) {
    if(c.type==="paragraph") return ["Check the figures","Suggest concise wording","Sketch an outline"];
    const choices=["How does this step work?"];
    if(!c.editable) return choices;
    if(c.step===1) choices.push(c.values.pause?"Continue after each step":"Pause after each step");
    if(c.step===3 && c.uncoded) choices.push(c.values.minimum===2?"Require 1 matching word":"Require 2 matching words");
    if(c.step>=2 && c.step<=4) {
      const value=c.values[stages[c.step-1].toLowerCase()];
      if(value!=="pause") choices.push("Pause after this step");
      if(value!=="continue") choices.push("Continue after this step");
      if(value!=="inherit") choices.push("Use workflow default");
    }
    return choices;
  }
  function ask(target) {
    const paragraph=target.type==="paragraph";
    show(paragraph?"Ask about this paragraph":"Ask about this step");
    send("pin",target,pin=>{
      const c=pin.context;
      const key=JSON.stringify([pin.project,c.type,c.block||c.step,c.revision,c.version,c.attempt,c.state,c.done]);
      const matches=t=>t.context?.type===c.type && (paragraph?t.context.block===c.block:t.context.step===c.step);
      const isCurrent=t=>matches(t) && t.context.revision===c.revision && (paragraph ||
        (t.context.version===c.version && t.context.attempt===c.attempt &&
         t.context.state===c.state && t.context.done===c.done));
      const lastSent=pin.entries.slice().reverse().find(isCurrent);
      const draft=drafts.get(key)||{question:"",include:(lastSent?.context.links??c.links).map(l=>l.id)};
      const remember=()=>drafts.set(key,draft);
      const source=el("details");
      source.append(el("summary",c.label+" · "+(paragraph?"Document v":"Settings v")+c.revision),
        el("p",paragraph?c.text:c.summary,"context-text"));
      body.append(source);
      if(c.links.length) {
        const links=el("details");
        const label=el("summary");
        const refresh=()=>{label.textContent="Include excerpts ("+draft.include.length+" of "+c.links.length+")";};
        refresh();
        links.append(label);
        for(const l of c.links) {
          const check=Object.assign(el("input"),{type:"checkbox",checked:draft.include.includes(l.id)});
          check.onchange=()=>{
            draft.include=check.checked?[...draft.include,l.id]:draft.include.filter(id=>id!==l.id);
            remember();refresh();
          };
          const row=el("label",null,"check");
          row.append(check,el("span",l.target+" · p. "+l.page+" · "+l.quote));
          links.append(row);
        }
        body.append(links);
      }
      const input=Object.assign(el("textarea"),{id:"localQuestion",rows:2,value:draft.question});
      input.setAttribute("aria-label","Your question");
      input.placeholder="Choose a prompt or type a question";
      input.oninput=()=>{draft.question=input.value;remember();};
      const history=el("details"), reply=el("div");
      reply.id="localReply";
      reply.setAttribute("aria-live","polite");
      function result(turn,latest) {
        const out=el("div",null,"local-answer");
        out.append(el("strong",turn.question),el("p",turn.answer,"context-text"));
        if(paragraph) {
          const used=el("details");
          used.append(el("summary","Saved context · "+turn.context.links.length+(turn.context.links.length===1?" excerpt":" excerpts")),
            el("p",turn.context.text,"context-text"));
          for(const l of turn.context.links)
            used.append(el("p",l.target+" · p. "+l.page+" · "+l.quote));
          out.append(used);
        }
        if(turn.proposal) out.append(diff(turn.proposal));
        if(turn.edits?.length) {
          for(const edit of turn.edits) out.append(bar(el("del",edit.before),el("ins",edit.after)));
          if(isCurrent(turn)) out.append(action("Send to Review changes",latest?"queueWording":"queue-"+turn.id,()=>{
            dismiss();queue(turn.id);
          },"primary"));
        }
        return out;
      }
      function display(entries) {
        const same=entries.filter(matches);
        const last=same.pop();
        const recent=last && isCurrent(last);
        reply.replaceChildren();
        if(recent) reply.append(result(last,true));
        else if(last) same.push(last);
        history.hidden=!same.length;
        history.id="priorQuestions";
        history.replaceChildren(el("summary","Earlier questions ("+same.length+")"));
        for(const t of same.reverse()) history.append(el("small",t.label+" · v"+t.context.revision),result(t,false));
      }
      const examples=bar(...prompts(c).map(q=>button(q,()=>{input.value=q;input.oninput();input.focus();},"quiet")));
      examples.classList.add("examples");
      body.append(el("p","Local rules only. The question and selected context are saved here. Review notes stay private.","muted"),
        examples,input,bar(action("Ask","askSend",()=>{
          send("ask",{token:pin.token,question:input.value,include:draft.include},data=>{
            input.value="";input.oninput();
            if(data.offer) return preview(data.offer,()=>ask(target));
            display(data.entries);
            reply.scrollIntoView({block:"nearest"});
          });
        },"primary")),reply,history);
      display(pin.entries);
      input.focus({preventScroll:true});
    });
  }
  function askStep(step) {ask({type:"step",step});}
  return {quick,askStep,askParagraph:(block,revision)=>ask({type:"paragraph",block,revision})};
};
