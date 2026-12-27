// Start the installed package twice in a disposable home. No external browser.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {once} from "node:events";
import {createServer} from "node:net";
import {readFileSync} from "node:fs";
import {setTimeout as wait} from "node:timers/promises";
const dir=process.argv[2];
const read=name=>readFileSync(dir+"/"+name,"utf8").trim();
const scope="reviewr-default-projects-"+read("REVISION")+"-"+read("installed.lock");
const version=read("DESCRIPTION").match(/^Version: (.+)$/m)[1];
async function session(checkContention=false) {
  const socket=createServer();
  socket.listen(0,"127.0.0.1");
  await once(socket,"listening");
  const {port}=socket.address();
  await new Promise(resolve=>socket.close(resolve));
  const server=spawn("Rscript",["--vanilla","runtime.R","open",String(port),"--no-browser"],{cwd:dir});
  const exit=once(server,"exit");
  let ready=false;
  server.stderr.on("data",line=>{if(String(line).includes("Listening on")) ready=true;});
  try {
    for(let i=0;i<200 && !ready && server.exitCode===null;i++) await wait(100);
    assert(ready,"Installed server did not start");
    const response=await fetch("http://127.0.0.1:"+port+"/",{signal:AbortSignal.timeout(10000)});
    assert.equal(response.status,200);
    const page=await response.text();
    assert(page.includes('data-reviewr-build="'+version+'"'));
    assert(page.includes('content="'+scope+'"'));
    assert(page.includes("<title>reviewr | Evidence workspace</title>"));
    if(checkContention) {
      const other=spawn("Rscript",["--vanilla","runtime.R","open",String(port),"--no-browser"],{cwd:dir});
      let message="";
      other.stderr.on("data",chunk=>{message+=String(chunk);});
      const [code]=await once(other,"close");
      assert.notEqual(code,0);
      assert.match(message,/Cannot reserve this projects folder/);
      assert.equal((await fetch(response.url,{signal:AbortSignal.timeout(10000)})).status,200);
    }
  } finally {
    if(server.exitCode===null) server.kill("SIGTERM");
    await exit;
  }
}
await session(true);
await session();
console.log("PASS  installed loopback page, launcher identity and clean restart");
