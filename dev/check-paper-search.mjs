import assert from "node:assert/strict";

export async function checkPaperSearch({js,click,until,typeIn,choose,screenshot,resize,closeVisible}) {
  const marked=()=>js('document.querySelector("#libText mark")?.textContent');
  const find=async term=>{
    await typeIn("#paperQuery",term);await click("#paperSearch");
    await until('document.querySelector("#paperHits strong")');
  };
  await click("#findPapers");
  assert.equal(await js("document.activeElement.id"),"paperQuery");
  await find("  WEEKEND    Visits  ");
  assert.deepEqual(await js('[...document.querySelectorAll(".paper-hit mark")].map(b=>b.textContent)'),["weekend visits","Weekend visits"]);
  await screenshot("find-papers");
  await click("#paperHit0");
  await until('document.querySelector("#libText mark") && document.querySelector("#toolsContent .pdf-hit")');
  assert.equal(await marked(),"weekend visits");
  assert.equal(await js('document.getElementById("libNumber").value'),"2");
  await click("#libPrev");await until('document.getElementById("libNumber").value==="1"');
  assert.equal(await marked(),undefined);
  await click("#libJump2");await until('document.querySelector("#libText mark")');
  await click("#hitNext");await until('document.querySelector("#libText mark")?.textContent==="Weekend visits"');
  assert.equal(await js('document.getElementById("toolsTitle").textContent'),"Maple.txt");
  await click("#hitPrev");await until('document.querySelector("#libText mark")?.textContent==="weekend visits"');
  await click("#libReturn");
  assert.equal(await js("document.activeElement.id"),"paperHit0");
  await find("quiet desks");
  assert.match(await js('document.getElementById("paperHit0").innerText'),/Orchard/);
  await choose("paperScope","1");
  assert.equal(await js('document.querySelectorAll(".paper-hit").length'),0);
  await find("quiet desks");
  assert.match(await js('document.querySelector("#paperHits strong").innerText'),/No matches/);
  await find("Harbor Library pilot report");
  await resize(320,540);
  await click("#paperHit1");
  await until('document.querySelector("#libText mark")');
  assert.equal(await js('document.getElementById("libNumber").value'),"2");
  await closeVisible("toolsDone");
  assert(await js('document.getElementById("utility").scrollWidth<=document.getElementById("utility").clientWidth'));
  await screenshot("find-phone");
  await click("#toolsBack");
  assert.equal(await js("document.activeElement.id"),"paperHit1");
  await click("#toolsDone");
  await resize(1190);
  await click("#writeManuscript");await until('document.getElementById("paragraph-opening")');
  await click("#findPapers");await find("320 per week");
  await click("#paperHit0");await until('document.querySelector("#libText mark")?.textContent==="320 per week"');
  await click("#toolsDone");
  assert.equal(await js('document.getElementById("paragraph-opening").value'),"");
  await click("#readEvidence");
  console.log("PASS  find in papers, matching PDF and text, return, manual review, narrow layout and writing");
}

export async function checkLargeSearch({js,click,until,screenshot}) {
  await click("#findPapers");
  assert.equal(await js('document.getElementById("paperScope").value'),"10");
  const run=async term=>{
    await js('(()=>{const q=document.getElementById("paperQuery");q.value='+JSON.stringify(term)+';q.dispatchEvent(new Event("input"))})()');
    await click("#paperSearch");
  };
  await run("weekend visits");await click("#paperHit0");await until('document.querySelector("#libText mark")');
  assert.equal(await js('document.getElementById("libNumber").value'),"179");
  await click("#libReturn");
  await js('(()=>{const s=document.getElementById("paperScope");s.value="0";s.dispatchEvent(new Event("change"))})()');
  await run("weekend visits");
  const batch=async first=>{
    await until('document.querySelector("#paperHit0 small")?.textContent.endsWith("Match '+first+'") && !document.getElementById("toolsContent").inert');
    assert.equal(await js('document.querySelectorAll(".paper-hit").length'),20);
  };
  await batch(1);
  await screenshot("find-large");
  for(const start of [21,41,61,81]) {await click(".paper-more");await batch(start);}
  assert.equal(await js('document.querySelectorAll(".paper-more").length'),0);
  await click("#paperHit19");await until('document.getElementById("toolsTitle").textContent==="Study-100.txt"');
  assert.equal(await js('document.querySelector("#libText mark").textContent'),"Weekend visits");
  await click("#libReturn");await click(".paper-previous");await batch(61);
  // This file contains eleven million copies of one character. No PDF
  // placement search is needed to open an exact range in a text file.
  await js('(()=>{const s=document.getElementById("paperScope");s.value="2";s.dispatchEvent(new Event("change"))})()');
  await run("x");await batch(1);
  await click("#paperHit2");await until('document.querySelector("#paperFull") && document.querySelector("#libText mark")');
  assert.equal(await js('document.getElementById("libText").textContent.length'),16000);
  assert.equal(await js('document.querySelector("#libText mark").textContent'),"x");
  await click("#toolsDone");
  assert.equal(await js('document.getElementById("pageNumber").value'),"179");
  console.log("PASS  local search through all 100 papers, bounded results and return to page 179");
}
