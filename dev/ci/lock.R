# Make an exact lock for the disposable runner's binary packages. This runs
# inside the temporary build directory, before the installer is sealed.
args <- commandArgs(TRUE)
stopifnot(length(args)==1L, !dir.exists(file.path(args[1],".git")))
setwd(args[1])
stopifnot(!file.exists("SHA256SUMS"),file.exists("Install reviewr.command"),
          file.exists("packages.lock"),file.exists("platform.lock"))
imports <- strsplit(read.dcf("DESCRIPTION")[1,"Imports"],",")[[1L]]
imports <- sub(" .*","",trimws(imports))
db <- installed.packages()
deps <- unique(c(imports,unlist(tools::package_dependencies(imports,db=db,recursive=TRUE))))
packages <- sort(deps[is.na(db[deps,"Priority"])],method="radix")
versions <- db[packages,"Version"]
pin <- grep("^harnessr ",readLines("packages.lock"),value=TRUE)
stopifnot(length(pin)==1L, "harnessr" %in% names(versions),
          versions[["harnessr"]]==strsplit(pin,"[ |]")[[1]][2])
versions["harnessr"] <- sub("^harnessr ","",pin)
writeLines(paste(names(versions),versions),"packages.lock")
stopifnot(R.version$arch %in% c("aarch64","x86_64"))
writeLines(c("Scope: ci",paste("Arch:",R.version$arch),
             paste("Poppler:",pdftools::poppler_config()$version)),"platform.lock")
