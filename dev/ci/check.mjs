// Emit only aggregate results from a verified synthetic run. Keep installers,
// screenshots, raw worker output, absolute paths and temporary projects local.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {existsSync,readFileSync} from "node:fs";
import {join} from "node:path";
import {manifest,preserves,read} from "../release-evidence.mjs";

const [mode,out]=process.argv.slice(2);
const git=(...args)=>execFileSync("git",args,{encoding:"utf8"}).trimEnd();
const roles=["stable","candidate"];
const pins=readFileSync("dev/ci/engines.txt","utf8").trimEnd().split("\n");
const names=readFileSync("packaging/packages.lock","utf8").match(/^harnessr ([\d.]+)\|([\d.]+)$/m).slice(1);
assert.equal(pins.length,2);
const engines=pins.map((row,i)=>{
  const [role,version,sha,...extra]=row.split(" ");
  assert.equal(extra.length,0);
  assert.equal(role,roles[i]);
  assert.equal(version,names[i]);
  assert.match(sha,/^[0-9a-f]{40}$/);
  return sha;
});
assert.notEqual(engines[0],engines[1]);

if(mode==="diagnose") {
  for(const role of roles) {
    const log=join(out,role,"run.log");
    if(!existsSync(log)) continue;
    const lines=readFileSync(log,"utf8").split("\n");
    const last=lines.filter(x=>/^PASS  [A-Za-z0-9 ,.-]+$/.test(x)).at(-1);
    console.log(role,"last completed stage",last || "none");
    // Do not echo arbitrary log lines into the workflow command stream.
    for(const line of lines) {
      const frame=/\/dev\/([\w-]+\.mjs:\d+:\d+)/.exec(line);
      if(frame) console.log(role,"see dev/"+frame[1]);
    }
  }
} else {
  const head=git("rev-parse","HEAD");
  assert.equal(head,process.env.GITHUB_SHA || head,"Wrong reviewr checkout");
  assert.equal(git("status","--porcelain"),"","Dirty reviewr checkout");
  const base=process.env.CI_BASE;
  const cases=manifest(readFileSync("dev/required-cases.txt","utf8"));
  if(base && !/^0{40}$/.test(base)) {
    assert.match(base,/^[0-9a-f]{40}$/);
    preserves(manifest(git("show",base+":dev/required-cases.txt")),cases);
  }
  if(mode==="preflight") {
    console.log("Checking",head,"with",cases.size,"required cases");
  } else {
    assert.equal(mode,"report");
    execFileSync(process.execPath,["dev/release.mjs","--verify-ci",out],{stdio:["ignore","ignore","inherit"]});
    const result=JSON.parse(read(out,"ci.json"));
    assert.equal(result.commit,head);
    const records=read(out,"engines.txt").toString();
    const lines=["## Application checks","", "Tested reviewr "+head+" on one disposable Mac archive.",
      "", "| harnessr | Commit | Cases | Assertions | Rapid changes | Stale pages | Extra windows | Warm p95 |",
      "|---|---|---:|---:|---:|---:|---:|---:|"];
    let expected="";
    for(const [i,role] of roles.entries()) {
      const r=result.checks[role],n=r.navigation;
      expected+=pins[i]+" "+r.engineSha256+"\n";
      lines.push("| "+[r.harnessr,engines[i].slice(0,8),r.cases,r.passed,n.changes,n.stale,
        n.extraWindows,Math.round(n.warmP95Ms)+" ms"].join(" | ")+" |");
    }
    assert.equal(records,expected,"The tested engines differ from the two installed revisions");
    console.log([...lines,"","Both installations, restore, migration, browser and patch checks passed.",
      "The CI archive uses runner dependencies. Release verification is separate."].join("\n"));
  }
}
