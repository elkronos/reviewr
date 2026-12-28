# Independent supervisor. The expected results and approval state stay outside
# all four throwaway workspaces. No output from repository code is a verdict.
args <- commandArgs(TRUE)
dir <- normalizePath(args[[1]],mustWork=TRUE)
request <- jsonlite::read_json(file.path(dir,"request.json"),simplifyVector=FALSE)
runner <- file.path(dirname(normalizePath(sub("^--file=","",grep("^--file=",commandArgs(),value=TRUE)[1]))),
                    "check-functions.R")
hash <- function(x) digest::digest(file=x,algo="sha256")
cancelled <- function() file.exists(file.path(dir,"cancel"))
execute <- function(side) {
  if (cancelled()) stop("cancel")
  box <- tempfile()
  if (!dir.create(box,mode="0700")) stop("workspace")
  on.exit(unlink(box,recursive=TRUE))
  box <- normalizePath(box)
  blocked <- c("/Users","/Volumes",dirname(box),dir)
  guard <- file.path(dir,"guard")
  writeLines("private",guard)
  if (!identical(readLines(guard),"private")) stop("guard")
  profile <- paste0(harnessr::ag_seatbelt_profile(box,deny_read=blocked),
                    "\n(allow file-read* (subpath ",encodeString(box,quote='"'),"))\n(deny process-fork)\n")
  if (!file.copy(runner,file.path(box,"check.R")) ||
      !identical(hash(file.path(box,"check.R")),request$engine$runner)) stop("runner")
  saveRDS(list(sources=request[[side]],cases=request$inputs,guard=guard),file.path(box,"inputs.rds"))
  home <- normalizePath(R.home())
  exec <- file.path(home,"bin","exec","R")
  if (!identical(hash(exec),request$engine$binary)) stop("engine")
  result <- processx::run("/usr/bin/sandbox-exec",c("-p",profile,exec,"--vanilla","--slave","-f","check.R"),
           env=c(HOME=box,TMPDIR=box,R_HOME=home,R_DEFAULT_PACKAGES="NULL",LANG="en_US.UTF-8",TZ="UTC"),
           wd=box,timeout=request$engine$timeout,error_on_status=FALSE)
  if (isTRUE(result$timeout)) stop("limit")
  if (result$status==41L) stop("unsupported")
  if (result$status!=0L || nzchar(result$stderr)) stop("runtime")
  lines <- strsplit(result$stdout,"\n",fixed=TRUE)[[1L]]
  lapply(lines,function(line) {
    x <- strsplit(line,"\t",fixed=TRUE)[[1L]]
    if (length(x)!=2L) stop("output")
    # Preserve all 17 significant digits. The JSON writer rounds doubles.
    value <- if (startsWith(x[2],"text:")) list(text=substring(x[2],6L)) else
      switch(x[2], "true"=TRUE, "false"=FALSE,"error"="error",list(number=x[2]))
    list(id=x[1],value=value)
  })
}

work <- function() {
  if (!identical(hash(file.path(dir,"request.json")),args[[2]])) stop("changed")
  if (!file.exists("/usr/bin/sandbox-exec") || Sys.info()[["sysname"]]!="Darwin") stop("platform")
  passes <- lapply(1:2,function(i) list(base=execute("base"),candidate=execute("candidate")))
  if (cancelled()) stop("cancel")
  list(passes=passes)
}
out <- tryCatch(work(),error=function(e) list(error=switch(conditionMessage(e),
  unsupported="Use supported functions and matching arguments. Every function in each R file needs a case.",
  platform="The restricted macOS runner is unavailable.",
  limit="A version ran past the time limit. Check for a loop that never ends.",
  cancel="Checks stopped.",changed="The input changed before the check.",
  "The isolated runner could not finish. Check the environment and retry.")))
out$request <- args[[2]]
tmp <- tempfile(tmpdir=dir)
jsonlite::write_json(out,tmp,auto_unbox=TRUE,digits=NA,null="null")
if (!file.rename(tmp,file.path(dir,"result.json"))) quit(status=1L)
