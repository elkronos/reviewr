// The source reader or manuscript stays mounted under this single dialog.
window.reviewrLibrary=options=>{
  "use strict";
  const {el,action,row,show,request,content,notice,current,ready,dialog,hold,release}=options;
  let data,selected,target,term,filter,back,reader,restore,selectCitation,find;
  const $=id=>document.getElementById(id);
  const labels={title:"Title",authors:"Authors",year:"Year",edition:"Edition",doi:"DOI"};
  const names={edit:"Correct metadata",group:"Group sources",split:"Separate sources",
    link:"Add evidence",unlink:"Remove link",undo:"Undo a change"};
  const source=i=>data.sources.find(s=>s.index===i);
  const statement=id=>data.targets.find(t=>t.id===id);
  const label=id=>id.replace("-"," ").replace(/^./,c=>c.toUpperCase());
  const pageLabel=l=>"p. "+l.spans.map(s=>s.page).join(", ");
  const bar=(...nodes)=>{const b=el("div",null,"bar lib-bar");b.append(...nodes);return b;};
  const hint=t=>el("p",t,"hint");
  dialog.addEventListener("close",()=>{
    if(dialog.open || !(selectCitation || find)) return;
    reader=selectCitation=find=null;
    content.replaceChildren();
    $("toolsBack").onclick=null;
  });
  function input(id,title,value="",limit=500,parent=content) {
    const box=el("div",null,"editor-field");
    const lab=el("label",title);
    lab.htmlFor=id;
    const control=el(limit>600?"textarea":"input");
    control.id=id;control.defaultValue=value;control.maxLength=limit;control.dataset.keep="";
    box.append(lab,control);parent.append(box);
    return control;
  }
  function select(id,title,choices,value) {
    const s=el("select");s.id=id;s.setAttribute("aria-label",title);
    for(const [k,v] of choices) s.add(new Option(v,k));
    if(value!=null) s.value=String(value);
    return s;
  }
  // Retain live form controls, selections and scroll while checking a preview.
  function capture() {
    const nodes=[...content.childNodes],title=$("toolsTitle").textContent;
    const goBack=$("toolsBack").onclick,scroll=dialog.scrollTop,focus=document.activeElement;
    const back=hold();
    return ()=>{
      back();
      show("library",title,goBack);
      content.append(...nodes);
      dialog.scrollTop=scroll;
      if(focus?.isConnected) focus.focus({preventScroll:true});
    };
  }
  function open(id=null) {
    target=id;selected=new Set();term="";filter="all";restore=null;
    show("library",id?"Linked evidence":"Source library");
    request("library");
  }
  function library(result) {
    if(result.project!==current()?.id) return;
    data=result;
    selected.clear();
    if(target) evidence();else queue();
    restore=null;
    if(result.message && (!statement(target)?.recheck || result.message.includes("pending")))
      notice(result.message);
  }
  function queue() {
    target=null;release();
    show("library","Source library");
    const find=el("input");find.type="search";find.id="librarySearch";
    find.placeholder="Search by title, author, file or DOI";find.value=term;
    find.setAttribute("aria-label",find.placeholder);
    const filters=select("libraryFilter","Show sources",[
      ["all","All sources"],["missing","Missing details"],["possible","Possible duplicates"],
      ["group","Grouped"],["changed","Missing or changed"],["recheck","Links to recheck"]],filter);
    const links=action("Linked evidence","libraryEvidence",()=>{target=data.targets[0].id;evidence();});
    links.disabled=!data.targets.length;
    const log=action("History & undo","libraryHistory",history);
    log.disabled=!data.history.length;
    const chosen=el("span","","hint");
    const edit=action("Review selection","libReview",()=>editSources([...selected].map(source)),"primary");
    const list=el("div");
    content.append(bar(links,log),bar(find,filters),bar(chosen,el("span","","spacer"),edit),list);
    function count(n) {
      edit.disabled=!selected.size;
      chosen.textContent=n+" of "+data.sources.length+" sources · "+selected.size+" selected";
    }
    function draw() {
      list.replaceChildren();term=find.value;filter=filters.value;
      const stale=data.links.filter(l=>!l.current || statement(l.target)?.recheck);
      const rows=data.sources.filter(s=>{
        const include=filter==="all" || (filter==="changed"&&!s.available) ||
          (filter==="recheck"&&stale.some(l=>l.source===s.index || statement(l.target)?.index===s.index)) ||
          (filter==="group"&&s.group) || (filter==="missing"&&s.missing.length) ||
          (filter==="possible"&&s.possible.length);
        return include && [s.file,...Object.values(s.fields)].join(" ").toLowerCase().includes(term.toLowerCase());
      });
      count(rows.length);
      for(const s of rows) {
        const details=[s.fields.title?s.file:"",s.fields.year];
        if(!s.available) details.push("Original missing or changed");
        if(s.possible.length) details.push("Compare with "+s.possible.map(i=>source(i).file).join(", "));
        if(s.group) details.push((s.group.kind==="duplicates"?"Duplicate group":"Editions")+" · "+
          (s.group.primary===s.index?"Preferred file":"Preferred file is "+source(s.group.primary).file));
        if(s.missing.length) details.push("Missing "+s.missing.join(", "));
        if(stale.some(l=>l.source===s.index)) details.push("Recheck linked evidence");
        const choose=el("input");choose.type="checkbox";choose.id="libPick"+s.index;
        choose.checked=selected.has(s.index);choose.disabled=!s.available;
        choose.setAttribute("aria-label","Select "+s.file);
        choose.onchange=()=>{if(choose.checked)selected.add(s.index);else selected.delete(s.index);count(rows.length);};
        const item=row(s.fields.title||s.file,details.filter(Boolean).join(" · "),"libSource"+s.index,
          ()=>s.available?editSources([s]):relink(s));
        list.append(bar(choose,item));
      }
      if(!rows.length) list.append(hint("No sources match this view."));
    }
    filters.onchange=draw;find.oninput=draw;draw();
  }
  function relink(s) {
    show("library","Restore original file",queue);
    restore=s;
    content.append(el("p",s.file,"tool-question"),hint("Choose the same file you originally imported. A different edition needs its own review. Any displaced copy stays in the project’s Displaced folder."),
      el("pre","SHA-256\n"+s.hash),action("Choose original file","libUpload",()=>$("originalFile").click()));
  }
  function libraryUpload(x) {
    if(!restore || !$("libUpload")) return;
    const index=restore.index;
    $("restoreChoice")?.remove();
    const box=bar(el("span",x.name),action("Check and restore","libRestore",()=>request("libraryRestore",index),"primary"));
    box.id="restoreChoice";content.append(box);
  }
  function reasonForm(build,text="Preview changes") {
    const reason=input("libReason","Reason for this change (private)","",1000);
    content.append(action(text,"libPreview",()=>{
      if(!ready())return notice("Wait for pending edits to save, then preview again.",true);
      if(!reason.value.trim()){reason.focus();return notice("Enter a reason first.",true);}
      const fields=build();if(!fields)return;
      back=capture();
      request("libraryPreview",null,{...fields,version:data.version,reason:reason.value});
    },"primary"));
  }
  function editSources(rows) {
    const single=rows.length===1,first=rows[0];
    show("library",single?first.file:"Review "+rows.length+" sources",queue);
    const kind=select("libKind","Relationship",[["edit","Only correct metadata"],["editions","Editions of one work"],
      ["duplicates","Duplicates of one work"]]);
    const primary=select("libPrimary","Preferred file",rows.map(s=>[s.index,"Prefer "+s.file]));
    if(single) {
      const orig=el("details",null,"record");
      orig.append(el("summary","Original import · "+first.file),
        el("p",Object.values(first.original).filter(Boolean).join(" · ")||"No embedded details"),
        el("pre","SHA-256\n"+first.hash));
      content.append(orig,bar(action("Read source","libRead",()=>read({source:first.index},1))));
      if(first.group) content.append(row(first.group.kind==="editions"?"Editions":"Duplicates",
        first.group.members.map(i=>source(i).file).join(", ")+" · Manage group","libGroup",()=>{
          const prev=capture();
          show("library","Separate sources",prev);
          content.append(hint("Keep each file and its own citation details. Remove the group from these sources."),
            el("p",first.group.members.map(i=>source(i).file).join(", ")));
          reasonForm(()=>({action:"split",remove:first.group.id}));
        }));
    } else {
      primary.hidden=true;kind.onchange=()=>{primary.hidden=kind.value==="edit";};
      content.append(bar(kind,primary),hint("Each file keeps its citations and decisions. Check a field to apply one value to every selected file. Leave it unchecked to keep each value."));
    }
    const fields=[];
    for(const [k,name] of Object.entries(labels)) {
      const values=[...new Set(rows.map(s=>s.fields[k]))];
      const parent=el("div",null,"lib-field"),toggle=el("input");
      toggle.type="checkbox";toggle.id="use-"+k;toggle.checked=single;
      toggle.setAttribute("aria-label","Change "+name+" for all selected files");
      if(!single) parent.append(toggle);
      const box=el("div");
      const field=input("lib-"+k,name+(values.length>1?" · Different values":""),values.length>1?"":values[0],
        {authors:1500,year:4,edition:200,doi:255}[k]||500,box);
      field.disabled=!single;
      toggle.onchange=()=>{field.disabled=!toggle.checked;if(toggle.checked)field.focus();};
      if(values.length>1) {
        const pick=select("libFrom-"+k,"Copy "+name+" from", [["","Choose an existing value or type above"],
          ...rows.map(s=>[s.index,s.file+" · "+(s.fields[k]||"Blank")])]);
        pick.onchange=()=>{if(pick.value){toggle.checked=true;field.disabled=false;field.value=source(+pick.value).fields[k];}};
        box.append(pick);
      }
      fields.push([k,field,toggle]);parent.append(box);content.append(parent);
    }
    reasonForm(()=>({action:kind.value==="edit"?"edit":"group",kind:kind.value,primary:+primary.value,
      indices:rows.map(s=>s.index),fields:Object.fromEntries(fields.filter(f=>f[2].checked).map(([k,f])=>[k,f.value]))}));
  }
  function history() {
    show("library","Library history",queue);
    if(data.undo) {
      const latest=data.history.find(x=>x.id===data.undo);
      content.append(action("Undo · "+names[latest.action],"libUndo",()=>{
        show("library","Undo "+names[latest.action].toLowerCase(),history);
        content.append(hint("Revision "+latest.revision+" · "+latest.sources.map(s=>s.file).join(", ")));
        reasonForm(()=>({action:"undo",undo:data.undo}),"Preview undo");
      }));
    }
    for(const e of data.history){
      const item=el("details",null,"record");
      item.append(el("summary",e.revision+" · "+names[e.action]+" · "+e.sources.map(s=>s.file).join(", ")),
        hint(new Date(e.updated_at).toLocaleString()),el("p",e.reason));
      changes(e,item);content.append(item);
    }
  }
  function changes(e,parent) {
    for(const c of e.changes) {
      const box=el("div",null,"tool-item");
      box.append(el("strong",source(c.index).file));
      for(const k of c.fields) box.append(el("p",labels[k]+" · "+(c.before[k]||"Blank")+" → "+(c.after[k]||"Blank")));
      parent.append(box);
    }
  }
  function libraryPreview({event:e,token}) {
    show("library","Preview · "+names[e.action],back);
    content.append(el("p",e.sources.map(s=>s.file).join(", "),"tool-question"));
    if(e.group)content.append(el("p",label(e.group.kind)+" · Preferred file is "+source(e.group.primary).file));
    if(e.link)content.append(el("p",pageLabel(e.link)+" · “"+e.link.quote+"”"),
      el("p",[e.link.field,e.link.value,e.link.unit].filter(Boolean).join(" ")));
    changes(e,content);
    const impact=e.impact;
    content.append(el("h3","What this affects"),
      el("p",impact.targets.map(label).join(", ")||"No linked claims or findings"),
      el("p",impact.paragraphs.length?"Manuscript paragraphs "+impact.paragraphs.join(", "):"No linked manuscript paragraphs"),
      hint("Saved manuscript version "+impact.writing_revision+". Original files, review history and writing stay intact. Changes to supporting passages require review."),
      el("p",e.reason,"stored-note"),
      bar(action("Save change","libSave",()=>request("librarySave",token),"primary"),action("Edit again","libAgain",back)));
  }
  function evidence() {
    release();
    show("library","Linked evidence",queue);
    const entry=statement(target);
    const pick=select("libTarget","Statement",data.targets.map(t=>[t.id,label(t.id)+" · "+source(t.index).file]),target);
    pick.onchange=()=>{target=pick.value;evidence();};
    content.append(bar(pick,action("Add evidence","libAdd",addLink,"primary")),
      el("p",entry.text,"tool-question"),hint("Original citation · "+source(entry.index).file+" · p. "+entry.page));
    if(entry.recheck) notice("Recheck this statement. The earlier decision stays in review history.",true);
    const links=data.links.filter(l=>l.target===target);
    if(!links.length) content.append(hint("Add a passage or a measured result from any source in this review."));
    for(const [i,l] of links.entries()) {
      const box=el("div",null,"record");
      const open=action("View "+l.kind,"libView"+i,()=>read(l,l.spans[0].page));
      open.disabled=!l.current;
      box.append(el("strong",source(l.source).file+" · "+pageLabel(l)),el("p","“"+l.quote+"”"));
      if(l.field) box.append(el("p",l.field+" · "+l.value+" "+l.unit,"lib-value"));
      if(!l.current) box.append(el("p","Source or passage changed. Restore the original to inspect this link.","problem"));
      box.append(bar(open,action("Remove","libRemove"+i,()=>{
        show("library","Remove link",evidence);
        content.append(el("p",l.quote),hint(source(l.source).file+" · "+pageLabel(l)));
        reasonForm(()=>({action:"unlink",remove:l.id}));
      },"quiet")));
      content.append(box);
    }
  }
  function addLink() {
    show("library","Add evidence",evidence);
    const entry=statement(target);
    const from=select("libFrom","Evidence source",data.sources.filter(s=>s.available).map(s=>[s.index,s.file]),entry.index);
    const kind=select("libType","Evidence type",[["passage","Passage"],["result","Result"]]);
    content.append(el("p",entry.text,"tool-question"),bar(from,kind,action("Read source","libRead",()=>read({source:+from.value},1))));
    const quote=input("libQuote","Wording in the source","",4000);
    const matches=el("div");matches.id="libMatches";
    // Only this form owns its search. Returning from the page inspector
    // retains the controls, while opening Add evidence starts from scratch.
    let search=null;
    const reset=()=>{matches.replaceChildren();search=null;};
    from.onchange=quote.oninput=reset;
    content.append(bar(action("Find wording","libFind",()=>{
      reset();search={source:+from.value,quote:quote.value};
      request("librarySearch",null,search);
    }),el("small","Matches use normalized page text.")),matches);
    const extraction=el("details");extraction.id="libExtract";
    extraction.append(el("summary","Extraction fields · optional"));
    const field=input("libField","Field name","",150,extraction);
    const value=input("libValue","Value","",500,extraction);
    const unit=input("libUnit","Unit (optional)","",80,extraction);
    content.append(extraction);
    kind.onchange=()=>{
      extraction.open=kind.value==="result";
      extraction.firstChild.textContent=extraction.open?"Extraction fields · name and value required":"Extraction fields · optional";
    };
    reasonForm(()=>{
      const choice=matches.querySelector("input:checked");
      if(!choice || search?.source!==+from.value || search.quote!==quote.value){
        notice("Find the wording and choose a match.",true);return;
      }
      return {action:"link",target,kind:kind.value,...search,occurrence:+choice.value,
        field:field.value,value:value.value,unit:unit.value};
    },"Preview link");
  }
  function libraryMatches({matches}) {
    const box=$("libMatches");
    if(!box) return;
    const source=+$("libFrom").value;
    box.append(hint(matches.length===1?"One match":"Choose one of "+matches.length+" matches."));
    for(const [i,m] of matches.entries()) {
      const radio=el("input");radio.type="radio";radio.name="libOccurrence";radio.id="libHit"+i;
      const choice=el("label",null,"lib-choice");
      choice.append(radio,el("span",pageLabel(m)+" · "+m.context));
      radio.value=String(i+1);
      radio.checked=matches.length===1;
      box.append(choice,action("Inspect match","libInspect"+i,()=>read({...m,source,occurrence:i+1},m.spans[0].page),"quiet"));
    }
  }
  function findPapers(index) {
    show("library","Find in papers",null);
    const query=el("input");query.type="search";query.id="paperQuery";
    query.placeholder="Word, phrase or number";query.maxLength=4000;
    query.setAttribute("aria-label",query.placeholder);
    const scope=select("paperScope","Search in",[[0,"All papers"],
      ...current().papers.map(p=>[p.index,p.name])],index);
    const results=el("div");results.id="paperHits";
    const clear=()=>{
      results.replaceChildren();
      find={results,query};reader=null;
    };
    const run=action("Search","paperSearch",()=>{
      clear();
      if(!query.value.trim()) {query.focus();return notice("Enter a word, phrase or number.",true);}
      request("libraryFind",null,{query:query.value,source:+scope.value});
    },"primary");
    query.onkeydown=e=>{
      if(e.key==="Enter" && !e.isComposing) {e.preventDefault();run.click();}
    };
    scope.onchange=query.oninput=()=>{clear();notice("");};
    content.append(bar(query,run),bar(scope),
      hint("Search the text on each page, including papers marked for manual review. Capitalization is ignored."),results);
    clear();query.focus();
  }
  function libraryFind(result) {
    if(result.project!==current()?.id || !find?.results.isConnected) return;
    const {results,query}=find;
    const {first,hits,token,more}=result;
    const advance=move=>{
      request("libraryFindMore",null,{move,token});
      notice("Searching papers · "+result.scanned+" of "+result.total+" complete");
    };
    if(!result.finished) return advance("scan");
    find.result=result;
    results.replaceChildren();
    dialog.scrollTop=0;
    const last=first+hits.length-1;
    const title=el("strong",!hits.length?"No matches in the text searched":
      (more?"Matches "+first+"–"+last:last===1?"1 match":last+" matches")+
      (first>1&&!more?" · Showing "+first+"–"+last:""));
    title.tabIndex=-1;
    results.append(title);
    if(result.warnings.length) {
      const details=el("details",null,"writing-warning");
      details.append(el("summary","Incomplete text in "+result.warnings.length+" "+
        (result.warnings.length===1?"paper":"papers")));
      for(const w of result.warnings) details.append(el("p",w.file+" · "+w.problem));
      results.append(details);
    }
    const pages=()=>{
      const b=bar();
      if(first>1) b.append(action("Previous results",null,()=>advance("previous"),"paper-previous"));
      if(more) b.append(action("More results",null,()=>advance("next"),"paper-more"));
      return b;
    };
    if(more || first>1) results.append(pages());
    for(const [i,hit] of hits.entries()) {
      const b=action(null,"paperHit"+i,()=>{
        b.focus({preventScroll:true});
        find.back=capture();
        reader=null;
        openHit(i);
      },"paper-hit");
      const snippet=el("span");
      snippet.append(hit.before,el("mark",hit.match),hit.after);
      b.append(el("small",hit.file+" · p. "+hit.page+" · Match "+(first+i)),snippet);
      results.append(b);
    }
    if(hits.length>3 && (more || first>1)) results.append(pages());
    title.focus({preventScroll:true});
    if(!hits.length) query.focus({preventScroll:true});
  }
  function openHit(i,page=find.result.hits[i].page,full=false) {
    request("libraryFindPage",null,{token:find.result.token,index:i+1,page,full});
  }
  function libraryHit({index,page}) {
    const i=index-1,hit=find.result.hits[i];
    const same=reader?.hit===i;
    reader={file:hit.file,hit:i,link:{spans:[{page:hit.page}]},text:same && reader.text,
      large:same && reader.large,returnTo:()=>{
        find.back();
        $("paperHit"+i).focus({preventScroll:true});
        $("paperHit"+i).scrollIntoView({block:"nearest"});
      }};
    libraryPage(page);
  }
  function compare(selection,select) {
    selectCitation=select;
    show("library","Compare passages",null);
    request("libraryCompare",null,selection);
  }
  function libraryCompare(result) {
    if(result.project!==current()?.id) return;
    const {view,text,token}=result;
    const grid=el("div",null,"compare-grid"),left=el("section"),right=el("section");
    left.append(el("small","Your text · ¶ "+result.position+" · v"+result.revision));
    if(view.selected) left.append(el("p",text,"compare-words"));
    else left.append(el("p","Linked at the cursor. Move this citation to a selection to check the wording."));
    if(view.recheck) left.append(el("p","The cited text changed. Check the selection.","writing-warning"));
    if(view.split) left.append(el("p","The numbers appear in separate passages. Check what each one measures.","writing-warning"));
    if(view.passages.some(p=>p.issues?.some(issue=>issue.type==="Causality")))
      left.append(el("p","Check whether the study design supports causal wording.","writing-warning"));
    left.append(action(view.selected?"Select in manuscript":"Go to cursor","compareSelect",()=>{
      dialog.close();selectCitation();
    }),hint("Read the surrounding text before deciding what the evidence supports."));
    for(const [i,p] of view.passages.entries()) {
      const box=el("section",null,"compare-passage");
      const kind={original:"Original",passage:"Passage",result:"Result"}[p.kind];
      box.append(el("small",kind+" · "+p.label+" · p. "+p.page));
      if(p.file!==p.label) box.append(el("small",p.file));
      if(!p.current) box.append(el("p","Source changed or missing. Restore the original to compare.","writing-warning"));
      else {
        box.append(el("p",p.quote,"compare-words"));
        if(p.checked) {
          if(p.found.length) box.append(el("p","Found here · "+p.found.join(", "),"lib-value"));
          if(p.missing.length) box.append(el("p","Absent here · "+p.missing.join(", "),"compare-missing"));
          for(const issue of p.issues) {
            if(["Number","Causality"].includes(issue.type)) continue;
            box.append(hint(issue.type==="Quote"?"Check the quotation against this passage.":
              issue.type==="Possible contradiction"?issue.message:issue.type+" · "+issue.message));
          }
        }
        const open=action("View page "+p.page,"comparePage"+i,()=>{
          open.focus({preventScroll:true});
          reader={returnTo:capture(),token,index:i+1,file:p.file,link:{spans:p.pages.map(page=>({page}))}};
          loadPage(p.page);
        });
        open.setAttribute("aria-label","View page "+p.page+" of "+p.file+" · "+kind);
        box.append(open);
      }
      right.append(box);
    }
    grid.append(left,right);
    content.append(grid);
  }
  function read(l,page) {
    const collecting=!!$("libQuote") && !l.spans;
    reader={returnTo:capture(),link:l,large:false,text:collecting,collecting};
    loadPage(page);
  }
  function loadPage(page,full=false) {
    if(reader.hit!=null) return openHit(reader.hit,page,full);
    if(reader.token) return request("libraryComparePage",null,{token:reader.token,index:reader.index,page});
    const l=reader.link;
    request("libraryPage",null,{page,source:l.source,link:l.id,occurrence:l.occurrence});
  }
  function libraryPage(p) {
    const l=reader.link;
    const file=reader.file || source(p.source).file;
    show("library",file,reader.returnTo);
    if(reader.hit!=null) {
      const i=reader.hit,{hits,first,more}=find.result;
      const prev=action("‹","hitPrev",()=>openHit(i-1));
      const next=action("›","hitNext",()=>openHit(i+1));
      prev.setAttribute("aria-label","Previous match");
      next.setAttribute("aria-label","Next match");
      prev.disabled=i===0;next.disabled=i===hits.length-1;
      const position="Match "+(first+i)+(more?"":" of "+(first+hits.length-1));
      const matches=bar(prev,el("strong",position),next);
      matches.classList.add("hit-nav");
      content.append(matches);
      if((prev.disabled && first>1) || (next.disabled && more))
        content.append(hint("Return to results for more matches."));
    }
    if(p.ambiguous) content.append(hint("The wording repeats on this page. Check each occurrence. No match was selected."));
    // Keep the number in sync with the visible page until the new page arrives.
    function go(page) {
      number.value=p.page;
      if(!Number.isInteger(page) || page<1 || page>p.total) {
        notice("Enter a page number from 1 to "+p.total+".",true);
        number.focus();return;
      }
      if(page!==p.page) loadPage(page);
      else notice("");
    }
    const previous=action("‹","libPrev",()=>go(p.page-1));
    const next=action("›","libNext",()=>go(p.page+1));
    previous.disabled=p.page<=1;next.disabled=p.page>=p.total;
    previous.setAttribute("aria-label","Previous page");next.setAttribute("aria-label","Next page");
    const number=el("input",null,"page-number");number.id="libNumber";number.type="number";
    number.min=1;number.max=p.total;number.value=p.page;number.setAttribute("aria-label","Page");
    number.onkeydown=e=>{if(e.key==="Enter")go(number.valueAsNumber);};
    content.append(bar(previous,number,el("span","of "+p.total),action("Go","libGo",()=>go(number.valueAsNumber)),next));
    if(l.spans && (reader.hit==null || p.page!==l.spans[0].page)) {
      const jumps=bar(el("small",reader.hit==null?"Passage":"Return to match"));
      for(const span of l.spans) {
        const jump=action("p. "+span.page,"libJump"+span.page,()=>go(span.page));
        jump.disabled=p.page===span.page;jumps.append(jump);
      }
      content.append(jumps);
    }
    if(p.excerpt) content.append(bar(hint("Showing part of this long page."),
      action("Show full page","paperFull",()=>loadPage(p.page,true))));
    const page=el("div",null,"page");page.id="libText";
    if(p.span) {
      // R offsets count code points. JS strings use UTF-16 code units.
      let start=0;
      for(let i=0;i<p.span.from;i++) start+=p.text.codePointAt(start)>65535?2:1;
      page.append(document.createTextNode(p.text.slice(0,start)),el("mark",p.span.text),
        document.createTextNode(p.text.slice(start+p.span.text.length)));
    } else page.textContent=p.text||"No extracted text on this page.";
    const viewport=el("div",null,"lib-viewport");
    viewport.tabIndex=0;
    if(p.image) {
      const art=el("div",null,"page-art"),img=el("img");
      img.alt=file+" · Page "+p.page;
      img.src="data:image/png;base64,"+p.image.png;
      art.append(img);
      for(const b of p.image.boxes) {
        const hit=el("span",null,"pdf-hit");
        Object.assign(hit.style,{left:b.x*100+"%",top:b.y*100+"%",width:b.w*100+"%",height:b.h*100+"%"});
        art.append(hit);
      }
      if(p.span) content.append(hint(p.image.boxes.length?"Highlighted on the page and in text.":"Exact range marked in text. PDF placement is uncertain."));
      const toggle=action("","libMode",()=>{reader.text=!reader.text;display();});
      const zoom=action("","libZoom",()=>{reader.large=!reader.large;display();});
      function display(){
        art.hidden=reader.text;page.hidden=!reader.text;zoom.hidden=reader.text;
        toggle.textContent=reader.text?"Show PDF":"Show text";
        art.classList.toggle("large",reader.large);zoom.textContent=reader.large?"Fit page":"Zoom in";
      }
      if(p.span&&!p.image.boxes.length)reader.text=true;
      display();content.append(bar(toggle,zoom));viewport.append(art);
    }
    viewport.append(page);content.append(viewport);
    const mark=viewport.querySelector(".pdf-hit")||viewport.querySelector("mark");
    if(mark)requestAnimationFrame(()=>{
      const hit=page.hidden?mark:page.querySelector("mark");
      if(hit)viewport.scrollTop+=hit.getBoundingClientRect().top-viewport.getBoundingClientRect().top-viewport.clientHeight/3;
    });
    const done=bar(action(reader.hit==null?"Return":"Return to results","libReturn",reader.returnTo));
    if(reader.collecting) {
      const use=action("Use selected wording","libUse",()=>{
        const selected=window.getSelection();
        if(page.hidden || !selected?.rangeCount || !page.contains(selected.anchorNode) ||
           !page.contains(selected.focusNode) || !selected.toString().trim())
          return notice("Select wording in the text view first.",true);
        const text=selected.toString();
        if(Array.from(text).length>4000) return notice("Choose a shorter passage.",true);
        reader.returnTo();
        $("libQuote").value=text;
        $("libQuote").dispatchEvent(new Event("input"));
        $("libFind").click();
      });
      use.onmousedown=e=>e.preventDefault();
      done.prepend(use);
    }
    content.append(done);
  }
  return {open,compare,findPapers,views:{library,libraryFind,libraryHit,libraryCompare,libraryPreview,libraryMatches,libraryPage,libraryUpload}};
};
