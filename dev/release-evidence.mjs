// Rules shared by the offline runner, the verifier and negative fixtures.
import assert from "node:assert/strict";
import {createHash} from "node:crypto";
import {readFileSync,lstatSync} from "node:fs";
import {join} from "node:path";

export const digest=data=>createHash("sha256").update(data).digest("hex");
export function read(dir,file) {
  const path=join(dir,file);
  assert(lstatSync(path).isFile(),file+" must be a regular file");
  const data=readFileSync(path);
  assert(data.length>0,file+" is empty");
  return data;
}
export function successful(code,signal) {
  assert(code===0 && signal===null,"A required process failed or was interrupted");
}

export function manifest(text) {
  const cases=new Map();
  for(const line of text.trimEnd().split("\n")) {
    const match=/^(RV\d+) (test-[A-Za-z0-9._-]+\.R) ([1-9]\d*)$/.exec(line);
    assert(match && !cases.has(match[1]) && Number.isSafeInteger(Number(match[3])),
      "Missing, duplicate or malformed case");
    cases.set(match[1],{file:match[2],passed:Number(match[3])});
  }
  return cases;
}
export function preserves(before,after) {
  for(const [id,old] of before) {
    const row=after.get(id);
    assert(row && row.file===old.file && row.passed>=old.passed,"Missing or reduced case "+id);
  }
}
export function checkCases(log,csv,expected) {
  const rows=log.split("\n").filter(x=>x.startsWith("REVIEWR_CASE "))
    .map(x=>x.slice("REVIEWR_CASE ".length).trimEnd());
  const actual=manifest(rows.join("\n"));
  assert.equal(actual.size,expected.size,"Unexpected case count");
  preserves(expected,actual);
  const lines=['"id","file","passed"'];
  let passed=0;
  for(const id of expected.keys()) {
    const row=actual.get(id);
    lines.push('"'+id+'","'+row.file+'",'+row.passed);
    passed+=row.passed;
  }
  assert.equal(csv,lines.join("\n")+"\n","Individual counts disagree");
  assert.deepEqual(log.split("\n").filter(x=>x.startsWith("[ FAIL ")),
    ["[ FAIL 0 | WARN 0 | SKIP 0 | PASS "+passed+" ]"],"Test totals disagree");
  return {cases:actual.size,passed};
}

// Response limits describe a person's Mac. A shared hosted Mac reports its
// timings without failing on them. Every other rule applies in both places.
export function navigation(data,timed=true) {
  assert.equal(data.extraWindows,0);
  assert.equal(data.passes.length,24);
  for(const pass of data.passes) {
    assert.equal(pass.changes,100);
    assert.deepEqual(pass.stale,[]);
    assert(pass.mounted>=1 && pass.requests>=1 && pass.requests<=pass.changes);
    assert(pass.memory.server.heapMiB>0 && pass.memory.server.rssBytes>0 && pass.memory.usedSize>0);
  }
  assert.equal(data.warm.length,20);
  const first=[data.cold,data.secondPage];
  const samples=[...first,...data.warm];
  const positive=x=>Number.isFinite(x) && x>=0;
  assert(samples.every(x=>positive(x.elapsed) && x.elapsed>0 && positive(x.feedback)));
  const warm=data.warm.map(x=>x.elapsed).sort((a,b)=>a-b)[18];
  const feedback=Math.max(...samples.map(x=>x.feedback));
  assert.equal(warm,data.warmP95);
  assert.equal(feedback,data.maxFeedback);
  const ms=value=>positive(value)?Math.ceil(value):"invalid";
  assert(positive(data.libraryOpen) && data.libraryOpen>0,"Missing library timing");
  const within=data.libraryOpen<=2000 && data.cold.elapsed<=2000 && warm<=500 && feedback<=100;
  assert.equal(data.withinTargets,within);
  assert(within || !timed,
    "Navigation targets missed (ms). Library "+ms(data.libraryOpen)+", first PDF "+ms(data.cold.elapsed)+
    ", warm p95 "+ms(warm)+", feedback "+ms(feedback));
  return {libraryMs:data.libraryOpen,firstPdfMs:data.cold.elapsed,warmP95Ms:warm,
    feedbackMs:feedback,withinTargets:within,changes:2400,extraWindows:0,stale:0,browser:data.system.browser};
}

export const stages={
  "install.log":["PASS  private offline installer","PASS  local links","PASS  bundle validation",
    "PASS  private library","PASS  interrupted upgrade","PASS  installed loopback","PASS  offline installed application",
    "PASS  recovered window","PASS  workspace menu"],
  "registration.log":["PASS  local registration"],
  "replay.log":["PASS  matching repair rounds","PASS  registered saved result"],
  "study.log":["PASS  disposable session"],
  "import.log":["PASS  large mixed review"],
  "pages.log":["PASS direct links to all five examples"],
  "browser.log":["PASS  inspect an incompatible plan","PASS  R and CSV checks","PASS  scrollbar gutter",
    "PASS  workspace shortcuts","PASS  keyboard page turns",
    "PASS  stopped job","PASS  24 bursts of 100 changes","PASS  scripted conversation","PASS  passage comparison",
    "PASS  find in papers","PASS  local search through all 100 papers"]
};
export const files=[...Object.keys(stages),"acceptance.json","base.txt","source.sha256","after.sha256",
  "versions.txt","engine.sha256","testthat.Rout","cases.csv","diagnostics.txt","private-diagnostics.txt",
  "check.log","practice.log","restore.log","run.log","library.sha256","archive.sha256","package.sha256"];

export function review(dir,ctx) {
  const entries=Object.fromEntries(files.map(name=>[name,read(dir,name)]));
  const get=name=>entries[name].toString("utf8");
  assert.equal(get("base.txt").trim(),ctx.commit);
  assert.equal(get("archive.sha256").trim(),ctx.zip);
  assert.equal(get("package.sha256").trim(),ctx.tar);
  assert.equal(get("source.sha256"),ctx.source);
  assert.equal(get("source.sha256"),get("after.sha256"));
  assert.equal(get("diagnostics.txt"),get("private-diagnostics.txt"));
  for(const name of ["versions.txt","diagnostics.txt"])
    assert.deepEqual(get(name).split("\n").filter(s=>s.startsWith("harnessr ")).map(s=>s.trim()),
      ["harnessr "+ctx.engine],"Wrong harnessr in "+name);
  const engine=get("engine.sha256").trim();
  assert.match(engine,/^[a-f0-9]{64}$/);
  assert(get("library.sha256").split("\n").includes(engine+"  harnessr/R/harnessr.rdb"),
    "Installed harnessr differs from the package check");
  assert.deepEqual(get("check.log").split("\n").filter(x=>x.startsWith("Status:")),["Status: OK"]);
  assert(get("run.log").trimEnd().endsWith("PASS  source files match the tested version"),
    "The run did not finish");
  for(const [name,markers] of Object.entries(stages)) {
    const lines=get(name).split("\n");
    for(const marker of markers)
      assert(lines.some(x=>x.startsWith(marker)),"Missing "+name+" result "+marker);
  }
  const tests=checkCases(get("testthat.Rout"),get("cases.csv"),ctx.expected);
  return {harnessr:ctx.engine,engineSha256:engine,...tests,navigation:navigation(JSON.parse(get("acceptance.json")),ctx.timed),
    records:Object.fromEntries(files.map(name=>[name,digest(entries[name])]))};
}
