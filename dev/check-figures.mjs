// Start with one cited sentence whose last figure is not in its evidence.
import assert from "node:assert/strict";

export async function checkFigures({js,click,until,resize,screenshot}) {
  const marks='[...document.querySelectorAll(".figure-mark")].map(m=>[m.textContent,m.classList[1]])';
  await until('document.querySelector(".figure-mark.absent")');
  assert.deepEqual(await js(marks),[["999","absent"]]);
  assert.equal(await js('document.querySelector(".figure-note").textContent'),"999 · not found as written in the linked evidence");
  assert.equal(await js('document.querySelector(".figure-layer").getAttribute("aria-hidden")'),"true");
  // The underline sits under the right word only if both texts wrap alike.
  const wrong=await js('(()=>{const t=document.querySelector(".manuscript-input"),l=document.querySelector(".figure-layer"),f=t.parentElement,bad=[];'+
    'const saved=[t.value,l.innerHTML];t.value=l.textContent="Weekend visits at Harbor rose from 450 to 999 while Maple stayed at 320 per week. ".repeat(30);'+
    'for(let w=280;w<640;w+=7.3){f.style.width=w+"px";window.dispatchEvent(new Event("resize"));if(t.scrollHeight!==l.scrollHeight)bad.push(w);}'+
    'f.style.width="";[t.value,l.innerHTML]=saved;window.dispatchEvent(new Event("resize"));return bad;})()');
  assert.deepEqual(wrong,[]);
  await screenshot("figure-marks");
  await click(".figure-note");
  await until('!document.getElementById("companion").hidden');
  assert.equal(await js('(()=>{const t=document.querySelector(".manuscript-input");return t.value.slice(t.selectionStart,t.selectionEnd);})()'),"999");
  await click("#backToDraft");
  await until('document.getElementById("companion").hidden');
  await resize(360,570);
  // The layer keeps its old width until the page handles a resize. It must not
  // widen the page in between, however slow the computer is.
  assert.deepEqual(await js('(()=>{const l=document.querySelector(".figure-layer"),was=l.style.width,d=document.documentElement;'+
    'l.style.width="1100px";const over=d.scrollWidth-d.clientWidth;l.style.width=was;return [over,l.getBoundingClientRect().width>0];})()'),[0,true]);
  assert.equal(await js('document.querySelector(".figure-note").getBoundingClientRect().right<=innerWidth'),true);
  await resize(1200);
  // The clean copy starts with the list of open items. Leave without one.
  await click("#writeCheck");await click("#writeClean");
  await until('document.querySelector("#writeCleanConfirm")');
  const open=await js('[...document.querySelectorAll(".clean-list li")].map(x=>x.textContent)');
  // The citation is already verified, so only the figure is still open.
  assert.deepEqual(open,["¶ 1 · 999 · not found as written in the linked evidence"]);
  await click("#writeClose");
  // A check that fails must say so, not look like a clean draft. Leaving Write
  // and returning asks again without saving another version.
  const again=async()=>{await click("#readEvidence");await click("#writeManuscript");await until('document.querySelector(".manuscript-input")');};
  await js('(()=>{const real=Shiny.setInputValue;window.figuresAsked=null;window.figuresReal=real;'+
    'Shiny.setInputValue=function(n,v,o){if(n==="figures"){window.figuresAsked=v;return;}return real.call(Shiny,n,v,o);};'+
    '})()');
  await again();
  await until('window.figuresAsked');
  await js('Shiny.shinyapp.dispatchMessage(JSON.stringify({custom:{figures:{...window.figuresAsked,failed:true}}}))');
  await until('document.getElementById("figureState").hidden===false');
  assert.match(await js('document.getElementById("figureState").textContent'),/could not be checked/);
  assert.equal(await js('document.querySelector(".figure-mark")'),null);
  await js('Shiny.setInputValue=window.figuresReal');
  await again();
  await until('document.querySelector(".figure-mark.absent") && document.getElementById("figureState").hidden');
  await until('document.querySelector("#writingState").textContent.startsWith("Saved locally")');
  console.log("PASS  figure marks, matching line breaks, source link, phone width, a failed check and the clean copy list");
}
