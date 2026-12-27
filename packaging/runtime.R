# Bootstrap for the private macOS installation. A diagnostic is built from
# a fixed set of checks. Never dump environment variables, paths or errors.
options(repos=NULL)
args <- commandArgs(TRUE)
action <- if (length(args)) args[1] else "check"
version <- function(path) {
  x <- tryCatch(read.dcf(file.path(path,"DESCRIPTION"),fields="Version")[1,1],
                error=function(e) NA_character_)
  if (is.na(x) || !grepl("^[0-9]+([.-][0-9]+){1,5}$",x)) "missing" else unname(x)
}
require_ok <- function(ok,message) {
  if (!isTRUE(ok)) {
    cat(message,"\n")
    stop("Check failed.")
  }
}
installed <- file.exists("installed.lock")
private_library <- function(path) {
  path <- normalizePath(path,mustWork=TRUE)
  .libPaths(path,include.site=FALSE)
  Sys.setenv(R_LIBS=path,R_LIBS_USER="NULL",R_LIBS_SITE="NULL")
}
# Compare the runtime, including libraries brought in by other packages.
# Keep a single exact harnessr selection after installing.
preflight <- function() {
  expected <- strsplit(readLines("packages.lock")," ",fixed=TRUE)
  versions <- vapply(expected,function(x) x[2],"")
  names(versions) <- vapply(expected,function(x) x[1],"")
  require_ok(!anyDuplicated(names(versions)) && "harnessr" %in% names(versions) &&
    all(grepl("^[0-9.|-]+$",versions)) &&
    all(grepl("^[A-Za-z][A-Za-z0-9.]*$",names(versions))),"Check the package list.")
  require_ok(installed==dir.exists("library"),"The private installation is incomplete.")
  revision <- readLines("REVISION")
  require_ok(length(revision)==1L && grepl("^[0-9a-f]{40}$",revision),"Check the source revision.")
  app <- version(".")
  require_ok(app!="missing","Check the reviewr descriptor.")
  cat("reviewr",app,"\n")
  if (installed) {
    private_library("library")
    versions["reviewr"] <- app
    selected <- readLines("installed.lock")
    require_ok(length(selected)==1L && selected %in% strsplit(versions["harnessr"],"|",fixed=TRUE)[[1]],
               "Check the installed harnessr version.")
    versions["harnessr"] <- selected
    options(reviewr.installation=paste0("-",revision,"-",selected))
  }
  supported <- identical(Sys.info()[["sysname"]],"Darwin") &&
    identical(R.version$arch,"aarch64") && as.character(getRversion())=="4.6.1"
  cat("R",as.character(getRversion()),if (supported) "on macOS arm64" else "outside candidate platform","\n")
  paths <- vapply(names(versions),function(pkg) {
    if (installed) return(file.path("library",pkg))
    found <- find.package(pkg,quiet=TRUE)
    if (length(found)) found[1] else ""
  },"")
  actual <- vapply(paths,function(path) if(nzchar(path)) version(path) else "missing","")
  ok <- mapply(function(value,expected) value %in% strsplit(expected,"|",fixed=TRUE)[[1]],
               actual,versions,USE.NAMES=TRUE)
  cat("harnessr",actual[["harnessr"]],"\n")
  for (pkg in names(versions)[!ok])
    cat("Check",pkg,"found",actual[[pkg]],"need",versions[[pkg]],"\n")
  sqlite <- Sys.which("sqlite3")
  json <- nzchar(sqlite) && identical(system2(sqlite,c("-batch","-safe","-init","/dev/null",":memory:"),
    input="SELECT json_valid('{}');",stdout=TRUE,stderr=FALSE),"1")
  git <- nzchar(Sys.which("git"))
  sandbox <- file.access("/usr/bin/sandbox-exec",1L)==0L
  cat("SQLite JSON and safe mode",if(json) "available" else "missing","\n")
  cat("Git",if(git) "available" else "missing","\n")
  cat("Isolated patch runner",if(sandbox) "present" else "unavailable","\n")
  require_ok(supported && all(ok) && json && git,
    "Use the tested Mac and R package versions in RELEASE.md. No downloads were attempted.")
  require_ok(identical(pdftools::poppler_config()$version,"26.08.0"),
             "Use the tested Poppler version in RELEASE.md.")
  cat("Poppler 26.08.0\n")
  if (installed) {
    require_ok(requireNamespace("reviewr",quietly=TRUE) &&
      identical(find.package("reviewr"),normalizePath("library/reviewr")) &&
      requireNamespace("harnessr",quietly=TRUE) &&
      identical(find.package("harnessr"),normalizePath("library/harnessr")),
      "The private installation could not be loaded.")
  }
  cat("Package versions match. Offline mode only.\n")
  list(paths=paths,app=app,engine=actual[["harnessr"]])
}

install <- function(setup) {
  require_ok(!installed && length(args)<=2L,"Run Install from the original bundle.")
  revision <- readLines("REVISION")
  parent <- if(length(args)==2L) path.expand(args[2]) else path.expand("~/Applications/reviewr")
  if (!dir.exists(parent)) dir.create(parent,recursive=TRUE,mode="0700")
  parent <- normalizePath(parent,mustWork=TRUE)
  require_ok(!grepl(":",parent,fixed=TRUE),"Choose a folder without a colon.")
  name <- paste("reviewr",setup$app,substr(revision,1,7),setup$engine,sep="-")
  final <- file.path(parent,name)
  require_ok(!file.exists(final) && !isTRUE(nzchar(Sys.readlink(final),keepNA=TRUE)),
             "This build already exists. Keep it or choose a different installation folder.")
  stage <- tempfile(".install-",parent)
  require_ok(dir.create(stage,mode="0700"),"Cannot create the installation folder.")
  on.exit(unlink(stage,recursive=TRUE,expand=FALSE))
  lib <- file.path(stage,"library")
  require_ok(dir.create(lib,mode="0700"),"Cannot create the private R library.")
  # Copy only the required installed packages, on this machine. Never update
  # a shared R library or include third-party binaries in a published archive.
  for (pkg in names(setup$paths)) {
    src <- setup$paths[[pkg]]
    require_ok(file.copy(src,lib,recursive=TRUE) &&
               identical(version(file.path(lib,pkg)),version(src)),
               "Cannot copy a required R package. Check free space and permissions.")
  }
  files <- c("Open reviewr.command","Check reviewr.command","runtime.R",
             "DESCRIPTION","REVISION","LICENSE","NEWS.md","RELEASE.md","GUIDE.md","packages.lock")
  require_ok(all(file.copy(files,stage)),"Cannot copy the launcher and guides.")
  private_library(lib)
  pkg <- paste0("reviewr_",setup$app,".tar.gz")
  log <- tempfile()
  on.exit(unlink(log,expand=FALSE),add=TRUE)
  code <- system2(file.path(R.home("bin"),"R"),
    c("CMD","INSTALL","--no-multiarch","-l",shQuote(lib),shQuote(pkg)),stdout=log,stderr=log)
  require_ok(code==0L,"The R package did not install. Check the local dependencies and free space.")
  writeLines(setup$engine,file.path(stage,"installed.lock"))
  old <- setwd(stage)
  result <- tryCatch(system2(file.path(R.home("bin"),"Rscript"),
     c("--vanilla","runtime.R","check")),finally=setwd(old))
  require_ok(result==0L,"The staged installation did not pass its checks.")
  require_ok(!file.exists(final) && file.rename(stage,final),"Cannot publish this build. Earlier versions are intact.")
  cat("Installed",name,"\nOpen its Open reviewr.command file to begin.\n")
}

main <- function() {
  setup <- preflight()
  if (action=="check") return(invisible())
  if (action=="install") return(install(setup))
  require_ok(installed,"Install reviewr first.")
  if (action=="restore") {
    original <- length(args)==4L && identical(args[4],"--original")
    require_ok(length(args)==3L || original,"Supply a backup, destination and optionally --original.")
    restore <- getFromNamespace("restore_project","reviewr")
    restore(normalizePath(args[2],mustWork=TRUE),path.expand(args[3]),original=original)
    cat("Restored a separate project. The backup is unchanged.\n")
    return(invisible())
  }
  require_ok(action=="open","Unknown command.")
  port <- as.integer(args[2])
  require_ok(!is.na(port) && port>=1024L && port<=65535L,"Choose a valid local port.")
  reviewr::run_reviewr(port=port,launch.browser=!identical(args[3],"--no-browser"))
}
# Keep diagnostic output independent of user data or dependency error text.
if (action=="open") main() else tryCatch(suppressWarnings(suppressMessages(main())),error=function(e) {
  cat("Operation could not finish. See RELEASE.md for recovery instructions.\n")
  quit(save="no",status=1L)
})
