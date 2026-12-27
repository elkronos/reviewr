# Only R's own tools are available before installing or loading dependencies.
# A manifest checks a local copy against the files used to prepare it. Trust
# in the original bundle and the package source is a separate decision.
launch_files <- c("Open reviewr.command","Check reviewr.command","Manage backups.command","runtime.R","integrity.R",
                  "DESCRIPTION","REVISION","LICENSE","NEWS.md","RELEASE.md","GUIDE.md","packages.lock","platform.lock")

bundle_files <- function(app,installed,prepared) {
  if (installed) return(c(launch_files,"installed.lock","library.sha256"))
  c(launch_files,"Install reviewr.command",paste0("reviewr_",app,".tar.gz"),
    if (prepared) "library.sha256")
}

file_records <- function(base,files) {
  paths <- file.path(base,files)
  require_ok(length(files)>0L && all(file.exists(paths)) && !any(dir.exists(paths)) &&
    all(Sys.readlink(paths)=="") && !any(grepl("[\r\n]",files)),
    "The copy is incomplete. Start with the verified bundle.")
  hashes <- tools::sha256sum(paths)
  require_ok(!anyNA(hashes),"A required file could not be checked.")
  paste0(unname(hashes),"  ",files)
}

# Walk one level at a time, checking links before recursing. A Finder view
# can create a .DS_Store independently of the package.
library_records <- function(paths) {
  require_ok(!anyDuplicated(names(paths)) && all(dir.exists(paths)) &&
    all(Sys.readlink(paths)==""),"Use regular local package directories.")
  records <- lapply(names(paths),function(pkg) {
    base <- paths[[pkg]]
    dirs <- base
    files <- character()
    while (length(dirs)) {
      entries <- list.files(dirs,all.files=TRUE,no..=TRUE,full.names=TRUE)
      require_ok(all(Sys.readlink(entries)==""),"A package contains a link. Use a regular local copy.")
      folders <- dir.exists(entries)
      dirs <- entries[folders]
      files <- c(files,entries[!folders & basename(entries)!=".DS_Store"])
    }
    rel <- substring(files,nchar(base)+2L)
    hashes <- file_records(base,rel)
    paste0(substr(hashes,1L,66L),pkg,"/",substring(hashes,67L))
  })
  sort(unlist(records,use.names=FALSE),method="radix")
}

verify_files <- function(base,files) {
  manifest <- file.path(base,"SHA256SUMS")
  ok <- file.exists(manifest) && identical(Sys.readlink(manifest),"") &&
    identical(sort(readLines(manifest),method="radix"),
              sort(file_records(base,files),method="radix"))
  require_ok(ok,"The bundle has changed. Start with a fresh copy.")
}

verify_library_copy <- function(lib,expected) {
  require_ok(dir.exists(lib) && identical(Sys.readlink(lib),"") &&
    setequal(setdiff(list.files(lib,all.files=TRUE,no..=TRUE),".DS_Store"),names(expected)),
    "The private package list changed. Recreate this copy.")
  current <- library_records(expected)
  require_ok(identical(current,readLines("library.sha256")),
             "A private package changed. Recreate this copy.")
  current
}

write_records <- function(stage,files,records) {
  writeLines(records,file.path(stage,"library.sha256"))
  writeLines(file_records(stage,files),file.path(stage,"SHA256SUMS"))
  verify_files(stage,files)
}
