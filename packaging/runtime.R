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
prepared <- !installed && (file.exists("library.sha256") || file.exists("local-packages"))
lib <- if (installed) "library" else "local-packages"
private_library <- function(path) {
  path <- normalizePath(path,mustWork=TRUE)
  # R expands library paths as globs, including the R_LIBS of a child.
  literal <- gsub("([][*?\\\\])","\\\\\\1",path)
  .libPaths(literal,include.site=FALSE)
  require_ok(identical(.libPaths()[1],path),"Cannot select the private library.")
  Sys.setenv(R_LIBS=literal,R_LIBS_USER="NULL",R_LIBS_SITE="NULL")
}
# Compare the runtime, including libraries brought in by other packages.
# Keep a single exact harnessr selection after installing.
preflight <- function() {
  app <- version(".")
  require_ok(app!="missing","Check the reviewr descriptor.")
  verify_files(".",bundle_files(app,installed,prepared))
  platform <- read.dcf("platform.lock")
  require_ok(nrow(platform)==1L && platform[1,"Scope"] %in% c("release","ci"),"Check the platform lock.")
  ci <- platform[1,"Scope"]=="ci"
  arch <- if (ci) unname(platform[1,"Arch"]) else "aarch64"
  require_ok(identical(Sys.info()[["sysname"]],"Darwin") && arch %in% c("aarch64","x86_64") &&
             identical(R.version$arch,arch) && as.character(getRversion())=="4.6.1",
             if (ci) "Use R 4.6.1 for the recorded Mac architecture." else "Use native R 4.6.1 on an Apple silicon Mac.")
  cat("R",as.character(getRversion()),"on macOS",if (arch=="aarch64") "arm64" else "x86_64","\n")
  expected <- strsplit(readLines("packages.lock")," ",fixed=TRUE)
  require_ok(all(lengths(expected)==2L),"Check the package list.")
  versions <- vapply(expected,function(x) x[2],"")
  names(versions) <- vapply(expected,function(x) x[1],"")
  require_ok(!anyDuplicated(names(versions)) && "harnessr" %in% names(versions) &&
    all(grepl("^[0-9]+([.-][0-9]+)+([|][0-9]+([.-][0-9]+)+)*$",versions)) &&
    all(grepl("^[A-Za-z][A-Za-z0-9.]*$",names(versions))),"Check the package list.")
  require_ok(installed==dir.exists("library"),"The private installation is incomplete.")
  revision <- readLines("REVISION")
  require_ok(length(revision)==1L && grepl("^[0-9a-f]{40}$",revision),"Check the source revision.")
  cat("reviewr",app,"\n")
  if (prepared || installed) private_library(lib)
  if (installed) {
    versions["reviewr"] <- app
    selected <- readLines("installed.lock")
    require_ok(length(selected)==1L && selected %in% strsplit(versions["harnessr"],"|",fixed=TRUE)[[1]],
               "Check the installed harnessr version.")
    versions["harnessr"] <- selected
    options(reviewr.installation=paste0("-",revision,"-",selected))
  }
  paths <- vapply(names(versions),function(pkg) {
    if (installed || prepared) return(file.path(lib,pkg))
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
  require_ok(all(ok) && json && git,
    "Use the tested Mac and R package versions in RELEASE.md. No downloads were attempted.")
  records <- if (installed || prepared) verify_library_copy(lib,paths)
  for (pkg in names(paths)) {
    require_ok(identical(unname(read.dcf(file.path(paths[[pkg]],"DESCRIPTION"),fields="Package")[1,1]),pkg) &&
      identical(normalizePath(find.package(pkg)),normalizePath(paths[[pkg]])),
      "A required package has the wrong identity. Check the package source.")
  }
  require_ok(identical(pdftools::poppler_config()$version,unname(platform[1,"Poppler"])),
             "Use the tested Poppler version in RELEASE.md.")
  if (platform[1,"Scope"]=="ci") cat("Disposable CI installation. Do not distribute.\n")
  cat("Poppler",platform[1,"Poppler"],"\n")
  if (installed) {
    require_ok(requireNamespace("reviewr",quietly=TRUE) &&
      identical(find.package("reviewr"),normalizePath("library/reviewr")) &&
      requireNamespace("harnessr",quietly=TRUE) &&
      identical(find.package("harnessr"),normalizePath("library/harnessr")),
      "The private installation could not be loaded.")
  }
  cat("Package versions match. Offline mode only.\n")
  list(paths=paths,app=app,engine=actual[["harnessr"]],records=records)
}

install <- function(setup,prepare=FALSE) {
  require_ok(!installed && length(args)<=2L && (!prepare || (!prepared && length(args)==2L)),
             "Use the original bundle. Preparing a copy requires a new destination.")
  revision <- readLines("REVISION")
  parent <- if (prepare) dirname(path.expand(args[2])) else
    if(length(args)==2L) path.expand(args[2]) else path.expand("~/Applications/reviewr")
  if (!dir.exists(parent)) dir.create(parent,recursive=TRUE,mode="0700")
  parent <- normalizePath(parent,mustWork=TRUE)
  require_ok(!grepl(":",parent,fixed=TRUE),"Choose a folder without a colon.")
  name <- if (prepare) basename(args[2]) else
    paste("reviewr",setup$app,substr(revision,1,7),setup$engine,sep="-")
  require_ok(nzchar(name) && !grepl(":",name,fixed=TRUE),"Choose a new folder without a colon.")
  sources <- normalizePath(setup$paths,mustWork=TRUE)
  require_ok(!any(startsWith(paste0(parent,"/"),paste0(sources,"/"))),
             "Choose a destination outside the source packages.")
  final <- file.path(parent,name)
  require_ok(!file.exists(final) && !isTRUE(nzchar(Sys.readlink(final),keepNA=TRUE)),
             "This build already exists. Keep it or choose a different installation folder.")
  stage <- tempfile(".install-",parent)
  require_ok(dir.create(stage,mode="0700"),"Cannot create the installation folder.")
  on.exit(unlink(stage,recursive=TRUE,expand=FALSE))
  lib <- file.path(stage,if (prepare) "local-packages" else "library")
  require_ok(dir.create(lib,mode="0700"),"Cannot create the private R library.")
  # Copy only the required installed packages, on this machine. Never update
  # a shared R library or include third-party binaries in a published archive.
  records <- if (is.null(setup$records)) library_records(setup$paths) else setup$records
  for (pkg in names(setup$paths)) {
    src <- setup$paths[[pkg]]
    require_ok(file.copy(src,lib,recursive=TRUE) &&
               identical(version(file.path(lib,pkg)),version(src)),
               "Cannot copy a required R package. Check free space and permissions.")
  }
  copied <- file.path(lib,names(setup$paths))
  names(copied) <- names(setup$paths)
  require_ok(identical(library_records(copied),records),"A package changed while copying. Start again.")
  files <- if (prepare) bundle_files(setup$app,FALSE,FALSE) else launch_files
  require_ok(all(file.copy(files,stage)),"Cannot copy the launcher and guides.")
  require_ok(identical(file_records(stage,files),file_records(".",files)),
             "The bundle changed while copying. Start again.")
  verify_files(".",bundle_files(setup$app,FALSE,prepared))
  if (!prepare) {
    install_app(lib,setup)
    writeLines(setup$engine,file.path(stage,"installed.lock"))
    records <- sort(c(records,library_records(c(reviewr=file.path(lib,"reviewr")))),method="radix")
  }
  write_records(stage,bundle_files(setup$app,!prepare,prepare),records)
  old <- setwd(stage)
  result <- tryCatch(system2(file.path(R.home("bin"),"Rscript"),
     c("--vanilla","runtime.R","check")),finally=setwd(old))
  require_ok(result==0L,"The staged installation did not pass its checks.")
  require_ok(!file.exists(final) && file.rename(stage,final),"Cannot publish this build. Earlier versions are intact.")
  if (prepare) cat("Private copy ready. Keep it local. Run Install reviewr.command inside it.\n")
  else cat("Installed",name,"\nOpen its Open reviewr.command file to begin.\n")
}

install_app <- function(lib,setup) {
  # R CMD INSTALL re-expands paths internally. Build in a regular temporary
  # directory when a destination contains pattern characters.
  build <- lib
  if (grepl("[][*?\\\\]",lib)) {
    build <- tempfile("reviewr-build-")
    require_ok(dir.create(build,mode="0700"),"Cannot create the build library.")
    on.exit(unlink(build,recursive=TRUE,expand=FALSE))
    require_ok(all(file.copy(file.path(lib,names(setup$paths)),build,recursive=TRUE)),
               "Cannot stage the build. Check free space.")
  }
  private_library(build)
  pkg <- paste0("reviewr_",setup$app,".tar.gz")
  log <- tempfile()
  on.exit(unlink(log,expand=FALSE),add=TRUE)
  code <- system2(file.path(R.home("bin"),"R"),
    c("CMD","INSTALL","--no-multiarch","-l",shQuote(build),shQuote(pkg)),stdout=log,stderr=log)
  require_ok(code==0L,"The R package did not install. Check the local dependencies and free space.")
  if (build!=lib)
    require_ok(file.copy(file.path(build,"reviewr"),lib,recursive=TRUE),
               "Cannot copy the installed package. Check free space.")
}

main <- function() {
  source("integrity.R")
  setup <- preflight()
  if (action=="check") return(invisible())
  if (action=="prepare") return(install(setup,prepare=TRUE))
  if (action=="install") return(install(setup))
  require_ok(installed,"Install reviewr first.")
  if (action=="workspace") {
    command <- getFromNamespace("workspace_command","reviewr")
    return(tryCatch(command(args[-1]),error=function(e) {
      cat("Workspace operation stopped. ",conditionMessage(e),"\n",sep="")
      quit(save="no",status=1L)
    }))
  }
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
if (action %in% c("open","workspace")) main() else tryCatch(suppressWarnings(suppressMessages(main())),error=function(e) {
  cat("Operation could not finish. See RELEASE.md for recovery instructions.\n")
  quit(save="no",status=1L)
})
