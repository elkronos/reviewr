// Run a complete, offline pair against a single local build. Keep the logs
// private. A complete receipt is never a publication or spending decision.
import assert from "node:assert/strict";
import {spawn,execFileSync} from "node:child_process";
import {once} from "node:events";
import {closeSync,copyFileSync,cpSync,existsSync,mkdirSync,mkdtempSync,openSync,readFileSync,
  realpathSync,renameSync,rmSync,writeFileSync} from "node:fs";
import {basename,dirname,join,resolve,sep} from "node:path";
import {tmpdir} from "node:os";
import {fileURLToPath,pathToFileURL} from "node:url";
import {digest,read,files,manifest,preserves,review} from "./release-evidence.mjs";
import {runCheck} from "./paired-check.mjs";

process.umask(0o077);
const root=realpathSync(fileURLToPath(new URL("../",import.meta.url)));
process.chdir(root);
const baseline="2010fcd95e67b8260f1b4e330b526e23bf3474b2";
const keys=["HOME","PATH","USER","LOGNAME","LANG","LC_ALL","TZ","TMPDIR","CHROME"];
const env=Object.fromEntries(keys.filter(k=>k in process.env).map(k=>[k,process.env[k]]));
Object.assign(env,{R_PROFILE_USER:"/dev/null",R_ENVIRON_USER:"/dev/null",GIT_NO_LAZY_FETCH:"1",
  GIT_TERMINAL_PROMPT:"0",NOT_CRAN:"true",_R_CHECK_SYSTEM_CLOCK_:"false",
  _R_CHECK_CRAN_INCOMING_:"false",_R_CHECK_CRAN_INCOMING_REMOTE_:"false",
  _R_CHECK_CRAN_STATUS_SUMMARY_:"false",_R_CHECK_CRAN_INCOMING_SKIP_DOI_CHECKS_:"true",
  R_DEFAULT_INTERNET_TIMEOUT:"1",no_proxy:"127.0.0.1,localhost",NO_PROXY:"127.0.0.1,localhost"});
for (const key of ["http_proxy","https_proxy","all_proxy"])
  env[key]=env[key.toUpperCase()]="http://127.0.0.1:9";
const exec=(cmd,args,opts={})=>execFileSync(cmd,args,{env,encoding:"utf8",...opts});
const git=(...args)=>exec("git",args).trimEnd();
const commit=git("rev-parse","HEAD");
const version=read(root,"DESCRIPTION").toString().match(/^Version: ([\d.]+)$/m)[1];
const tarname="reviewr_"+version+".tar.gz";
const prepared="Offline installer";
const engines=read(root,"packaging/packages.lock").toString().match(/^harnessr ([\d.]+)\|([\d.]+)$/m).slice(1);
assert.notEqual(engines[0],engines[1]);
const roles=["stable","candidate"];
const args=process.argv.slice(2);
const ci=args[0]==="--ci" || args[0]==="--verify-ci";
const arch=process.arch==="arm64"?"arm64":"x86_64";
if(ci) assert(["arm64","x64"].includes(process.arch),"Unsupported Mac architecture");
const filename="reviewr-"+version+"-macOS-"+(ci?"ci-"+arch:"arm64")+".zip";
const verify=args[0]==="--verify" || args[0]==="--verify-ci";
if(ci || verify) args.shift();
assert(args.length===(verify?1:3) && !args[0].startsWith("--"),
  "Use node dev/release.mjs [--ci] OUT STABLE_LIBRARY DEVELOPMENT_LIBRARY or --verify[-ci] OUT");
if(ci) Object.assign(env,{R_LIBS_USER:"NULL",R_LIBS_SITE:"NULL",REVIEWR_CI:"1"});
const out=resolve(args[0]);
const receipt=join(out,ci?"ci.json":"release.json");
const artifact=join(out,filename);
const expected=manifest(read(root,"dev/required-cases.txt").toString());
preserves(manifest(git("show",baseline+":dev/required-cases.txt")),expected);
function source() {
  assert.equal(git("rev-parse","HEAD"),commit,"Revision changed during checks");
  assert.equal(git("status","--porcelain"),"","Use a clean commit");
  const names=git("ls-files","-z").split("\0").filter(Boolean);
  return names.map(name=>digest(readFileSync(name))+"  "+name+"\n").sort().join("");
}
const initial=source();

function inspect(expectedZip) {
  assert.equal(source(),initial,"Source changed");
  const zip=digest(read(out,filename));
  assert.equal(zip,expectedZip,"Archive differs from the tested ZIP");
  assert.equal(read(out,filename+".sha256").toString(),zip+"  "+filename+"\n");
  const extract=name=>exec("/usr/bin/unzip",["-p",artifact,filename.slice(0,-4)+"/"+name],{encoding:"buffer"});
  assert.equal(extract("REVISION").toString().trim(),commit);
  const tar=digest(extract(tarname));
  // A CI build captures that runner's dependencies. Only the checked-in
  // runtime and package locks can qualify a normal release candidate.
  const platform=extract("platform.lock");
  if(ci) {
    const pin=platform.toString().match(/^Scope: ci\nArch: (aarch64|x86_64)\nPoppler: [0-9.]+\n$/);
    assert.equal(pin?.[1],arch==="arm64"?"aarch64":"x86_64","Wrong CI platform lock");
  }
  else {
    assert.match(platform.toString(),/^Scope: release\nPoppler: [0-9.]+\n$/);
    assert.deepEqual(platform,read(root,"packaging/platform.lock"));
    assert.deepEqual(extract("packages.lock"),read(root,"packaging/packages.lock"));
  }
  const receipt={format:1,status:"passed",scope:ci?"ci":"offline",commit,baseline,version,
    sourceSha256:digest(initial),archive:filename,zipSha256:zip,packageSha256:tar,checks:{}};
  for(const [index,role] of roles.entries()) {
    receipt.checks[role]=review(join(out,role),{commit,zip,tar,engine:engines[index],source:initial,expected,timed:!ci});
  }
  const {stable,candidate}=receipt.checks;
  assert.equal(stable.records["cases.csv"],candidate.records["cases.csv"],"Unequal individual test results");
  assert.notEqual(stable.engineSha256,candidate.engineSha256,"The same harnessr code was selected twice");
  const local=join(out,prepared);
  for (const line of extract("SHA256SUMS").toString().trimEnd().split("\n")) {
    const match=/^([a-f0-9]{64})  ([\w. -]+)$/.exec(line);
    assert(match && digest(read(local,match[2]))===match[1],"The private installer differs from the archive");
  }
  assert.equal(digest(read(local,"library.sha256")),stable.records["library.sha256"]);
  exec("Rscript",["--vanilla","runtime.R","check"],{cwd:local,env:{...env,R_LIBS:"NULL",R_LIBS_USER:"NULL",R_LIBS_SITE:"NULL"}});
  return receipt;
}

async function check(index,work,library,zip,after) {
  const role=roles[index],cwd=join(work,role),dest=join(out,role);
  mkdirSync(dest);
  exec("git",["clone","--quiet","--no-hardlinks",root,cwd]);
  const log=join(dest,"run.log");
  const fd=openSync(log,"wx");
  console.log("Starting",role,"with harnessr",engines[index]);
  try {
    const selected={...env,R_LIBS:library};
    const chosen=exec("Rscript",["--vanilla","-e",
      'cat(normalizePath(find.package("harnessr")),as.character(packageVersion("harnessr")),sep="\\n")'],
      {cwd,env:selected}).trim();
    assert.equal(chosen,realpathSync(join(library,"harnessr"))+"\n"+engines[index],
      "Incorrect library for "+role);
    await runCheck(["dev/check.sh","--release",artifact,zip],cwd,selected,fd,after);
  } finally {closeSync(fd);}
  const line=readFileSync(log,"utf8").split("\n")[0];
  assert(line.startsWith("Check records in "));
  const d=line.slice("Check records in ".length);
  const pkg=join(d,"bundle",filename.slice(0,-4));
  assert.equal(digest(read(join(d,"bundle"),filename)),zip);
  const tar=digest(read(d,tarname));
  assert.equal(digest(read(pkg,tarname)),tar);
  writeFileSync(join(dest,"archive.sha256"),zip+"\n");
  writeFileSync(join(dest,"package.sha256"),tar+"\n");
  for(const file of files) {
    if (["run.log","archive.sha256","package.sha256"].includes(file)) continue;
    const src=file==="testthat.Rout"?"reviewr.Rcheck/tests/testthat.Rout":
      file==="library.sha256"?join(prepared,file):file;
    copyFileSync(join(d,src),join(dest,file));
  }
  for(const name of ["version-mismatch","large-project","confirmed-stop","source-320","recovered",
    "compare-passages","compare-phone","find-papers","find-phone","find-large"])
    copyFileSync(join(d,name+".png"),join(dest,name+".png"));
  if(role==="stable") cpSync(join(d,prepared),join(out,prepared),{recursive:true,errorOnExist:true,force:false});
  console.log("Completed",role,"checks.");
}

async function run() {
  const parent=realpathSync(dirname(out));
  assert(!(parent+sep).startsWith(root+sep),"Choose a folder outside the checkout");
  const libraries=args.slice(1).map(arg=>realpathSync(arg));
  assert(!libraries.some(p=>/[:*?[\]\\]/.test(p)),"Choose R library paths without pattern characters");
  for(const [i,library] of libraries.entries()) {
    const descriptor=read(join(library,"harnessr"),"DESCRIPTION").toString();
    assert.equal(descriptor.match(/^Version: (.+)$/m)?.[1],engines[i],"Wrong version for "+roles[i]);
  }
  // Bind the macOS idle-sleep assertion to this process, including on
  // unexpected exit. Keep display sleep and every test deadline unchanged.
  const awake=spawn("/usr/bin/caffeinate",["-i","-w",String(process.pid)],{env,stdio:"ignore"});
  await once(awake,"spawn");
  awake.unref();
  console.log("Preventing idle sleep during checks. Keep the Mac lid open.");
  mkdirSync(out);
  const work=mkdtempSync(join(tmpdir(),"reviewr-release-"));
  try {
    // A local, empty package index keeps package checks independent of CRAN.
    const repo=join(work,"repo");
    mkdirSync(join(repo,"src/contrib"),{recursive:true});
    writeFileSync(join(repo,"src/contrib/PACKAGES"),"");
    env.R_REPOSITORIES=join(work,"repositories");
    writeFileSync(env.R_REPOSITORIES,"menu_name\tURL\tdefault\tsource\twin.binary\tmac.binary\nCRAN\tCRAN\t"+
      pathToFileURL(repo).href+"\tTRUE\tTRUE\tTRUE\tTRUE\n");
    const build=join(work,"bundle");
    exec("bash",["dev/build-offline.sh",build,...(ci?["--ci"]:[])],{env:{...env,R_LIBS:libraries[0]}});
    for(const f of [filename,filename+".sha256","build.log"]) copyFileSync(join(build,f),join(out,f));
    const zip=digest(read(out,filename));
    console.log("Testing",commit,"ZIP",zip);
    const first=check(0,work,libraries[0],zip);
    const results=await Promise.allSettled([first,check(1,work,libraries[1],zip,first)]);
    for(const [i,result] of results.entries())if(result.status!=="fulfilled")
      console.error(roles[i],"did not complete. Check its run.log.",result.reason.message);
    assert(results.every(x=>x.status==="fulfilled"),"Incomplete checks. No release receipt.");
    const result=inspect(zip);
    assert(awake.exitCode===null && awake.signalCode===null,"The idle-sleep hold ended early.");
    writeFileSync(receipt+".pending",JSON.stringify(result,null,2)+"\n",{flag:"wx"});
    renameSync(receipt+".pending",receipt);
    console.log("PASS  both offline configurations. Private records in",out);
  } finally {rmSync(work,{recursive:true,force:true});}
}
if(verify) {
  const recorded=JSON.parse(read(out,basename(receipt)));
  assert.deepEqual(inspect(recorded.zipSha256),recorded,"Check evidence differs from the recorded result");
  console.log("PASS  source, archive, both configurations and the private installer match the receipt");
} else await run();
