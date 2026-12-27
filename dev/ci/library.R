# Never let a second copy in .Library satisfy a missing dependency. The
# system library can contain third-party packages alongside R's own files.
ci_packages <- c("digest","httr","jsonlite","pdftools","png","processx","shiny","ps","zip","testthat")
ci_dependencies <- function() {
  db <- installed.packages()
  deps <- unique(c(ci_packages,unlist(tools::package_dependencies(ci_packages,db=db,recursive=TRUE))))
  stopifnot(all(deps %in% rownames(db)))
  deps[is.na(db[deps,"Priority"])]
}
if (sys.nframe()==0L) {
  dir <- normalizePath(commandArgs(TRUE)[1L],mustWork=TRUE)
  stopifnot(identical(.libPaths()[1],dir))
  deps <- ci_dependencies()
  for (pkg in deps) {
    if (!identical(normalizePath(find.package(pkg)),file.path(dir,pkg)))
      stop("The staged library is missing ",pkg,".")
  }
  stopifnot(all(vapply(ci_packages,requireNamespace,logical(1),quietly=TRUE)),
            !file.exists(file.path(dir,"harnessr")),!file.exists(file.path(dir,"reviewr")),
            packageVersion("testthat") >= "3.2.0")
  cat("PASS ",length(deps),"dependencies in the staged library\n")
}
