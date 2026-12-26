# Use a disposable checkout, a manifest outside it and an unrelated dirty file.
options(reviewr.assets=normalizePath("inst"))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
root <- private_dir(tempfile())
example <- patch_read(job_path(patch_dir(root),patch_example(root)))
repo <- private_dir(tempfile())
invisible(private_dir(file.path(repo,"R")))
git <- function(...) patch_git(repo,...)
invisible(git(c("init","--quiet","--template=")))
for (name in names(example$pin$sources))
  writeBin(charToRaw(example$pin$sources[[name]]),file.path(repo,name))
invisible(git(c("add","R")))
tree <- trimws(git("write-tree"))
stopifnot(identical(tree,example$pin$tree))
author <- "Fixture <fixture@example.invalid> 1609459200 +0000"
commit <- trimws(git(c("hash-object","-w","-t","commit","--stdin"),
                     paste0("tree ",tree,"\nauthor ",author,"\ncommitter ",author,"\n\nLocal checkout\n")))
invisible(git(c("update-ref","HEAD",commit)))
replace_text(file.path(repo,"README"),"Local only")
path <- tempfile()
writeBin(charToRaw(example$state$candidate$patch),path)
projects <- private_dir(tempfile())
call <- function(contract) processx::run(file.path(R.home("bin"),"Rscript"),env=local_env(),
  c("--vanilla","dev/prepare-code.R",repo,"HEAD",contract,path,projects),error_on_status=FALSE)$status
test <- assets("fixtures","checks.json")
inside <- file.path(repo,"checks.json")
stopifnot(file.copy(test,inside),call(inside)!=0L,!length(patch_list(projects)),call(test)==0L)
rows <- patch_list(projects)
stopifnot(length(rows)==1L)
item <- patch_view(job_path(patch_dir(projects),rows[[1]]$id))
stopifnot(item$dirty,identical(item$base,commit),identical(item$candidate$tree,example$state$candidate$tree),
          identical(item$status,"ready"),!length(item$history),identical(trimws(git("write-tree")),tree))
cat("PASS  local registration uses an independent manifest and leaves the checkout and index untouched\n")
