// Boundaries between the page, other pages and the local server. Runs last,
// because the final check stops the server.
import assert from "node:assert/strict";
import {createServer} from "node:http";
import {writeFileSync,rmSync} from "node:fs";
import {join} from "node:path";

export async function checkConnection({js,click,until,call,reload,resize,screenshot,url,tmp,server}) {
  // Another page in the same browser must not read or change a project.
  const listen=async page=>js("new Promise(done=>{const seen=[];let opened=false;"+
    "const w=new WebSocket("+JSON.stringify(page.replace(/^http/,"ws")+"/websocket/")+");"+
    'w.onopen=()=>{opened=true;w.send(JSON.stringify({method:"init",data:{".clientdata_url_search":""}}));};'+
    "w.onmessage=e=>seen.push(e.data);w.onclose=()=>done({opened,closed:true,text:seen.join()});"+
    "setTimeout(()=>done({opened,closed:false,text:seen.join()}),4000);})");
  const own=await listen(url);
  assert(own.opened && !own.closed && own.text.includes('"recent"'),"The app's own page must connect");
  const other=createServer((_,reply)=>{reply.setHeader("content-type","text/html");reply.end("<p>Another page</p>");});
  await new Promise(done=>other.listen(0,"127.0.0.1",done));
  try {
    await call("Page.navigate",{url:"http://127.0.0.1:"+other.address().port});
    await until('document.body?.innerText==="Another page"');
    const outside=await listen(url);
    assert.equal(outside.closed,true);
    assert.doesNotMatch(outside.text,/"recent"|"opened"|"home"/);
  } finally {other.close();}
  await call("Page.navigate",{url});
  await until('window.Shiny?.shinyapp?.isConnected() && !!document.getElementById("project")');
  console.log("PASS  a page from another address cannot open a session");
}
