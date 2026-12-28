sweep_repo <- function(before="f <- function(x) x + 1",after="f <- function(x) x + 2",other=list()) {
  dir <- private_dir(tempfile())
  private_dir(file.path(dir,"R"))
  git <- function(...) patch_git(dir,...)
  git(c("init","-q","--template="))
  file <- file.path(dir,"R","score.R")
  replace_text(file,before)
  for (name in names(other)) replace_text(file.path(private_dir(dirname(file.path(dir,name))),basename(name)),other[[name]])
  git(c("add","."))
  tree <- trimws(git("write-tree"))
  person <- "Fixture <fixture@example.invalid> 1609459200 +0000"
  id <- trimws(git(c("hash-object","-w","-t","commit","--stdin"),
    paste0("tree ",tree,"\nauthor ",person,"\ncommitter ",person,"\n\nBase\n")))
  git(c("update-ref","HEAD",id))
  replace_text(file,after)
  patch <- git("diff")
  list(dir=dir,patch=patch,manifest=list(title="Score",cases=list(list(id="score",file="R/score.R",
      fn="f",input=0L,expected=1L,base="pass",label="At zero"))))
}

sweep_register <- function(info) {
  root <- private_dir(tempfile())
  id <- register_patch(root,info$dir,"HEAD",info$manifest,info$patch)
  job_path(patch_dir(root),id)
}

sweep_check <- function(d) {
  s <- patch_view(d)
  patch_change(d,"check",s$revision)
  for (i in 1:120) {
    Sys.sleep(.1)
    s <- patch_view(d)
    if (s$status!="checking") return(s)
  }
  stop("The isolated comparison did not finish.")
}

test_that("RV65 numerical checks preserve differences across the worker boundary", {
  info <- sweep_repo(after="f <- function(x) x + 1.000000000000001")
  d <- sweep_register(info)
  s <- sweep_check(d)
  expect_identical(s$status,"blocked")
  expect_identical(s$attempt$verdict$rows[[1]]$outcome,"new failure")
  expect_false(identical(s$attempt$verdict$rows[[1]]$base,s$attempt$verdict$rows[[1]]$candidate))
  for (key in c("input","expected")) {
    manifest <- info$manifest
    manifest$cases[[1]][[key]] <- 1+1e-15
    expect_error(patch_contract(manifest),"precision")
  }
})

test_that("RV66 mismatched blob IDs and misplaced hunk coordinates cannot silently relocate", {
  info <- sweep_repo()
  bad <- info
  bad$patch <- sub("index [0-9a-f]+","index 0000000",info$patch)
  expect_error(sweep_register(bad))
  bad$patch <- sub("[.][.][0-9a-f]+ 100644","..1111111 100644",info$patch)
  expect_error(sweep_register(bad))
  bad$patch <- sub("@@ -1 +1 @@","@@ -4 +4 @@",info$patch,fixed=TRUE)
  expect_error(sweep_register(bad))
  expect_identical(patch_view(sweep_register(info))$status,"ready")
})

test_that("RV67 incomplete check history or changed evidence blocks delivery and the view", {
  root <- private_dir(tempfile())
  d <- job_path(patch_dir(root),patch_example(root))
  initial <- sweep_check(d)
  expect_identical(initial$status,"blocked")
  patch_change(d,"select",initial$revision,list(selected="h1"))
  s <- sweep_check(d)
  expect_identical(s$status,"passed")
  approved <- patch_change(d,"approve",s$revision,list(attempt=s$attempt$id,hash=s$candidate$hash,confirmed=TRUE))
  view_status <- function() tryCatch(patch_view(d)$status,error=function(e) "incomplete")
  altered <- approved
  altered$history <- list()
  patch_save(d,altered)
  expect_error(patch_download(d,approved$revision,tempfile()))
  expect_identical(view_status(),"incomplete")
  altered$history <- approved$history[-1L]
  patch_save(d,altered)
  expect_identical(view_status(),"incomplete")
  expect_error(patch_download(d,approved$revision,tempfile()))
  patch_save(d,approved)
  path <- file.path(d,s$attempt$id,"result.json")
  original <- read_json(path)
  copy <- original
  copy$passes[[2]]$base[[1]]$value <- 999L
  write_json(path,copy)
  expect_error(patch_download(d,approved$revision,tempfile()))
  expect_identical(view_status(),"incomplete")
  write_json(path,original)
  expect_identical(view_status(),"approved")
  patch_download(d,approved$revision,output <- tempfile())
  expect_identical(file_hash(output),approved$candidate$hash)
})

test_that("RV68 partial changes use original coordinates and reproduce the full Git tree", {
  middle <- paste0("# Context ",seq_len(12L))
  last <- "g <- function(x) x + 2"
  before <- c("f <- function(x) x + 1",middle,last)
  revised <- "g <- function(x) x + 3"
  info <- sweep_repo(before,c("# A new line","f <- function(x) x + 4",middle,revised))
  item <- info$manifest$cases[[1]]
  item$fn <- "g"
  item$id <- "g"
  item$expected <- 3L
  item$base <- "fail"
  info$manifest$cases[[2]] <- item
  d <- sweep_register(info)
  s <- patch_view(d)
  expect_length(s$hunks,2)
  selected <- patch_change(d,"select",s$revision,list(selected="h2"))
  expect_identical(selected$candidate$sources[[1]],paste0(paste(c(before[-length(before)],revised),collapse="\n"),"\n"))
  v <- sweep_check(d)
  expect_identical(v$status,"passed")
  git <- function(...) patch_git(info$dir,...)
  git(c("apply","--cached","-"),v$candidate$patch)
  expect_identical(trimws(git("write-tree")),v$candidate$tree)
})

test_that("RV69 checks stop at the supported language and never authorize unexpected effects", {
  info <- sweep_repo(after="f <- function(x) print(x)")
  s <- sweep_check(sweep_register(info))
  expect_identical(s$status,"incomplete")
  expect_match(s$attempt$verdict$message,"supported")
  expect_length(s$attempt$verdict$rows,0)
  info <- sweep_repo(after=c("f <- function(x) x + 2","g <- function(x) x * 3"))
  expect_identical(sweep_check(sweep_register(info))$status,"incomplete")
})

# Run the restricted evaluator directly. The operating system sandbox is a
# separate layer and has its own cases.
sweep_evaluate <- function(sources,cases) {
  box <- normalizePath(private_dir(tempfile()))
  file.copy(assets("worker","check-functions.R"),file.path(box,"check.R"))
  saveRDS(list(sources=sources,cases=cases,guard=file.path(box,"missing")),file.path(box,"inputs.rds"))
  out <- processx::run(file.path(R.home("bin"),"Rscript"),c("--vanilla","check.R"),wd=box,
    env=c("current",HOME=box),error_on_status=FALSE)
  list(status=out$status,values=sub("^[^\t]*\t","",strsplit(out$stdout,"\n",fixed=TRUE)[[1L]]))
}

test_that("RV208 whole-number case inputs behave as ordinary R numbers", {
  run <- function(body,input,arg="v,d") sweep_evaluate(
    list("R/a.R"=paste0("f <- function(",arg,") ",body)),
    list(list(id="a",file="R/a.R",fn="f",input=input)))
  expect_identical(run("if (is.na(v %/% d)) 0 else v %/% d",list(450L,0L))$values,"error")
  expect_identical(run("if (is.na(v %% d)) 0 else 1",list(7L,0L))$values,"0")
  expect_identical(run("v * d",list(100000L,50000L))$values,"5000000000")
  expect_identical(run("v + d",list(.Machine$integer.max,1L))$values,"2147483648")
  expect_identical(run("v * d",list(1000L,5000L))$values,"5000000")
  # Missing and logical inputs keep their own meaning.
  expect_identical(run("if (is.na(x)) 1 else 2","NA","x")$values,"1")
  expect_identical(run("!x",TRUE,"x")$values,"false")
})

test_that("RV209 a function that reuses a base name is never checked against base R", {
  case <- function(id,file,fn,input) list(id=id,file=file,fn=fn,input=input)
  own <- "round <- function(x) floor(x + 0.5)\n"
  one <- sweep_evaluate(list("R/a.R"=paste0(own,"score <- function(x) round(x)")),
    list(case("a","R/a.R","score",2.5),case("b","R/a.R","round",2.5)))
  expect_identical(one$status,41L)
  # The definition can come from another file in the same patch.
  two <- sweep_evaluate(list("R/a.R"="score <- function(x) abs(x)","R/b.R"="abs <- function(x) x"),
    list(case("a","R/a.R","score",-2),case("b","R/b.R","abs",-2)))
  expect_identical(two$status,41L)
  # Defining the name without calling it leaves nothing ambiguous.
  alone <- sweep_evaluate(list("R/a.R"=own),list(case("b","R/a.R","round",2.5)))
  expect_identical(alone$status,0L)
  expect_identical(alone$values,"3")
  plain <- sweep_evaluate(list("R/a.R"="score <- function(x) round(x)"),list(case("a","R/a.R","score",2.5)))
  expect_identical(plain$values,"2")
})

test_that("RV224 a base name defined in an unchanged file stops the patch at registration", {
  own <- "round <- function(x) floor(x + 0.5)"
  try_with <- function(text,file="R/utils.R",after="f <- function(x) round(x)",before="f <- function(x) x + 1")
    sweep_register(sweep_repo(before,after,stats::setNames(list(text),file)))
  refused <- function(...) expect_error(try_with(...),"calls round, which R/")
  refused(own)
  refused("`round` = function(x) x")
  refused("assign('round',function(x) x)")
  refused("# \u00e9\nround <- function(x) x\nthis is not R")
  refused(own,file="R/a b.R")
  refused(own,file="R/unix/a.R")
  refused(paste0("if (TRUE) {\n",own,"\n}"))
  refused("half_up <- round <- function(x) x")
  refused(paste0("\ufeff",own))
  # The original function can be the one that calls it.
  refused(own,before="f <- function(x) round(x)",after="f <- function(x) x")
  # Another meaning, another folder or an unused name changes nothing here.
  ready <- function(...) expect_identical(patch_view(try_with(...))$status,"ready")
  ready("rounded <- function(x) x\ng <- function(round) round")
  ready("g <- function(x) { round <- 1; x }")
  ready(own,file="tests/helper.R")
  ready("round <- 10")
  ready("round <- c(1,-2)")
  ready(own,after="f <- function(x) floor(x)")
  ready("not R at all (",file="R/broken.R")
})

test_that("RV210 a returned decimal keeps its last digit without extended precision", {
  # Reproduce a platform whose as.numeric() lands one step away.
  compare <- patch_compare
  environment(compare) <- list2env(list(as.numeric=function(x) base::as.numeric(x)*(1+2^-52)),
                                   parent=environment(patch_compare))
  check <- function(text,expected,f=compare) {
    rows <- list(list(id="a",value=list(number=text)))
    pass <- list(base=rows,candidate=rows)
    f(list(list(id="a",expected=expected,base="pass")),list(passes=list(pass,pass)))$status
  }
  for (x in c(.09,.82,.83)) expect_identical(check(sprintf("%.17g",x),x),"passed")
  expect_identical(check(sprintf("%.17g",.09*(1+2^-52)),.09),"incomplete")
  expect_identical(check("5000000000",5e9),"passed")
  expect_identical(check("1.0000000000000001e-05",1e-5),"passed")
  expect_identical(check("-0",0),"passed")
  values <- (1:9999)/100
  expect_true(all(vapply(values,function(x) check(sprintf("%.17g",x),x,patch_compare)=="passed",logical(1))))
})

test_that("RV232 registering a patch does not run a filter program from the repository", {
  repo <- private_dir(tempfile())
  root <- private_dir(tempfile())
  git <- function(...) patch_git(repo,...)
  git(c("init","--quiet","--template="))
  private_dir(file.path(repo,"R"))
  file <- file.path(repo,"R","count.R")
  replace_text(file,"count <- function(x) x")
  replace_text(file.path(repo,".gitattributes"),"*.dat filter=probe\n*.csv filter=other.name")
  replace_text(file.path(repo,"data.dat"),"one")
  replace_text(file.path(repo,"data.csv"),"one")
  git(c("add","."))
  person <- "Fixture <fixture@example.invalid> 1609459200 +0000"
  commit <- trimws(git(c("hash-object","-w","-t","commit","--stdin"),paste0("tree ",trimws(git("write-tree")),
    "\nauthor ",person,"\ncommitter ",person,"\n\nCount\n")))
  git(c("update-ref","HEAD",commit))
  replace_text(file,"count <- function(x) x + 1")
  patch <- git(c("diff","--","R"))
  replace_text(file,"count <- function(x) x")
  ran <- tempfile()
  probe <- tempfile(fileext=".sh")
  writeLines(c("#!/bin/sh",paste("echo ran >>",shQuote(ran)),"cat"),probe)
  Sys.chmod(probe,"0700")
  git(c("config","filter.probe.clean",shQuote(probe)))
  git(c("config","filter.probe.required","true"))
  git(c("config","filter.other.name.process",shQuote(probe)))
  manifest <- list(title="Count",cases=list(list(id="add",label="Count one",file="R/count.R",
                                                 fn="count",input=2L,expected=3L,base="fail")))
  register <- function() patch_view(job_path(patch_dir(root),register_patch(root,repo,"HEAD",manifest,patch)))
  # Same length, so Git has to read the contents to compare them.
  Sys.sleep(1.1)
  replace_text(file.path(repo,"data.dat"),"two")
  replace_text(file.path(repo,"data.csv"),"two")
  expect_true(register()$dirty)
  expect_false(file.exists(ran))
  replace_text(file.path(repo,"data.dat"),"one")
  replace_text(file.path(repo,"data.csv"),"one")
  expect_false(register()$dirty)
  expect_false(file.exists(ran))
  # The control shows that these settings do run the program.
  replace_text(file.path(repo,"data.dat"),"two")
  git(c("diff","--quiet","HEAD","--","R"))
  tryCatch(git(c("status","--porcelain")),error=function(e) NULL)
  expect_true(file.exists(ran))
  # A name that cannot be blanked stops the registration.
  git(c("config","filter.a=b.clean",shQuote(probe)))
  expect_error(register(),"content filter")
})
