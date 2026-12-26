# Local registration is intentionally outside the browser. Only a contributor
# can select a checkout and a separate test contract. Nothing runs here.
args <- commandArgs(trailingOnly=TRUE)
if (!length(args) %in% 4:5)
  stop("Usage: Rscript --vanilla dev/prepare-code.R REPO REVISION CHECKS.json PROPOSAL.patch [PROJECTS]")
options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
repo <- normalizePath(args[1],mustWork=TRUE)
contract <- normalizePath(args[3],mustWork=TRUE)
if (startsWith(contract,paste0(repo,"/"))) stop("Keep the reviewed case manifest outside the repository.")
if (!isTRUE(file.size(contract)<=512*1024) || !isTRUE(file.size(args[4])<=512*1024))
  stop("Use a manifest and patch under 512 KiB each.")
bytes <- readBin(args[4],"raw",n=512*1024)
patch <- rawToChar(bytes)
if (!validUTF8(patch)) stop("Use UTF-8 for the proposal.")
root <- if (length(args)==5L) args[5] else "~/Documents/reviewr-projects"
id <- register_patch(private_dir(root),repo,args[2],read_json(contract),patch)
cat("Registered",id,"for local review. Open Project tools and choose Review a patch.\n")
