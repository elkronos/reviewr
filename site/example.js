"use strict";
const $=id=>document.getElementById(id);
const all=query=>[...document.querySelectorAll(query)];
const on=(button,active)=>button.setAttribute("aria-pressed",String(active));
const tabs=all("[data-section]");
let section="evidence";
function select(name,update=true){
  const tab=tabs.find(b=>b.dataset.section===name);
  if(!tab)return;
  section=name;
  for(const b of tabs)on(b,b===tab);
  const visible=tab.getAttribute("aria-controls").split(" ");
  for(const part of all(".workbench > *"))part.hidden=!visible.includes(part.id);
  $("back").textContent=name==="edits"?"Back to edit":"Back to draft";
  // Keep one shareable address per example without adding a history entry per click.
  if(update)history.replaceState(null,"","#"+name);
}
for(const b of tabs)b.onclick=()=>select(b.dataset.section);
function followLink(){
  const name=location.hash.slice(1);
  if(!tabs.some(b=>b.dataset.section===name))return;
  select(name,false);
  $("example").scrollIntoView({block:"start"});
}
window.addEventListener("hashchange",followLink);
window.addEventListener("load",followLink);
function page(n){
  $("page1").hidden=n!==1;
  $("page2").hidden=n!==2;
  $("previous").disabled=n===1;
  $("next").disabled=n===2;
  $("page").textContent=n+" of 2";
  $("original").href="Harbor.pdf#page="+n;
}
$("previous").onclick=()=>{page(1);$("next").focus();};
$("next").onclick=()=>{page(2);$("previous").focus();};
function focusOn(node){
  node.focus({preventScroll:true});
  node.scrollIntoView({block:"center"});
}
for(const b of all("[data-cite]")) b.onclick=()=>{page(2);focusOn($("reader"));};
$("back").onclick=()=>focusOn($(section).querySelector("[data-cite]"));
const answers={
  verified:"Check the last two sentences on page 2. Staff counted entrances. One person could account for several entries.",
  incorrect:"The 73 extra entries support a finding about visits. Staff could count one person several times. Compare the proposed edit with the report.",
  unsure:"Subtract 450 from 523. You get 73 extra entries per weekend. The staff had no count of distinct people."
};
function decide(key){
  for(const b of all("[data-verdict]")) on(b,b.dataset.verdict===key);
  $("answer").textContent=answers[key]||"";
  $("toEdit").hidden=!key;
}
for(const b of all("[data-verdict]")) b.onclick=()=>decide(b.dataset.verdict);
$("toEdit").onclick=()=>{select("edits");page(2);focusOn($("edits").querySelector("[data-cite]"));};
function revise(value){
  $("revision").querySelector("del").hidden=value==="accept";
  $("revision").querySelector("ins").hidden=value==="reject";
  $("accept").hidden=$("reject").hidden=!!value;
  $("undo").hidden=!value;
  $("decision").textContent=value==="accept"?"You kept the correction.":value==="reject"?"You kept the original sentence.":"";
}
for(const id of ["accept","reject","undo"]) $(id).onclick=()=>{
  revise(id==="undo"?null:id);
  $(id==="undo"?"accept":"undo").focus();
};
const steps=[
  "The reviewer asked how weekend visits changed at Harbor and Maple after staff extended weekend hours.",
  "The reviewer chose Harbor.pdf, Maple.txt and Orchard.txt. Each passage keeps its page number.",
  $("stepText").textContent,
  "On page 2, Harbor staff reported 450 entries before the change and 523 after it. Maple staff reported 320 visits per week in both six-week periods.",
  "The reviewer wrote a claim about unique visitors at Harbor. Compare that claim with the counting method before you accept it."
];
function inspect(i){
  const nodes=all("[data-step]");
  nodes.forEach((b,n)=>on(b,n===i));
  $("stepName").textContent=nodes[i].firstChild.textContent.trim();
  $("stepText").textContent=steps[i];
}
for(const b of all("[data-step]")) b.onclick=()=>inspect(Number(b.dataset.step));
$("return").onclick=()=>{select("evidence");page(2);$("back").click();};
$("reset").onclick=()=>{
  decide(null);revise(null);inspect(2);page(2);
  resetPatch();resetRecord();
  focusOn(tabs.find(b=>b.dataset.section===section));
};

// These are the two cases from inst/fixtures/checks.json and the proposed
// changes from patch_example(). No code, files or user input run in this demo.
const patch=[
  {file:$("fileA"),result:$("testA"),before:1,after:2,expected:2},
  {file:$("fileB"),result:$("testB"),before:3,after:5,expected:3}
];
const selection=()=>patch.map(row=>row.file.checked?"1":"0").join("");
let checkedSelection=null;
function invalidate(){
  checkedSelection=null;
  const count=patch.filter(row=>row.file.checked).length;
  $("checkPatch").disabled=count===0;
  $("approvePatch").disabled=true;
  $("selectedFiles").textContent=count+(count===1?" file":" files")+" selected";
  $("testSummary").textContent="Before the patch";
  for(const row of patch)row.result.textContent="Unchecked";
  $("patchAdvice").textContent=count?"Check the selection to compare it with the original code.":"Select at least one file to check.";
}
function resetPatch(){
  $("patchFiles").disabled=false;
  for(const row of patch)row.file.checked=true;
  $("chooseAgain").textContent="Change selection";
  invalidate();
  $("patchAdvice").textContent="Check both files first. Compare which test passes before and after the change.";
}
for(const row of patch)row.file.onchange=invalidate;
$("checkPatch").onclick=()=>{
  const selected=selection();
  if(selected==="00")return;
  let passed=0;
  for(const row of patch){
    const value=row.file.checked?row.after:row.before;
    const ok=value===row.expected;
    if(ok)passed++;
    const outcome=document.createElement("span");
    outcome.className=ok?"pass":"fail";
    outcome.textContent=value+(ok?" · Pass":" · Fail");
    row.result.replaceChildren(outcome);
  }
  const success=passed===patch.length;
  checkedSelection=success?selected:null;
  $("testSummary").textContent=passed+" of 2 tests passed";
  $("patchAdvice").textContent=success?
    "R/a.R fixes f(1). Keeping the original R/b.R preserves the passing test for g(4).":
    passed===1?"The patch fixes f(1) but breaks g(4). Clear R/b.R and check again.":
      "R/b.R breaks g(4) and leaves f(1) unfixed. Select only R/a.R and check again.";
  $("approvePatch").disabled=!success;
  focusOn($("tests"));
};
$("approvePatch").onclick=()=>{
  if(checkedSelection!==selection())return invalidate();
  $("patchFiles").disabled=true;
  $("approvePatch").disabled=$("checkPatch").disabled=true;
  $("testSummary").textContent="Sample patch approved";
  $("patchAdvice").textContent="You approved only R/a.R. In the local app you could now download the checked patch.";
  $("chooseAgain").textContent="Try again";
  $("chooseAgain").focus({preventScroll:true});
};
$("chooseAgain").onclick=()=>{
  if($("patchFiles").disabled)resetPatch();
  const failed=patch.find(row=>row.result.querySelector(".fail"));
  focusOn(failed?.file||$("fileA"));
};

// A preview freezes the proposed values. Only Save updates the two citations.
// Keep visitor-entered strings as text and discard them on reset or reload.
const fields=[
  {input:$("recordTitle"),source:$("sourceTitle"),label:"Title"},
  {input:$("recordAuthor"),source:$("sourceAuthor"),label:"Author or organization"}
];
$("sourceLine").textContent=$("sourceAuthor").textContent+" · "+$("sourceTitle").textContent;
const imported=fields.map(field=>field.input.defaultValue);
const reference=([title,author])=>author+" · "+title+" · p. 2";
let proposal=null;
function renderRecord(stage){
  const editing=stage==="edit",saved=stage==="saved";
  $("record").hidden=!editing;
  $("preview").hidden=editing;
  $("saveRecord").hidden=$("editAgain").hidden=saved;
  $("viewClaim").hidden=$("undoRecord").hidden=!saved;
  $("recordHeading").textContent=editing?"Correct the source details":saved?"Source details saved":"Preview changes";
  $("refLabel").textContent=editing?"Imported reference":saved?"Saved reference":"Proposed reference";
  $("reference").textContent=reference(editing?imported:proposal.values);
  $("impact").textContent=saved?"The claim and the manuscript now use the corrected reference. Your verdict and the PDF are unchanged.":
    "The claim and the manuscript will use this reference. The PDF and your decisions stay the same.";
  for(const p of all(".saved-reference")){
    p.hidden=!saved;
    p.textContent=saved?$("reference").textContent:"";
  }
}
function resetRecord(){
  $("record").reset();
  $("recordMessage").textContent="";
  $("changeReason").textContent="";
  $("fieldChanges").replaceChildren();
  proposal=null;
  renderRecord("edit");
}
$("copyRecord").onclick=()=>{
  for(const field of fields)field.input.value=field.source.textContent;
  $("recordMessage").textContent="Copied both fields from page 1. Preview the reference before saving.";
};
$("record").oninput=()=>{$("recordMessage").textContent="";};
$("record").onsubmit=e=>{
  e.preventDefault();
  const inputs=[...fields.map(field=>field.input),$("recordReason")];
  const empty=inputs.find(input=>!input.value.trim());
  if(empty){
    $("recordMessage").textContent="Enter a title, author or organization, and a reason.";
    return empty.focus();
  }
  const values=fields.map(field=>field.input.value.trim());
  if(values.every((value,i)=>value===imported[i])){
    $("recordMessage").textContent="Change a field or use the details from page 1 first.";
    return fields[0].input.focus();
  }
  proposal={values,reason:$("recordReason").value.trim()};
  $("fieldChanges").replaceChildren();
  fields.forEach((field,i)=>{
    if(values[i]===imported[i])return;
    const label=document.createElement("dt"),pair=document.createElement("dd");
    const old=document.createElement("del"),next=document.createElement("ins");
    label.textContent=field.label;
    old.textContent=imported[i];
    next.textContent=values[i];
    pair.append(old," → ",next);
    $("fieldChanges").append(label,pair);
  });
  $("changeReason").textContent=proposal.reason;
  renderRecord("preview");
  focusOn($("recordHeading"));
};
$("editAgain").onclick=()=>{
  renderRecord("edit");
  $("recordMessage").textContent="";
  focusOn(fields[0].input);
};
$("saveRecord").onclick=()=>{
  renderRecord("saved");
  focusOn($("recordHeading"));
};
$("undoRecord").onclick=()=>{
  resetRecord();
  $("recordMessage").textContent="Restored the imported record and both original citations.";
  focusOn($("recordHeading"));
};
$("viewClaim").onclick=()=>{select("evidence");page(2);focusOn($("evidence").querySelector("[data-cite]"));};
resetRecord();
resetPatch();
