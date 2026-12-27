import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {join} from "node:path";
import {mkdirSync,readdirSync,renameSync} from "node:fs";

export async function checkRegistered({js,click,until,upload,root,tmp,env,screenshot}) {
  const fixture=join(tmp,"saved-run");
  execFileSync("Rscript",["--vanilla","dev/record-replay.R","--check"],
    {env:{...env,REVIEWR_REPLAY_FIXTURE:fixture}});
  const task=readdirSync(fixture).find(x=>/^[0-9a-f]{20}$/.test(x));
  const home=join(root,"Code reviews");
  mkdirSync(home,{recursive:true});
  renameSync(join(fixture,task),join(home,task));
  await upload("#codingFile",join(fixture,"result.json"));
  await click("#registered-"+task);
  await until('document.querySelector("#patchStatus")?.textContent==="Ready for review"');
  assert.match(await js('document.querySelector("#toolsContent").textContent'),/Saved harnessr run · passed/);
  assert(!await js('document.querySelector("#downloadPatch")'));
  await screenshot("repository-linked");
  await click("#toolsBack");
  await until('document.getElementById("examplePatch")');
  console.log("PASS  saved harnessr result opens only its registered review");
}

export async function checkRepository({js,click,until,resize,screenshot}) {
  await click("#exampleTable");
  await click("#checkPatch");
  await until('document.getElementById("patchStatus")?.textContent==="Approval blocked"');
  const text=()=>js('document.querySelector("#toolsContent").innerText');
  assert.match(await text(),/visitors per day/);
  assert.match(await text(),/rate\(450, 2\)/);
  await js('document.querySelector(".case-new").closest(".patch-case").querySelector("summary").click()');
  await screenshot("repository-failure");
  await click(".case-jump");
  assert.equal(await js('document.activeElement.closest("[data-hunk]")?.dataset.hunk'),"h1");
  await click("#repairPatch");
  await js('document.querySelector("#repairReason").value="Restore the unit"');
  await click("#saveRepair");
  await until('document.querySelector("#omitFailures")');
  assert.match(await text(),/Restore the base version of data\/units.csv/);
  await resize(360,660);
  await js('document.querySelector("#omitFailures").scrollIntoView({block:"center"})');
  assert(await js('document.querySelector("#utility").scrollWidth<=document.querySelector("#utility").clientWidth'));
  await screenshot("repository-request");
  await click("#omitFailures");
  await until('document.querySelector("#openParent") && document.querySelector("#reviewPatch")');
  assert.match(await text(),/All 3 required cases passed twice/);
  assert(!await js('document.querySelector("#downloadPatch")'));
  assert.equal(await js('document.querySelectorAll(".patch-choices input").length'),1);
  assert(!await js('document.querySelector(".patch-choices").innerText.includes("units.csv")'));
  await screenshot("repository-repair");
  await click("#openParent");await until('document.querySelector("#openRepair")');
  assert.equal(await js('document.getElementById("patchStatus").textContent'),"Repair requested");
  assert.match(await text(),/Restore the unit/);
  await click("#openRepair");await until('document.querySelector("#reviewPatch")');
  assert(!await js('document.querySelector("#downloadPatch")'));
  await resize(1150);
  await screenshot("repository-return");
  await click("#toolsDone");
  console.log("PASS  R and CSV checks, failure to hunk, offline repair and return to the original request");
}
