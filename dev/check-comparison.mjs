// Use the real linked passages from the source library exercise.
import assert from "node:assert/strict";

export async function checkComparison({js,click,until,typeIn,choose,savedWriting,resize,screenshot,closeVisible}) {
  await click("#backToDraft");
  await click("#writeManuscript");
  await until('document.querySelector(".manuscript-input")');
  const prefix="📚 Counts. ",text="Harbor reported 523 and Maple reported 320.";
  await typeIn(".manuscript-input",prefix+text);
  await savedWriting();
  await js('document.querySelector(".manuscript-input").setSelectionRange('+prefix.length+',999)');
  await click("#writeCite");await choose("linkKind","claim");await click("#cite-claim-1");
  await until('document.querySelector(".linked-source")');
  await click("#writeCheck");await click(".compare-link");
  await until('document.querySelectorAll(".compare-passage").length===4');
  assert.equal(await js('document.querySelector(".compare-grid .compare-words").textContent'),text);
  assert.match(await js('document.querySelector(".compare-grid .writing-warning").textContent'),/separate/);
  assert.deepEqual(await js('[...document.querySelectorAll(".compare-grid .lib-value")].map(t=>t.textContent)'),["Found here · 523","Found here · 320"]);
  assert.equal(await js('document.querySelector(".check-quote")'),null);
  await screenshot("compare-passages");
  await click("#comparePage0");
  await until('document.querySelector("#libText mark")?.textContent.includes("523") && document.querySelector(".pdf-hit")');
  await click("#libReturn");
  assert.equal(await js('document.activeElement.id'),"comparePage0");
  await click("#comparePage1");await click("#libJump2");
  await until('document.querySelector("#libText mark")?.textContent==="HARBOR LIBRARY"');
  await click("#toolsBack");
  await resize(360,570);
  await js('document.getElementById("comparePage3").scrollIntoView({block:"center"})');
  await closeVisible("toolsDone");await closeVisible("comparePage3");
  assert.equal(await js('document.getElementById("utility").scrollWidth<=document.getElementById("utility").clientWidth'),true);
  await screenshot("compare-phone");
  const scroll=await js('document.getElementById("utility").scrollTop');
  await click("#comparePage3");await until('document.querySelector("#libText mark")?.textContent==="320 per week"');
  await click("#libReturn");
  assert.equal(await js('document.getElementById("utility").scrollTop'),scroll);
  assert.equal(await js('document.activeElement.id'),"comparePage3");
  await click("#toolsDone");
  assert.equal(await js('document.getElementById("writeHeading").textContent'),"Check & export");
  await click(".compare-link");
  await until('document.querySelector("#comparePage0") && !document.getElementById("toolsContent").inert');
  // Reopen the tools menu while the previous page request is in flight.
  await js('["comparePage0","toolsDone","writeClose","tools"].forEach(id=>document.getElementById(id).click())');
  await until('!document.getElementById("toolsContent").inert');
  assert.equal(await js('document.getElementById("toolsTitle").textContent'),"Project tools");
  assert.equal(await js('!!document.getElementById("libText")'),false);
  await click("#toolsDone");
  await click(".link-options");await click("#compareCitation");
  await click("#compareSelect");
  assert.equal(await js('document.activeElement.value.slice(document.activeElement.selectionStart,document.activeElement.selectionEnd)'),text);
  assert.equal(await js('document.querySelectorAll("dialog[open]").length'),0);
  await resize(1160);await click("#readEvidence");await click("#open-claim-1");
  await until('document.getElementById("verdict")');
  console.log("PASS  passage comparison, separate figures, PDF and text jumps, narrow return and cited selection");
}
