import assert from "node:assert/strict";
import {existsSync,lstatSync,readFileSync,realpathSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";
import {stages} from "../release-evidence.mjs";

// A PR or merge queue check needs its own comparison, even when the fixed
// release baseline is available. A newly created branch has no prior tip.
export function eventBase(env,head) {
  const event=env.GITHUB_EVENT_NAME;
  const deployed=env.GITHUB_ACTIONS==="true";
  if(deployed || env.GITHUB_SHA) assert.equal(env.GITHUB_SHA,head,"Wrong reviewr checkout");
  if(deployed) assert(["push","pull_request","merge_group","workflow_dispatch"].includes(event),
    "Missing or unrecognized CI event");
  const base=env.CI_BASE;
  if(!base && (!deployed || event==="workflow_dispatch")) return;
  assert.match(base||"",/^[0-9a-f]{40}$/,"Missing or invalid comparison base");
  if(/^0{40}$/.test(base)) {
    assert.equal(event,"push","Only a new branch can have a zero comparison base");
    return;
  }
  return base;
}

export function verifyEngines(pins,results,records) {
  const expected=["stable","candidate"].map((role,i)=>pins[i]+" "+results[role].engineSha256+"\n").join("");
  assert(records===expected,"The tested engines differ from the two installed revisions");
}

// R CMD check keeps test failures in a separate transcript. Only consult
// the private check folder created by dev/check.sh inside the runner temp.
export function packageLogs(log) {
  const match=/^Check records in (.+?\/(reviewr-check\.[A-Za-z0-9]{8}))\n/.exec(log);
  if(!match) return "";
  const root=join(realpathSync(tmpdir()),match[2]);
  if(!existsSync(match[1]) || realpathSync(match[1])!==root) return "";
  const tests="reviewr.Rcheck/tests/testthat.Rout";
  return ["check.log",tests+".fail",tests].map(name=>{
    const file=join(root,name);
    return lstatSync(file,{throwIfNoEntry:false})?.isFile() && realpathSync(file)===file
      ? readFileSync(file,"utf8") : "";
  }).join("\n");
}

// Only print trusted stage labels, fixed counters and tracked locations.
// Test output, titles, fixture contents and paths are private by default.
export function diagnose(log,scripts,cases=new Map()) {
  const markers=Object.values(stages).flat();
  const tests=new Set([...cases.values()].map(row=>row.file));
  const frames=new Set();
  let last="none";
  for(const line of log.split("\n")) {
    const marker=markers.find(value=>line.startsWith(value));
    if(marker) last=marker;
    const frame=/\/dev\/([\w-]+\.mjs):(\d{1,7}:\d{1,7})\b/.exec(line);
    if(frame && scripts.has(frame[1])) frames.add("see dev/"+frame[1]+":"+frame[2]);
    const shell=/^Failed at dev\/check\.sh:(\d{1,6})$/.exec(line);
    if(shell) frames.add("see dev/check.sh:"+shell[1]);
    if(/^Status: (OK|\d{1,5} (ERROR|WARNING|NOTE)s?(, \d{1,5} (ERROR|WARNING|NOTE)s?)*)$/.test(line) ||
       /^\[ FAIL \d{1,6} \| WARN \d{1,6} \| SKIP \d{1,6} \| PASS \d{1,8} \]$/.test(line))
      frames.add(line);
    const check=/^\* checking (package dependencies|installed package size|DESCRIPTION meta-information|dependencies in R code|R code for possible problems|examples|tests) \.\.\. (ERROR|WARNING|NOTE)$/.exec(line);
    if(check) frames.add(check[2]+" checking "+check[1]);
    const test=/\b(test-[\w.-]+\.R):(\d{1,6}(?::\d{1,6})?)\b/.exec(line);
    if(test && tests.has(test[1])) frames.add("see tests/testthat/"+test[1]+":"+test[2]);
    if(!line.startsWith("REVIEWR_CASE ")) {
      for(const [id] of line.matchAll(/\bRV\d+\b/g)) {
        if(cases.has(id) && (!test || cases.get(id).file===test[1])) frames.add("check "+id);
      }
    }
  }
  return ["last completed stage "+last,...frames];
}
