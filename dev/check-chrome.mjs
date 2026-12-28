// Test startup, process loss and command deadlines without a network or a browser.
import assert from "node:assert/strict";
import {EventEmitter} from "node:events";
import {PassThrough} from "node:stream";
import {setTimeout as wait} from "node:timers/promises";
import {chromeLaunch,chromePipe} from "./chrome-pipe.mjs";

{
  const env={PATH:"bin",LANG:"C",TMPDIR:"tmp",HOME:"disposable",R_LIBS:"library",PRIVATE:"omit"};
  for(const system of ["darwin","linux"]) for(const offline of [true,false]) {
    const launch=chromeLaunch("empty profile",{offline},system,env);
    assert(launch.args.includes("--user-data-dir=empty profile"));
    assert.equal(launch.args.includes("--host-resolver-rules=MAP * ~NOTFOUND"),offline);
    assert.equal(launch.args.includes("--use-mock-keychain"),system==="darwin");
    assert(!launch.args.includes("--disable-frame-rate-limit"));
    const bench=chromeLaunch("empty profile",{benchmark:true},system,env);
    assert(bench.args.includes("--disable-frame-rate-limit"));
    assert.deepEqual(bench.env,launch.env);
    assert.deepEqual(launch.env,{PATH:"bin",LANG:"C",TMPDIR:"tmp",...(system==="linux"?{HOME:env.HOME}:{})});
  }
  console.log("PASS  disposable browser profiles, macOS mock keychain and isolated launch environment");
}

function fixture(startupMs=5000) {
  const chrome=new EventEmitter(),requests=[];
  const input=new PassThrough(),output=new PassThrough();
  chrome.stdio=[null,null,null,input,output];
  const page={};
  const pipe=chromePipe(chrome,()=>page.session,{startupMs,commandMs:20});
  input.on("data",chunk=>requests.push(JSON.parse(chunk.toString().slice(0,-1))));
  function reply(method,result) {
    const msg=requests.shift();
    assert.equal(msg.method,method);
    output.write(JSON.stringify({id:msg.id,result})+"\0");
    return msg;
  }
  return {chrome,pipe,requests,page,reply};
}

{
  const {pipe,requests,page,reply}=fixture();
  const start=pipe.connect();
  await wait(50); // A cold launch outlasts the normal command deadline.
  reply("Browser.getVersion",{product:"Chrome test double"});
  await Promise.resolve();
  reply("Target.createTarget",{targetId:"tab"});
  await Promise.resolve();
  assert.equal(reply("Target.attachToTarget",{sessionId:"first"}).params.targetId,"tab");
  page.session=await start;
  assert.equal(page.session,"first");
  await assert.rejects(pipe.call("Page.reload"),/Page.reload did not respond/);
  assert.equal(requests.length,1,"A slow command must never be replayed");
  assert.equal(reply("Page.reload",{}).sessionId,"first");
  page.session="second";
  const next=pipe.call("Runtime.enable");
  assert.equal(reply("Runtime.enable",{ok:true}).sessionId,"second");
  assert.deepEqual(await next,{ok:true});
}
{
  const {chrome,pipe}=fixture();
  const connecting=pipe.connect();
  chrome.emit("exit",17,null);
  await assert.rejects(connecting,/exit code 17/);
  await assert.rejects(pipe.call("Browser.close"),/exit code 17/);
}
{
  const {chrome,pipe}=fixture();
  const connecting=pipe.connect();
  chrome.emit("error",new Error("Browser unavailable"));
  await assert.rejects(connecting,/Browser unavailable/);
}
{
  const {pipe,requests}=fixture(25);
  await assert.rejects(pipe.connect(),/Browser.getVersion did not respond/);
  assert.deepEqual(requests.map(r=>r.method),["Browser.getVersion"]);
}
{
  const {chrome,pipe}=fixture();
  const connecting=pipe.connect();
  chrome.stdio[4].end();
  await assert.rejects(connecting,/closed its response pipe/);
}
console.log("PASS  delayed and stalled Chrome startup, command deadline, late reply, session switch and early exit");
