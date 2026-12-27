# Only the hosted setup step downloads public R binaries. A local rehearsal
# copies the same dependency closure from existing libraries without a mirror.
args <- commandArgs(TRUE)
stopifnot(length(args)==2L, args[1] %in% c("--download","--local"),
          identical(Sys.info()[["sysname"]],"Darwin"), R.version$arch=="aarch64",
          as.character(getRversion())=="4.6.1", !file.exists(args[2]),
          dir.create(args[2],mode="0700"))
lib <- normalizePath(args[2])
# harnessr imports httr. Both harnessr versions are built separately from Git.
packages <- c("digest","httr","jsonlite","pdftools","png","processx","shiny","ps","zip","testthat")
if (args[1]=="--download") {
  .libPaths(lib,include.site=FALSE)
  options(timeout=300)
  install.packages(packages,lib=lib,repos="https://cloud.r-project.org",
                   type="binary",dependencies=NA)
} else {
  db <- installed.packages()
  deps <- unique(c(packages,unlist(tools::package_dependencies(packages,db=db,recursive=TRUE))))
  for (name in setdiff(deps,rownames(installed.packages(lib.loc=.Library)))) {
    stopifnot(file.copy(find.package(name),lib,recursive=TRUE))
  }
}
# Test in a fresh process. The setup action or the developer's R installation
# may already have packages that are missing from the staged library.
check <- tempfile(fileext=".R")
writeLines(c('p <- commandArgs(TRUE)',
             'stopifnot(all(vapply(p,requireNamespace,logical(1),quietly=TRUE)))',
             'stopifnot(!length(find.package("harnessr",quiet=TRUE)),',
             '          !length(find.package("reviewr",quiet=TRUE)),',
             '          packageVersion("testthat") >= "3.2.0")'),check)
Sys.setenv(R_LIBS=lib,R_LIBS_SITE="NULL",R_LIBS_USER="NULL")
stopifnot(system2(file.path(R.home("bin"),"Rscript"),c("--vanilla",shQuote(check),packages))==0L)
cat("PASS  clean dependency library for both harnessr builds\n")
