import assert from "node:assert/strict";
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

// Only print trusted stage labels and positions in known development files.
// Test output, titles, fixture contents and paths are private by default.
export function diagnose(log,scripts) {
  const markers=Object.values(stages).flat();
  const frames=new Set();
  let last="none";
  for(const line of log.split("\n")) {
    const marker=markers.find(value=>line.startsWith(value));
    if(marker) last=marker;
    const frame=/\/dev\/([\w-]+\.mjs):(\d{1,7}:\d{1,7})\b/.exec(line);
    if(frame && scripts.has(frame[1])) frames.add("see dev/"+frame[1]+":"+frame[2]);
  }
  return ["last completed stage "+last,...frames];
}
