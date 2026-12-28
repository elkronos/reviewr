// Start with two paragraphs and one citation in the second paragraph.
import assert from "node:assert/strict";

export async function checkEditing({js,click,until,typeIn,savedWriting}) {
  const first=".manuscript-input", second=".writing-block:last-child textarea";
  // A user can change focus before the server acknowledges the last edit.
  // Force that ordering in one event loop turn instead of tuning a delay.
  for (const [i,command] of ["writeSuggest","writeCite","askParagraph","writeOptions"].entries()) {
    const text="The estimate was "+(i+2)+" hours.";
    await js('(()=>{const [a,b]=document.querySelectorAll(".manuscript-input");'+
      'a.focus();a.value='+JSON.stringify(text)+';a.dispatchEvent(new Event("input",{bubbles:true}));'+
      'a.setSelectionRange(4,12);const command=document.getElementById('+JSON.stringify(command)+');'+
      'command.focus();command.click();b.focus();a.setSelectionRange(0,0);})()');
    if(command==="askParagraph") {
      await until('document.querySelector("#contextDialog[open] #localQuestion")');
      assert.match(await js('document.querySelector("#contextBody summary").textContent'),/^Paragraph 1 /);
      assert.equal(await js('document.querySelectorAll("#contextBody .context-text")[1]?.textContent'),"estimate");
      await click("#contextClose");
    } else {
      await until('document.querySelector("#writeDialog[open]")');
      if(command==="writeSuggest") assert.equal(await js('document.getElementById("suggestText").value'),text);
      if(command==="writeCite") assert.equal(await js('document.querySelector("#writeBody p").textContent'),"For “estimate”");
      if(command==="writeOptions") assert.equal(await js('document.getElementById("writeHeading").textContent'),"Paragraph 1");
      await click("#writeClose");
    }
    await savedWriting();
  }
  // If text changes while waiting, the original range has become ambiguous.
  // A fresh selection is required, even if the caret is still in this block.
  await js('(()=>{const t=document.querySelector(".manuscript-input");t.focus();'+
    'const change=s=>{t.value=s;t.dispatchEvent(new Event("input",{bubbles:true}));};'+
    'change("Prior wording.");t.setSelectionRange(0,5);document.getElementById("writeCite").click();'+
    'change("Updated wording.");})()');
  await savedWriting();
  assert.equal(await js('document.getElementById("writeDialog").open'),false);
  assert.match(await js('document.getElementById("writingError").textContent'),/paragraph changed/);
  assert.equal(await js('document.querySelector(".manuscript-input").value'),"Updated wording.");
  console.log("PASS  delayed saves keep the selected paragraph and range for edits, citations, questions and options");

  // Clicking citation details before the save returns must resolve the latest
  // position of a link that moved in the edited sentence.
  await js('(()=>{const t=document.querySelector(".writing-block:last-child textarea");t.focus();'+
    't.value="Earlier: "+t.value;t.dispatchEvent(new Event("input",{bubbles:true}));'+
    'document.querySelector(".writing-block:last-child .link-options").click();})()');
  await click("#findCitation");
  assert.equal(await js('document.activeElement.value.slice(document.activeElement.selectionStart,document.activeElement.selectionEnd)'),"The entry counter");
  console.log("PASS  citation selection uses the latest saved offsets");

  // Keep an earlier change open. Saving the next proposal starts review on
  // the new group, even when another paragraph already has a pending edit.
  for (const [selector,year] of [[first,"2015"],[second,"2026"]]) {
    await js("document.querySelector("+JSON.stringify(selector)+").focus()");
    await click("#writeSuggest");
    const before=await js('document.getElementById("suggestText").value');
    await typeIn("#suggestText",before+" "+year);
    await click("#writePropose");
    await until('document.querySelector("#writeDialog[open] #writeReject")');
    assert.equal(await js('document.querySelector("#writeBody ins")?.textContent.trim()'),year);
    if(year==="2015") await click("#writeClose");
  }
  await click("#writeReject");
  await until('document.getElementById("writeHeading").textContent==="Change 1 of 1"');
  assert.equal(await js('document.querySelector("#writeBody ins")?.textContent.trim()'),"2015");
  await click("#writeReject");
  await until('!document.getElementById("writeDialog").open');
  await savedWriting();
  assert.equal(await js('document.getElementById("reviewChanges").textContent'),"Review changes (0)");
  console.log("PASS  a second suggestion opens its own group and leaves the earlier edit available");

  // Figures with their units and powers are one decision. Accepting half of
  // a change could otherwise create a value that nobody wrote.
  const kept=await js('document.querySelector(".manuscript-input").value');
  const set=text=>js('(()=>{const t=document.querySelector(".manuscript-input");t.focus();t.value='+JSON.stringify(text)+
    ';t.dispatchEvent(new Event("input",{bubbles:true}));})()');
  for(const [from,to] of [["5 µg","7 ng"],["5 mmol/L","7 µmol/L"],["5 million","7 billion"],["38 °C","99 °F"],
      ["3 × 10⁻⁵","5 × 10⁻⁸"],["5e−3","7e−4"],["5 mg per day","7 mL per hour"],["–5.2%","6.1%"],
      ["< 0.05","> 0.01"],["2.1·10⁵","3.4·10⁸"],["38℃","99℉"],["5 kg m⁻²","7 kg m⁻³"],["5-mg","7-µg"],["5 grams","7 kilograms"]]) {
    await set("It was "+from+" here.");await savedWriting();
    await click("#writeSuggest");
    await typeIn("#suggestText","It was "+to+" here.");
    await click("#writePropose");
    await until('document.querySelector("#writeDialog[open] #writeReject")');
    assert.equal(await js('document.getElementById("writeHeading").textContent'),"Change 1 of 1",from);
    assert.equal(await js('document.querySelector("#writeBody ins")?.textContent'),to);
    await click("#writeReject");
    await until('!document.getElementById("writeDialog").open');
    await savedWriting();
  }
  await set(kept);await savedWriting();
  console.log("PASS  a figure keeps its sign, power and unit in one tracked change");
}
