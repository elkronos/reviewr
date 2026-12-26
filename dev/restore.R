# Run from the reviewr checkout against a trusted backup folder.
args <- commandArgs(TRUE)
if (length(args)!=2L) stop("Supply the backup directory and destination projects folder.")
options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
root <- path.expand(args[[2L]])
id <- restore_project(normalizePath(args[[1L]],mustWork=TRUE),root)
cat("Restored project",id,"in",normalizePath(root),"\n")
