import {spawn} from "node:child_process";

// Chrome tries to open the login keychain even with an empty profile.
// A headless test must never need someone to answer a macOS prompt.
export function chromeLaunch(profile,{offline=false,benchmark=false}={},system=process.platform,source=process.env) {
  const mac=system==="darwin";
  const keys=mac ? ["PATH","TMPDIR","LANG"] : ["PATH","TMPDIR","LANG","HOME"];
  const env=Object.fromEntries(keys.filter(k=>k in source).map(k=>[k,source[k]]));
  const args=["--headless","--disable-sync","--disable-background-networking",
    "--no-first-run","--no-default-browser-check","--disable-extensions","--remote-debugging-pipe",
    "--user-data-dir="+profile];
  if(mac) args.push("--use-mock-keychain");
  // A virtual display can throttle frame delivery independently of the app.
  // The CI walkthrough paces input and checks real frames in check-acceptance.
  if(benchmark) args.push("--disable-backgrounding-occluded-windows","--disable-renderer-backgrounding",
    "--disable-background-timer-throttling","--disable-frame-rate-limit");
  else args.push("--disable-gpu");
  if(offline) args.push("--host-resolver-rules=MAP * ~NOTFOUND");
  return {args,env};
}

export function startChrome(profile,options) {
  const {args,env}=chromeLaunch(profile,options);
  return spawn(process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    args,{env,stdio:["ignore","ignore","ignore","pipe","pipe"]});
}

// The first connection includes a cold browser launch and renderer startup.
// Bound them separately from ordinary commands. Never replay a test action.
export function chromePipe(chrome,session,{startupMs=60000,commandMs=8000}={}) {
  let ticket=0,buffer="",failure;
  const pending=new Map(),errors=[],windows=[];
  const input=chrome.stdio[3],output=chrome.stdio[4];
  function stop(reason) {
    if(failure) return;
    failure=reason;
    for(const task of pending.values())task.reject(reason);
    pending.clear();
  }
  chrome.once("error",stop);
  chrome.once("exit",(code,signal)=>stop(new Error("Chrome stopped with "+(signal||"exit code "+code))));
  input.on("error",stop);
  output.on("error",stop);
  output.once("end",()=>stop(new Error("Chrome closed its response pipe")));
  output.setEncoding("utf8").on("data",chunk=>{
    const parts=(buffer+chunk).split("\0");
    buffer=parts.pop();
    for(const item of parts) {
      const v=JSON.parse(item);
      if(v.method==="Page.windowOpen") windows.push(v.sessionId);
      if(v.method==="Runtime.exceptionThrown") {
        errors.push(v.params.exceptionDetails.exception||v.params.exceptionDetails.text);
        console.error(JSON.stringify(v.params.exceptionDetails).slice(0,600));
      }
      const task=pending.get(v.id);
      if(!task)continue;
      pending.delete(v.id);
      if(v.error)task.reject(new Error(v.error.message));
      else task.resolve(v.result);
    }
  });
  function call(method,params={},limit=commandMs) {
    if(failure)return Promise.reject(failure);
    return new Promise((resolve,reject)=>{
      const id=++ticket;
      const timer=setTimeout(()=>{
        pending.delete(id);
        reject(new Error(method+" did not respond within "+limit+" ms"));
      },limit);
      pending.set(id,{
        resolve:value=>{clearTimeout(timer);resolve(value);},
        reject:reason=>{clearTimeout(timer);reject(reason);}
      });
      input.write(JSON.stringify({id,sessionId:session(),method,params})+"\0");
    });
  }
  async function connect() {
    const start=performance.now();
    const remaining=()=>Math.max(1,Math.ceil(startupMs-(performance.now()-start)));
    const {product}=await call("Browser.getVersion",{},remaining());
    const {targetId}=await call("Target.createTarget",{url:"about:blank"},remaining());
    const {sessionId}=await call("Target.attachToTarget",{targetId,flatten:true},remaining());
    console.log(product,"connected in",Math.round(performance.now()-start),"ms");
    return sessionId;
  }
  return {call,connect,errors,windows};
}
