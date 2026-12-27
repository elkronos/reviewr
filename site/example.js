"use strict";
const $=id=>document.getElementById(id);
const all=query=>[...document.querySelectorAll(query)];
const on=(button,active)=>button.setAttribute("aria-pressed",String(active));
let section="evidence";
function select(name){
  section=name;
  for(const b of all("[data-section]")){
    const active=b.dataset.section===name;
    on(b,active);
    $(b.dataset.section).hidden=!active;
  }
  $("reader").hidden=name==="workflow";
  $("inspector").hidden=name!=="workflow";
  $("back").textContent=name==="edits"?"Back to edit":"Back to draft";
}
for(const b of all("[data-section]")) b.onclick=()=>select(b.dataset.section);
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
  incorrect:"The 73 extra entries support a finding about visits. Staff could count one person several times. Try the edit in example 02.",
  unsure:"Subtract 450 from 523. You get 73 extra entries per weekend. The staff had no count of distinct people."
};
function decide(key){
  for(const b of all("[data-verdict]")) on(b,b.dataset.verdict===key);
  $("answer").textContent=answers[key]||"";
}
for(const b of all("[data-verdict]")) b.onclick=()=>decide(b.dataset.verdict);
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
  decide(null);revise(null);inspect(2);select("evidence");page(2);
  focusOn(document.querySelector("[data-section=evidence]"));
};
