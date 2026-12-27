// Permission rehearsal. The server owns the mock client, credential and quote.
// Only selected ranges and the preview ID go back to the local Shiny process.
window.reviewrProvider=options=>{
  "use strict";
  const {el,action,show,request,content,notice,current,ready,amount,money,field}=options;
  const dashboard=()=>request("practice");
  const limits=()=>request("allowance");
  const bar=(...nodes)=>{const b=el("div",null,"bar practice-bar");b.append(...nodes);return b;};
  const hint=text=>el("p",text,"hint");
  const call=(text,id,op,primary=false)=>action(text,id,()=>request(op),primary?"primary":"");
  const revoke=()=>call("Revoke test access","practiceRevoke","practiceRevoke");
  const task={review:"Review",chat:"Chat"};
  const scenarios={success:"Normal reply",failure:"Failure with a receipt",timeout:"Lost reply",price:"Price change"};
  function pick(id,label,values) {
    const s=el("select");s.id=id;s.setAttribute("aria-label",label);
    for(const [k,v] of Object.entries(values))s.add(new Option(v,k));
    return s;
  }
  function heading(title,back=dashboard) {
    show("practice",title,back);
    content.append(el("p","Offline rehearsal · Actual spend $0.00","tag"));
  }
  function practice(data) {
    if(data.project!==current()?.id)return;
    heading("Provider rehearsal",limits);
    const {budget,hold,result,connected}=data;
    const messages={denied:"Denied. Nothing ran and no funds were reserved.",
      revoked:"Test access revoked. No pending approvals remain in this session.",
      complete:"Scripted reply received. Recorded "+money(result?.cost||0)+" in test costs.",
      failed:"This attempt failed. Its cost is recorded. A retry requires new approval.",
      reconciled:"Reconciled once. No request was resent.",timeout:"Reply lost. The maximum stays on hold."};
    if(result) notice(messages[result.state],["failed","timeout"].includes(result.state));
    const m=el("div",null,"money-row");
    for(const [name,cents] of [["Limit",budget.cap],["Used",budget.spent],["Held",budget.held],["Left",budget.remaining]]){
      const item=el("span");item.append(el("small",name),el("strong",money(cents)));m.append(item);
    }
    content.append(m);
    if(hold) {
      content.append(el("h3","Resolve a held cost"),
        el("p",task[hold.purpose]+" · Attempt "+hold.attempt+" · Held "+money(hold.amount)),
        hint("Request "+hold.request+". All new requests in this review and its linked runs are paused."));
      let cost;
      if(hold.receipt!=null) content.append(el("p","The local script reports a final cost of "+money(hold.receipt)+"."));
      else {
        content.append(hint("No receipt was saved. Keep the hold until you know the final simulated cost."));
        cost=field(content,"practiceCost","Confirmed simulated cost in USD");
      }
      content.append(action("Record confirmed cost","practiceResolve",()=>{
        const cents=cost?amount(cost):hold.receipt;
        if(cents!=null)request("practiceResolve",hold.request,{cents});
      },"primary"));
    } else if (budget.pending.length || budget.remaining<4) {
      content.append(hint(budget.pending.length?"Resolve the earlier test reservation in Spending limits.":
        "Set a test limit with at least $0.04 left for chat or $0.08 for review."),
        action("Spending limits","practiceLimits",limits));
    } else if (!connected) {
      content.append(el("h3","Try a request without sending anything"),
        el("p","A local script stands in for a provider. Choose the text, check the maximum cost and approve or deny one attempt."),
        hint("A temporary test credential stays on this computer for up to ten minutes. No key is needed. Closing this browser session ends access."),
        call("Start test session","practiceBegin","practiceBegin",true));
    } else {
      content.append(hint("Test session active · Local scripts only. Nothing can change your writing, reviews or files."));
      if(data.retry)content.append(call("Preview retry","practiceRetry","practiceRetry",true));
      content.append(bar(call("Choose text","practiceSelect","practiceSelect",!data.retry),revoke()));
    }
    if(connected && (budget.blocked || budget.remaining<4))content.append(bar(revoke()));
    if(data.records.length) {
      const log=el("details",null,"record");
      log.append(el("summary","Recent scripted requests"));
      for(const r of data.records)log.append(el("p",task[r.purpose]+" · Attempt "+r.attempt+" · "+
        r.state+" · "+(r.cost==null?money(r.amount)+" held":money(r.cost)+" used")),
        hint(new Date(r.created).toLocaleString()+" · "+r.request));
      content.append(log);
    }
  }
  function practiceSelect(data) {
    heading("Choose text");
    const purpose=pick("practicePurpose","Type of request",task);
    const scenario=pick("practiceScenario","Scripted outcome",scenarios);
    const cost=hint("");
    function price() {
      const p=data.prices[purpose.value];
      cost.textContent="Usual test cost "+money(p.usual)+" · Maximum "+money(p.maximum)+" per attempt";
    }
    purpose.onchange=price;price();
    content.append(bar(purpose,scenario),cost);
    const ceiling=field(content,"practiceCeiling","Run limit including retries in USD","0.20");
    ceiling.inputMode="decimal";
    content.append(el("h3","Include in this request"),
      hint("Only checked passages are included. Select a shorter range if needed. File names, PDF files, notes and previous messages stay out."));
    const choices=el("div",null,"practice-choices"),items=[];
    for(const [i,r] of data.rows.entries()) {
      const wrap=el("div",null,"practice-item"),label=el("label",null,"check");
      const box=el("input");box.type="checkbox";box.id="practicePick"+i;
      label.append(box,el("span",r.label+(r.masked?" · Redacted":"")));
      const body=el("div");body.hidden=true;
      const excerpt=el("textarea");excerpt.value=r.text;excerpt.readOnly=true;
      excerpt.id="practiceText"+i;excerpt.setAttribute("aria-label","Text for "+r.label);
      const pick={key:r.key,version:r.version,from:0,to:Array.from(r.text).length};
      const status=el("small","Entire excerpt");
      const use=action("Use selection","practiceRange"+i,()=>{
        const a=excerpt.selectionStart,b=excerpt.selectionEnd;
        if(a===b)return notice("Highlight some text in the excerpt first.",true);
        pick.from=Array.from(r.text.slice(0,a)).length;pick.to=Array.from(r.text.slice(0,b)).length;
        status.textContent=(pick.to-pick.from)+" characters selected";
        notice("");
      });
      use.onmousedown=e=>e.preventDefault();
      body.append(excerpt,bar(use,action("Use all",null,()=>{
        pick.from=0;pick.to=Array.from(r.text).length;status.textContent="Entire excerpt";
      },"quiet"),status));
      box.onchange=()=>{body.hidden=!box.checked;};
      wrap.append(label,body);choices.append(wrap);items.push({box,pick});
    }
    content.append(choices,hint("Common credential patterns and email addresses are masked. Check the exact preview for other sensitive wording."));
    content.append(bar(action("Preview request","practicePreview",()=>{
      if(!ready())return notice("Wait for pending changes to save first.",true);
      const cents=amount(ceiling);if(cents==null)return;
      const selected=items.filter(x=>x.box.checked).map(x=>x.pick);
      if(!selected.length)return notice("Choose at least one excerpt.",true);
      request("practicePreview",null,{purpose:purpose.value,scenario:scenario.value,ceiling:cents,selected});
    },"primary"),revoke()));
  }
  function practicePreview(data) {
    const original=content.querySelector("#practicePurpose")?[...content.childNodes]:null;
    heading("Approve one test request");
    const {price,selection,attempt}=data;
    content.append(el("p",task[data.purpose]+" · Attempt "+attempt+" · "+scenarios[data.scenario],"tool-question"),
      el("p",price.destination+" · "+price.model),
      el("p","Maximum "+money(price.maximum)+" · Run limit "+money(data.ceiling)+" · Used this run "+money(data.spent)),
      hint("Shared balance "+money(data.budget.remaining)+". This attempt reserves the maximum. A lost reply puts new work on hold."),
      el("h3","What the script will see"));
    const raw=el("details",null,"practice-raw");
    raw.append(el("summary","Exact request messages"));
    const {excerpts}=JSON.parse(selection.messages[1].content);
    excerpts.forEach((excerpt,i)=>{
      const box=el("div",null,"practice-excerpt");
      box.append(el("small",selection.labels[i]),el("p",excerpt.text));
      content.append(box);
    });
    for(const m of selection.messages) {
      const pre=el("pre",m.content,"practice-payload");
      raw.append(el("small",m.role==="system"?"Instruction":"Selected data"),pre);
    }
    content.append(raw);
    content.append(hint("Approval expires within "+data.validSeconds+" seconds. One local mock call only. No external connection or changes to the review."));
    const decide=consent=>{
      approve.disabled=deny.disabled=true;
      request("practiceDecide",data.request,{consent});
    };
    const approve=action("Approve test","practiceApprove",()=>decide(true),"primary");
    const deny=action("Deny","practiceDeny",()=>decide(false));
    const actions=bar(approve,deny);
    if(original)actions.append(action("Edit selection","practiceEdit",()=>{
      Shiny.setInputValue("closeRehearsal",true,{priority:"event"});
      show("practice","Choose text",dashboard);
      content.append(...original);
      document.getElementById("practiceScenario").focus();
    }));
    actions.append(revoke());
    content.append(actions);
  }
  return {practice,practiceSelect,practicePreview};
};
