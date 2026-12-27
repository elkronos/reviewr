// Exercise failure paths against the disposable project tree owned by smoke.mjs.
import {mkdirSync,readFileSync,renameSync,writeFileSync} from "node:fs";
import {join} from "node:path";
import assert from "node:assert/strict";

export async function checkNavigation({root,js,click,until,reload}) {
  await click("#new");
  await until('!document.getElementById("welcome").hidden && !document.getElementById("example").disabled');
  await click("#example");
  await until('!document.getElementById("project").hidden && document.getElementById("manual")');
  await click("#controls .primary");
  await until('document.getElementById("phase").textContent.includes("Draft") && document.getElementById("open-claim-1")');
  const last=join(root,"last");
  const id=readFileSync(last,"utf8").trim(), folder=join(root,id);
  await click("#open-claim-1");
  const onQuote='!document.getElementById("companion").hidden && document.getElementById("pageNumber")?.value==="2"';
  await until(onQuote);
  const paper=join(folder,"1.pdf");
  renameSync(paper,paper+".held");
  assert.equal(await js('(()=>{const n=document.getElementById("pageNumber");n.value="1";n.dispatchEvent(new Event("change"));return n.value;})()'),"2");
  await until('!document.getElementById("warning").hidden && !document.getElementById("companion").hasAttribute("aria-busy")');
  renameSync(paper+".held",paper);
  assert.equal(await js('document.getElementById("pageNumber").value'),"2","Show the displayed page when loading another fails");
  await click("#warning button");
  await click("#prevPage");
  await until('document.getElementById("pageNumber").value==="1"');
  await click("#goQuote");
  await until(onQuote);
  console.log("PASS  rejected page number, existing PDF and retry");

  // Reenter the project in this window, without recovering or discarding
  // the first draft. Saving a new note must leave that draft available.
  const writeNote=async text=>{
    await js('(()=>{const n=document.getElementById("note");n.value='+JSON.stringify(text)+';n.dispatchEvent(new Event("input"));})()');
    await until('document.querySelector("#companion [role=status]")?.textContent.includes("Draft saved")');
  };
  await writeNote("First private draft");
  await click("#new");await until('!document.getElementById("welcome").hidden');
  await click("#recent");await click("#history button");
  await until(onQuote);
  assert.equal(await js('document.querySelector(".recovery .stored-note")?.textContent'),"First private draft");
  await writeNote("New decision");
  await click("#save");
  await until('document.querySelector("#companion [role=status]")?.textContent.includes("Saved locally")');
  assert.equal(await js('document.querySelector(".recovery .stored-note")?.textContent'),"First private draft");
  assert.equal(JSON.parse(readFileSync(join(folder,"reviews.jsonl"),"utf8")).notes,"New decision");
  await reload();await until(onQuote);
  assert.equal(await js('document.querySelector(".recovery .stored-note")?.textContent'),"First private draft");
  console.log("PASS  reopening a project preserves a draft that was never selected");

  // A project can become unreadable after the recent list is displayed.
  const broken="a".repeat(20), other=join(root,broken);
  mkdirSync(other);
  const plan=JSON.parse(readFileSync(join(folder,"plan.json"),"utf8"));
  writeFileSync(join(other,"plan.json"),JSON.stringify({...plan,id:broken,question:"Interrupted review?"}));
  writeFileSync(join(other,"reviews.sqlite3"),"");
  await click("#recent");
  await until('[...document.querySelectorAll("#history button")].some(b=>b.textContent.includes("Interrupted review?"))');
  assert(await js('(()=>{[...document.querySelectorAll("#history button")].find(b=>b.textContent.includes("Interrupted review?")).click();return document.querySelector("main").inert;})()'));
  await until('!document.getElementById("warning").hidden');
  assert(await js(onQuote),"Keep the mounted source until another project has opened");
  assert.equal(await js('document.getElementById("note").value'),"New decision");
  assert.equal(readFileSync(last,"utf8").trim(),id);
  await click("#warning button");await click("#backToDraft");await click("#open-claim-1");
  await until(onQuote);
  assert.equal(await js('document.getElementById("note").value'),"New decision");

  // An invalid last project must not leave the import form uninitialized.
  writeFileSync(last,broken);
  await reload();
  await until('!document.getElementById("warning").hidden');
  assert.match(await js('document.getElementById("capacity").textContent'),/100 PDF/);
  await click("#new");
  await until('document.getElementById("warning").hidden && !document.getElementById("welcome").hidden');
  console.log("PASS  failed project switch, return to draft and startup recovery");

  const pending=join(root,"Imports","pending.json");
  writeFileSync(last,id);
  writeFileSync(pending,"{");
  await reload();await until(onQuote);
  await click("#new");
  await until('!document.getElementById("warning").hidden && !document.querySelector("main").inert');
  assert(await js(onQuote),"Opening a damaged import must leave the current project usable");
  assert.equal(await js('document.getElementById("note").value'),"New decision");
  renameSync(last,last+".held");
  await reload();
  await until('!document.getElementById("warning").hidden');
  assert.equal(await js('document.getElementById("choose").disabled'),true);
  assert.match(await js('document.getElementById("fileIssues").textContent'),/import/i);
  assert.equal(readFileSync(pending,"utf8"),"{");
  renameSync(pending,pending+".held");
  await click("#fileIssues button");
  await until('!document.getElementById("choose").disabled && document.getElementById("fileIssues").hidden');
  assert.equal(readFileSync(pending+".held","utf8"),"{");
  console.log("PASS  damaged import isolated from current project, startup and retry");
}
