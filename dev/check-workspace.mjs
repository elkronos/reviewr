// Run against the installed, recovered practice workspace on loopback only.
import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import {mkdtempSync,readFileSync,rmSync,writeFileSync} from "node:fs";
import {join} from "node:path";
import {tmpdir} from "node:os";
import {setTimeout as wait} from "node:timers/promises";
import {chromePipe} from "./chrome-pipe.mjs";

export async function recoveredWindow(url,folder,output) {
  const copy=JSON.parse(readFileSync(join(folder,"recovered.json"))).id;
  const project=readFileSync(join(folder,"projects","last"),"utf8").trim();
  const tmp=mkdtempSync(join(tmpdir(),"reviewr-recovery-"));
  // The installer uses a synthetic HOME for R and its projects. On macOS
  // passing that HOME to Chrome can stall even a loopback navigation.
  // Give the browser its own empty profile and only its launch settings.
  const env=Object.fromEntries(["PATH","TMPDIR","LANG"].filter(k=>k in process.env)
    .map(k=>[k,process.env[k]]));
  const chrome=spawn(process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    ["--headless","--disable-background-networking","--disable-sync","--no-first-run","--disable-extensions",
     "--remote-debugging-pipe","--user-data-dir="+tmp],{env,stdio:["ignore","ignore","ignore","pipe","pipe"]});
  let session;
  const {call,connect,errors,windows}=chromePipe(chrome,()=>session);
  async function inspect(expression) {
    const data=await call("Runtime.evaluate",{expression,returnByValue:true});
    if (data.exceptionDetails) throw Error(data.exceptionDetails.text);
    return data.result.value;
  }
  async function until(expression) {
    for(let i=0;i<180;i++) {
      if (await inspect(expression)) return;
      await wait(100);
    }
    throw Error("Recovered workspace did not reach "+expression);
  }
  try {
    session=await connect();
    await call("Runtime.enable");
    await call("Page.enable");
    await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,mobile:false,deviceScaleFactor:1});
    await call("Page.navigate",{url});
    await until('document.querySelector("#open-claim-1") && window.Shiny?.shinyapp?.isConnected()');
    assert.equal(await inspect("document.title"),"Recovered copy | reviewr");
    assert.match(await inspect('document.querySelector("#recovered").innerText'),/Recovered copy.*\d\d:\d\d:\d\d/);
    assert.equal(await inspect('document.querySelector("meta[name=reviewr-recovery]").content'),copy);
    assert.equal(await inspect('document.querySelector("#recovered")?.offsetHeight>0 && document.documentElement.scrollWidth<=innerWidth'),true);
    writeFileSync(join(output,"recovered.png"),Buffer.from((await call("Page.captureScreenshot",{format:"png"})).data,"base64"));
    await inspect('document.querySelector("#open-claim-1").click()');
    await until('document.querySelector("#note")?.value==="Preserve my decision"');
    await inspect('document.querySelector("#note").value="Recovered edit";document.querySelector("#note").dispatchEvent(new Event("input",{bubbles:true}))');
    await until('!document.querySelector("#save").disabled');
    await inspect('document.querySelector("#save").click()');
    await until('document.querySelector(".review-actions")?.textContent.includes("Saved locally")');
    await until('localStorage.getItem("reviewr.place.v1.'+copy+'.'+project+'")');
    assert.equal(await inspect('localStorage.getItem("reviewr.place.v1.'+project+'")'),null);
    const time=await inspect("performance.timeOrigin");
    await call("Page.reload");
    await until('performance.timeOrigin!=='+time+' && document.querySelector("#note")?.value==="Recovered edit"');
    assert.deepEqual(errors,[]);
    assert.equal(windows.length,0);
  } finally {
    chrome.kill();
    await wait(300);
    rmSync(tmp,{recursive:true,force:true,maxRetries:3});
  }
}
