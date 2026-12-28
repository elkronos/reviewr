// Secondary actions share the project tools dialog. They never open a new tab.
window.reviewrControls = options => {
  "use strict";
  const {el,action,row,show,request,content,notice,current,ready}=options;
  const names={title:"Title",authors:"Authors",year:"Publication year",edition:"Edition or version",doi:"DOI"};
  const lengths={title:500,authors:1500,year:4,edition:200,doi:255};
  let editing;
  function field(parent,id,labelText,value="",limit=500) {
    const box=el("div",null,"editor-field");
    const label=el("label",labelText);
    label.htmlFor=id;
    const input=el(id==="ref-reason"?"textarea":"input");
    input.value=value;
    input.id=id;
    input.maxLength=limit;
    box.append(label,input);
    parent.append(box);
    return input;
  }
  function references(data) {
    show("references","Source details");
    if (data.changed) notice("Updated the reference for "+data.changed+".");
    content.append(el("p","Choose a source to review its citation. The original file is preserved.","muted"));
    for (const source of data.rows) {
      const info=!source.available?"Source missing or changed":
        source.revision?source.file+" · Revision "+source.revision:"Original import";
      content.append(row(source.label,info,"edit-"+source.index,()=>request("reference",source.index)));
    }
  }
  function reference(data,draft) {
    show("reference","Edit source details",()=>request("references"));
    content.append(el("p",data.file+" · "+(data.revision?"Revision "+data.revision:"Original import"),"tool-question"));
    if (!data.available) {
      notice("This version is unavailable. Restore the original source before making corrections.",true);
      return;
    }
    editing=data;
    const form=el("form",null,"ref-form");
    const fields={};
    for (const key in names) {
      fields[key]=field(form,"ref-"+key,names[key],(draft?.fields||data.fields)[key],lengths[key]);
    }
    fields.year.inputMode="numeric";
    const reason=field(form,"ref-reason","Reason for correction",draft?.reason||"",1000);
    // Compare with the saved reference, also after returning from a preview.
    for(const key in names) {fields[key].defaultValue=data.fields[key];fields[key].value=(draft?.fields||data.fields)[key];}
    for(const input of [...Object.values(fields),reason]) input.dataset.keep="";
    reason.rows=2;
    const next=action("Preview changes","preview",null,"primary");
    next.type="submit";
    form.onsubmit=e=>{
      e.preventDefault();
      const values=Object.fromEntries(Object.keys(names).map(k=>[k,fields[k].value]));
      request("preview",data.index,{revision:data.revision,fields:values,reason:reason.value});
    };
    form.append(next);
    content.append(form);
    const provenance=el("details",null,"provenance");
    provenance.append(el("summary","Original details and correction history"));
    for (const h of [...data.history,{revision:0,fields:data.original}]) {
      const v=h.revision?"Revision "+h.revision+" · "+new Date(h.updated_at).toLocaleString():"Original PDF fields or blank import";
      provenance.append(el("strong",v),el("p",Object.values(h.fields).filter(Boolean).join(" · ") || "No embedded citation details."));
      if (h.reason) provenance.append(el("small",h.reason));
      if (h.revision!==data.revision) provenance.append(action("Use these values",null,()=>{
        for (const k in fields) fields[k].value=h.fields[k];
        reason.value="";
        reason.focus();
      }));
    }
    content.append(provenance);
  }
  function preview(data) {
    const p=data.proposal;
    show("preview","Check this correction",()=>reference(editing,p));
    content.append(el("p",p.file,"tool-question"));
    for (const key of p.changes) {
      const change=el("div",null,"field-change");
      change.append(el("strong",names[key]),el("span",p.before[key] || "Blank","old-value"),
        el("span","→"),el("span",p.fields[key] || "Blank","new-value"));
      content.append(change);
    }
    content.append(el("p","Reason · "+p.reason,"muted"));
    const count=p.affected.length;
    content.append(el("strong",count===1?"One linked passage":count+" linked passages"));
    for(const link of p.affected) content.append(el("p","Page "+link.page+" · “"+link.quote+"”","impact"));
    content.append(el("p","This updates the reference and future exports. Screening used the source text, so the evidence and your judgments stay unchanged.","hint"),
      action("Save correction","correct",()=>request("correct",data.token),"primary"));
    // The typed values stay in this preview until they are saved.
    document.getElementById("correct").dataset.unsaved="";
  }
  function exportOptions() {
    show("exportOptions","Export evidence");
    const label=el("label",null,"check"), notes=el("input");
    notes.type="checkbox";notes.id="includeNotes";
    label.append(notes,document.createTextNode("Include saved review notes and correction reasons"));
    content.append(el("p",current().question,"tool-question"),
      el("p","Includes passages, page links, decisions, unresolved items, citation fields and attempts. Library changes add extraction values, aliases and history."),
      label,el("p","Original files, unfinished notes, chat and raw logs stay out. The export contains source names and quoted text. Keep it private.","hint"),
      action("Create local export","makeExport",()=>{
        if (!ready()) return notice("Wait for pending saves before exporting.",true);
        request("export",null,{notes:notes.checked});
      },"primary"));
  }
  function exported(meta) {
    show("exported","Export ready",exportOptions);
    const count=meta.counts;
    content.append(el("p",count.evidence+" review targets · "+count.history+" saved revisions · "+count.unresolved+" unresolved items"),
      el("p","Format v"+meta.schema_version+(count.links==null?"":" · "+count.links+" evidence links"),"hint"),
      el("p",meta.notes_included?"Saved notes included":"Notes omitted","tag"),
      el("p","The files and their checksums are in your projects folder."),
      el("pre","Exports/"+meta.id),
      action("Download ZIP","downloadZip",()=>document.getElementById("exportDownload").click(),"primary"));
  }
  function money(cents) {return "$"+(cents/100).toFixed(2);}
  function amount(input) {
    const val=input.value.trim();
    if (!/^\d{1,7}(?:\.\d{1,2})?$/.test(val)) {
      notice("Use an amount in dollars, such as 0.50.",true);
      input.focus();
      return null;
    }
    return Math.round(Number(val)*100);
  }
  function allowance(data) {
    show("allowance","Spending limits");
    content.append(el("p","Offline only · Actual spend $0.00","tag"),
      el("p","Review and chat use local scripts. Live providers are disabled. No credentials or documents are sent."),
      el("h3","Try a budget simulation"),
      el("p","These test amounts are saved in this project. They cannot authorize a payment.","hint"));
    const metrics=el("div",null,"money-row");
    for(const [name,cost] of [["Limit",data.cap],["Used",data.spent],["Held",data.held],["Left",data.remaining]]) {
      const item=el("span");
      item.append(el("small",name),el("strong",money(cost)));
      metrics.append(item);
    }
    content.append(metrics);
    const pending=data.pending[0];
    const bar=el("div",null,"money-actions");
    if (data.practice) {
      notice("A scripted request is on hold. Check the receipt before continuing.");
    } else if (pending) {
      notice("New requests are on hold until this cost is known.");
      content.append(el("p","Reserved "+money(pending.amount)+" for "+pending.purpose+". Record the final simulated cost, including zero for a canceled request."));
      const cost=field(bar,"finalCost","Final cost in USD");
      cost.inputMode="decimal";
      bar.append(action("Record cost","settle",()=>{
        const cents=amount(cost);
        if(cents!=null) request("settle",pending.request,{cents});
      },"primary"));
      content.append(bar);
    } else {
      if(data.spent>data.cap) notice("Recorded use exceeds the simulated limit. Further requests are blocked.",true);
      const cap=field(bar,"budgetCap","Project limit in USD",(data.cap/100).toFixed(2));
      cap.inputMode="decimal";
      bar.append(action("Set test limit","setCap",()=>{
        const cents=amount(cap);
        if(cents!=null) request("cap",null,{cents,revision:data.revision});
      }));
      content.append(bar);
      if(data.remaining>0) {
        const reserve=el("div",null,"money-actions");
        const estimate=field(reserve,"estimate","Maximum cost in USD");
        estimate.inputMode="decimal";
        const purpose=el("select");purpose.id="purpose";purpose.setAttribute("aria-label","Simulate a request for");
        purpose.append(new Option("Review","review"),new Option("Chat","chat"));
        reserve.append(purpose,action("Reserve","reserve",()=>{
          const cents=amount(estimate);
          if (cents!=null) request("reserve",data.nextId,{purpose:purpose.value,cents,revision:data.revision});
        },"primary"));
        content.append(reserve);
      }
    }
    if (current()?.state==="complete" || data.practice)
      content.append(row(data.practice?"Resolve held request":"Provider rehearsal",
        "Select text, review permissions and simulate a reply or timeout.","practice",()=>request("practice")));
    if (data.recent.length) {
      const log=el("details",null,"provenance");
      log.append(el("summary","Recent simulations"));
      for (const r of data.recent) log.append(el("p",r.purpose+" · reserved "+money(r.amount)+" · "+
        (r.cost==null?"awaiting final cost":"recorded "+money(r.cost))));
      content.append(log);
    }
  }
  function menu(job) {
    if (job.state==="complete") {
      content.append(row("Source details","Correct a title, author, year, edition or DOI.","references",()=>request("references")),
        row("Export evidence","Create a local copy for analysis or an assistant.","exportEvidence",exportOptions));
    }
  }
  function limits() {
    content.append(row("Spending limits","Offline only · Simulate a shared review and chat budget.","allowance",()=>request("allowance")));
  }
  const practice=window.reviewrProvider({...options,field,money,amount});
  return {menu,limits,views:{reference,references,preview,exported,allowance,...practice}};
};
