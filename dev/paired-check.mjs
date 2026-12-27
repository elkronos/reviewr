// Keep package checks concurrent, then give each browser the machine to
// itself. The second shell waits on a private pipe, never a stale lock file.
import {spawn} from "node:child_process";
import {successful} from "./release-evidence.mjs";

export async function runCheck(args,cwd,env,log,after) {
  const stdio=["ignore",log,log];
  if(after) {
    stdio.push("pipe");
    env={...env,REVIEWR_WAIT_BROWSER:"1"};
  }
  const child=spawn("bash",args,{cwd,env,stdio});
  let pipeError;
  if(after) {
    const gate=child.stdio[3];
    gate.on("error",error=>{pipeError=error;gate.destroy();});
    const release=()=>{if(gate.writable) gate.end("browser\n");};
    // A failed first check must still let the other finish its full suite.
    after.then(release,release);
  }
  await new Promise((resolve,reject)=>{
    child.once("error",reject);
    child.once("close",(code,signal)=>{
      try {
        successful(code,signal);
        if(pipeError) throw pipeError;
        resolve();
      } catch(error) { reject(error); }
    });
  });
}
