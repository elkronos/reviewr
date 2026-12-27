# Local registration is intentionally outside the browser. Only a contributor
# can select a checkout and a separate test contract. Nothing runs here.
args <- commandArgs(trailingOnly=TRUE)
if (!length(args) %in% 4:5)
  stop("Usage: Rscript --vanilla dev/prepare-code.R REPO REVISION CHECKS.json PROPOSAL.patch|result.json [PROJECTS]")
options(reviewr.assets=normalizePath("inst",mustWork=TRUE))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
repo <- normalizePath(args[1],mustWork=TRUE)
if (!identical(normalizePath(trimws(patch_git(repo,c("rev-parse","--show-toplevel")))),repo))
  stop("Choose the top folder of a trusted Git checkout.")
contract <- normalizePath(args[3],mustWork=TRUE)
if (startsWith(contract,paste0(repo,"/"))) stop("Keep the reviewed case manifest outside the repository.")
if (!isTRUE(file.size(contract)<=512*1024)) stop("Use a manifest under 512 KiB.")
input <- if (basename(args[4])=="result.json") patch_saved_run(args[4]) else
  list(patch=patch_bytes(args[4]))
root <- if (length(args)==5L) args[5] else "~/Documents/reviewr-projects"
id <- register_patch(private_dir(root),repo,args[2],read_json(contract),input$patch,run=input$run)
cat("Registered",id,"for local review. Open Project tools and choose Review a patch.\n")
