// Emit only aggregate results from a verified synthetic run. Keep installers,
// screenshots, raw worker output, absolute paths and temporary projects local.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {existsSync,readFileSync} from "node:fs";
import {join} from "node:path";
import {manifest,preserves,read} from "../release-evidence.mjs";
import {diagnose,eventBase,packageLogs,verifyEngines} from "./evidence.mjs";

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

const cases=manifest(readFileSync("dev/required-cases.txt","utf8"));
if(mode==="diagnose") {
  const scripts=new Set(git("ls-files","dev/*.mjs").split("\n").map(file=>file.slice(4)));
  for(const role of roles) {
    const log=join(out,role,"run.log");
    if(!existsSync(log)) continue;
    const run=readFileSync(log,"utf8");
    for(const line of diagnose(run+"\n"+packageLogs(run),scripts,cases)) console.log(role,line);
  }
} else {
  const head=git("rev-parse","HEAD");
  const base=eventBase(process.env,head);
  assert.equal(git("status","--porcelain"),"","Dirty reviewr checkout");
  if(base) preserves(manifest(git("show",base+":dev/required-cases.txt")),cases);
  if(mode==="preflight") {
    console.log("Checking",head,"with",cases.size,"required cases");
  } else {
    assert.equal(mode,"report");
    execFileSync(process.execPath,["dev/release.mjs","--verify-ci",out],{stdio:["ignore","ignore","inherit"]});
    const result=JSON.parse(read(out,"ci.json"));
    assert.equal(result.commit,head);
    const records=read(out,"engines.txt").toString();
    const lines=["## Application checks","", "Tested reviewr "+head+" on one disposable Mac archive.",
      "", "| harnessr | Commit | Cases | Assertions | Rapid changes | Stale pages | Extra windows | Warm p95 | Slowest feedback | Speed targets |",
      "|---|---|---:|---:|---:|---:|---:|---:|---:|---|"];
    verifyEngines(pins,result.checks,records);
    for(const [i,role] of roles.entries()) {
      const r=result.checks[role],n=r.navigation;
      lines.push("| "+[r.harnessr,engines[i].slice(0,8),r.cases,r.passed,n.changes,n.stale,
        n.extraWindows,Math.round(n.warmP95Ms)+" ms",Math.round(n.feedbackMs)+" ms",
        n.withinTargets?"met":"missed (not required in CI)"].join(" | ")+" |");
    }
    console.log([...lines,"","Both installations, restore, migration, browser and patch checks passed.",
      "The CI archive uses runner dependencies. Release verification is separate."].join("\n"));
  }
}
