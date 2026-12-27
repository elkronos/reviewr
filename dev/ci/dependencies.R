# Only the hosted setup step downloads public R binaries. A local rehearsal
# copies the same dependency closure from existing libraries without a mirror.
args <- commandArgs(TRUE)
stopifnot(length(args)==2L, args[1] %in% c("--download","--local"),
          identical(Sys.info()[["sysname"]],"Darwin"), R.version$arch %in% c("aarch64","x86_64"),
          as.character(getRversion())=="4.6.1", !file.exists(args[2]),
          dir.create(args[2],mode="0700"))
lib <- normalizePath(args[2])
# harnessr imports httr. Both harnessr versions are built separately from Git.
source("dev/ci/library.R")
if (args[1]=="--download") {
  .libPaths(lib,include.site=FALSE)
  options(timeout=300)
  install.packages(ci_packages,lib=lib,repos="https://cloud.r-project.org",
                   type="binary",dependencies=NA)
  # Some runner images already supply part of the dependency tree in
  # R's system library. Stage those binaries explicitly as well.
  system <- setdiff(ci_dependencies(),rownames(installed.packages(lib.loc=lib)))
  if (length(system)) install.packages(system,lib=lib,repos="https://cloud.r-project.org",
                                      type="binary",dependencies=NA)
} else {
  for (name in ci_dependencies())
    stopifnot(file.copy(find.package(name),lib,recursive=TRUE))
}
