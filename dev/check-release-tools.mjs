// Synthetic failures must block the same verifier used on the complete run.
import assert from "node:assert/strict";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {existsSync,mkdirSync,mkdtempSync,rmSync,symlinkSync,writeFileSync,readFileSync} from "node:fs";
import {spawnSync} from "node:child_process";
import {setTimeout as wait} from "node:timers/promises";
import {runCheck} from "./paired-check.mjs";
import {navigation,manifest,preserves,successful,files,stages,review} from "./release-evidence.mjs";
import {diagnose,eventBase,packageLogs,verifyEngines} from "./ci/evidence.mjs";

const dir=mkdtempSync(join(tmpdir(),"reviewr-fixture-"));
const cases="RV01 test-a.R 3\nRV02 test-b.R 2\n";
const csv='"id","file","passed"\n"RV01","test-a.R",3\n"RV02","test-b.R",2\n';
const passed="[ FAIL 0 | WARN 0 | SKIP 0 | PASS 5 ]\n";
const records=cases.trim().split("\n").map(x=>"REVIEWR_CASE "+x+"\n").join("");
const ctx={commit:"b".repeat(40),zip:"a".repeat(64),tar:"d".repeat(64),engine:"0.9.0",
  source:"source\n",expected:manifest(cases)};
const fingerprint="e".repeat(64);
const page={feedback:15,elapsed:130};
const pass={changes:100,requests:3,mounted:1,stale:[],memory:{usedSize:12,server:{heapMiB:35,rssBytes:100}}};
const timings={system:{browser:"fixture"},passes:Array(24).fill(pass),extraWindows:0,
  warm:Array(20).fill(page),cold:page,secondPage:page,warmP95:130,maxFeedback:15,libraryOpen:390,withinTargets:true};
const write=(name,data)=>writeFileSync(join(dir,name),data);
const data={"check.log":"Status: OK\n","testthat.Rout":passed+records,"cases.csv":csv,
  "base.txt":ctx.commit,"archive.sha256":ctx.zip,"package.sha256":ctx.tar,
  "source.sha256":ctx.source,"after.sha256":ctx.source,"run.log":"PASS  source files match the tested version\n",
  "diagnostics.txt":"harnessr 0.9.0\n","versions.txt":"harnessr 0.9.0\n","private-diagnostics.txt":"harnessr 0.9.0\n",
  "acceptance.json":JSON.stringify(timings),"engine.sha256":fingerprint,
  "library.sha256":fingerprint+"  harnessr/R/harnessr.rdb\n"};
for(const [name,markers] of Object.entries(stages)) data[name]=markers.join("\n");
function refuse(file,changed) {
  write(file,changed);
  assert.throws(()=>review(dir,ctx),Error,"Accepted changed "+file);
  write(file,data[file]);
}
try {
  const shell={PATH:process.env.PATH};
  const gate=readFileSync("dev/check.sh","utf8").match(/^if .*REVIEWR_WAIT_BROWSER.*\n[^]*?^fi$/m)[0];
  for(const outcome of ["pass","fail"]) {
    let finish;
    const first=new Promise((resolve,reject)=>{finish=outcome==="pass"?resolve:reject;});
    const started=join(dir,"started-"+outcome),done=join(dir,"done-"+outcome);
    const second=runCheck(["-euc",'echo started >"$1"\n'+gate+'\necho done >"$2"',
      "fixture",started,done],dir,shell,"ignore",first);
    try {
      for(let i=0;i<100 && !existsSync(started);i++) await wait(20);
      assert(existsSync(started) && !existsSync(done),"Browser checks overlapped");
    } finally {finish();}
    await second;
    assert(existsSync(done),"The second check never ran");
  }
  await assert.rejects(runCheck(["-c","exit 1"],dir,shell,"ignore",Promise.resolve()));
  await assert.rejects(runCheck(["-euc",gate],dir,{...shell,REVIEWR_WAIT_BROWSER:"1"},"ignore"));
  console.log("PASS  browser ordering, failed peer, failed child and missing browser signal");
  const event={GITHUB_ACTIONS:"true",GITHUB_SHA:ctx.commit,CI_BASE:"c".repeat(40)};
  for(const trigger of ["pull_request","merge_group","push"]) {
    const job={...event,GITHUB_EVENT_NAME:trigger};
    assert.equal(eventBase(job,ctx.commit),event.CI_BASE);
    for(const bad of ["",undefined,"main","c".repeat(39)]) {
      assert.throws(()=>eventBase({...job,CI_BASE:bad},ctx.commit),/comparison base/);
    }
    assert.throws(()=>eventBase(job,"a".repeat(40)),/Wrong reviewr/);
    const fresh={...job,CI_BASE:"0".repeat(40)};
    if(trigger==="push") assert.equal(eventBase(fresh,ctx.commit),undefined);
    else assert.throws(()=>eventBase(fresh,ctx.commit),/new branch/);
  }
  assert.equal(eventBase({GITHUB_ACTIONS:"true",GITHUB_SHA:ctx.commit,
    GITHUB_EVENT_NAME:"workflow_dispatch"},ctx.commit),undefined);
  const pins=["stable 0.9.0 old","candidate 0.9.0.9000 new"];
  const engines={stable:{engineSha256:"one"},candidate:{engineSha256:"two"}};
  const recordsByRole=[pins[0]+" one\n",pins[1]+" two\n"];
  verifyEngines(pins,engines,recordsByRole.join(""));
  for(const bad of [recordsByRole[0],recordsByRole.join("").replace("two","one"),
    recordsByRole.join("").replace("new","old"),recordsByRole.reverse().join("")])
    assert.throws(()=>verifyEngines(pins,engines,bad),/tested engines/);
  assert.deepEqual(diagnose("PASS  find in papers, personal text\nPASS  personal text\n"+
    " at /local/dev/private.mjs:1:2\n at /local/dev/smoke.mjs:30:11",new Set(["smoke.mjs"])),
    ["last completed stage PASS  find in papers","see dev/smoke.mjs:30:11"]);
  const failed=mkdtempSync(join(tmpdir(),"reviewr-check.qa"));
  try {
    const tests=join(failed,"reviewr.Rcheck/tests");
    mkdirSync(tests,{recursive:true});
    const run="Check records in "+failed+"\nFailed at dev/check.sh:71\n";
    writeFileSync(join(failed,"check.log"),"* checking examples ... ERROR\n* checking private ... NOTE\n"+
      "Status: 1 ERROR, 2 NOTEs\nStatus: private\n");
    writeFileSync(join(tests,"testthat.Rout.fail"),
      "[ FAIL 1 | WARN 0 | SKIP 0 | PASS 4 ]\n── Failure ('test-a.R:15:3'): RV01 private\n"+
      "  at /private/test-secret.R:24 RV99 RV02\nREVIEWR_CASE RV02 test-b.R 2\n");
    write("unrelated","test-b.R:10 RV02");
    symlinkSync(join(dir,"unrelated"),join(tests,"testthat.Rout"));
    assert.deepEqual(diagnose(run+packageLogs(run),new Set(),ctx.expected),[
      "last completed stage none","see dev/check.sh:71","ERROR checking examples","Status: 1 ERROR, 2 NOTEs",
      "[ FAIL 1 | WARN 0 | SKIP 0 | PASS 4 ]","see tests/testthat/test-a.R:15:3","check RV01"]);
    assert.equal(packageLogs("Check records in "+dir+"\n"),"");
  } finally {rmSync(failed,{recursive:true,force:true});}
  console.log("PASS  event base, exact checkout, both engine records and restricted diagnostics");
  for(const file of files) write(file,data[file]||"recorded\n");
  assert.equal(review(dir,ctx).passed,5);
  successful(0,null);
  for(const [code,signal] of [[1,null],[null,null],[null,"SIGTERM"],[124,null],[0,"SIGINT"]])
    assert.throws(()=>successful(code,signal));
  assert.throws(()=>preserves(ctx.expected,manifest("RV01 test-a.R 5\n")));
  assert.throws(()=>manifest(cases+cases));
  assert.throws(()=>manifest(""));
  for(const f of ["archive.sha256","engine.sha256","package.sha256","base.txt","after.sha256"])
    refuse(f,"0".repeat(data[f].length));
  refuse("versions.txt","harnessr 0.9.0.9000");
  refuse("check.log","Status: 1 WARNING");
  refuse("run.log","PASS  package checks only\n");
  refuse("browser.log","PASS  24 bursts of 100 changes");
  refuse("browser.log",data["browser.log"].replace("PASS  scrollbar gutter",""));
  refuse("install.log",data["install.log"].replace("private offline installer","installation skipped"));
  for(const delta of [{extraWindows:1},{passes:timings.passes.slice(1)},
    {passes:[{...pass,stale:["old"]},...timings.passes.slice(1)]},
    {cold:{...page,feedback:144,elapsed:1081},maxFeedback:144},
    {warmP95:90},{warm:Array(20).fill({...page,elapsed:900}),warmP95:900}])
    refuse("acceptance.json",JSON.stringify({...timings,...delta}));
  // CI records a slow response without failing. A release check refuses it,
  // and neither accepts a wrong page or a misreported timing.
  const slow={...timings,cold:{...page,feedback:144},maxFeedback:144,withinTargets:false};
  assert.equal(navigation(slow,false).withinTargets,false);
  assert.throws(()=>navigation(slow),/Navigation targets missed/);
  assert.equal(navigation(timings).withinTargets,true);
  for(const delta of [{withinTargets:true},{maxFeedback:15},{extraWindows:1},
    {passes:[{...pass,stale:["old"]},...timings.passes.slice(1)]}])
    assert.throws(()=>navigation({...slow,...delta},false));
  write("required.txt",cases);
  for(const log of [records,passed+passed+records,passed.replace("SKIP 0","SKIP 1")+records,
    passed+records.replace("test-a.R","test-c.R"),passed+records.replace("RV02","RV01"),
    passed+records.replace(" 3"," 2").replace("b.R 2","b.R 3"),
    passed+records.replace(" 2"," 3"),passed+records,passed+"REVIEWR_CASE RV01 test-a.R 5\n"]) {
    write("testthat.Rout",log);
    const good=log===passed+records;
    if(!good) assert.throws(()=>review(dir,ctx));
    const output=join(dir,"actual.csv");
    rmSync(output,{force:true});
    const result=spawnSync("Rscript",["--vanilla","dev/check-cases.R",join(dir,"required.txt"),
      join(dir,"testthat.Rout"),output],{encoding:"utf8"});
    assert.equal(result.signal,null);
    if(good) {
      assert.equal(result.status,0,result.stderr);
      assert.equal(readFileSync(output,"utf8"),csv);
    } else {
      assert.equal(result.status,1);
      assert.throws(()=>readFileSync(output),{code:"ENOENT"});
    }
  }
  console.log("PASS  incomplete jobs, inconsistent counts, changed inputs, skipped cases and stale navigation blocked");
} finally {rmSync(dir,{recursive:true,force:true});}
