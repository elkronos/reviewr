# The browser selects a registered snapshot by ID. Only the local registrar
# sees a repository path. Git writes to a temporary index in a new repository.
patch_hash <- function(text) digest::digest(enc2utf8(text),algo="sha256",serialize=FALSE)

patch_git <- function(dir,args,input=NULL) {
  if (!nzchar(Sys.which("git"))) stop("Git is required to review patches.")
  env <- c(PATH=Sys.getenv("PATH"),LANG="C",LC_ALL="C",GIT_CONFIG_NOSYSTEM="1",
           GIT_CONFIG_GLOBAL="/dev/null",GIT_TERMINAL_PROMPT="0",GIT_OPTIONAL_LOCKS="0",
           GIT_NO_LAZY_FETCH="1",GIT_NO_REPLACE_OBJECTS="1")
  if (!is.null(input)) {
    path <- tempfile()
    on.exit(unlink(path))
    writeBin(charToRaw(enc2utf8(input)),path)
  }
  res <- processx::run(Sys.which("git"),c("--no-pager","-c","core.hooksPath=/dev/null",
      "-c","core.fsmonitor=false","-c","core.autocrlf=false","-c","core.quotePath=true",args),
    wd=dir,env=env,stdin=if (!is.null(input)) path,timeout=10000,error_on_status=FALSE,
    encoding="UTF-8")
  if (res$status!=0L) stop("Git could not verify this revision or apply the selected changes to the pinned base.")
  res$stdout
}

patch_dir <- function(root) file.path(root,"Code reviews")

patch_label <- function(x) {
  if (!is.character(x) || length(x)!=1L || is.na(x) || !nzchar(trimws(x)) ||
      nchar(x)>240 || grepl("[[:cntrl:]]",x)) stop("Provide a short task and named checks.")
  x
}

patch_contract <- function(manifest) {
  patch_label(manifest$title)
  cases <- manifest[["cases"]]
  if (!is.list(cases) || !length(cases) || length(cases)>100L)
    stop("Supply an independent test manifest with 1 to 100 required cases.")
  scalar <- function(x) (is.logical(x) || is.numeric(x)) && length(x)==1L && is.finite(x)
  ids <- vapply(cases,function(r) {
    for (k in c("id","file","fn","label","base")) patch_label(r[[k]])
    if (!grepl("^[A-Za-z0-9_.-]+$",r$id) || !grepl("^[A-Za-z][A-Za-z0-9_.]*$",r$fn) ||
        !grepl("^R/[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]R$",r$file) ||
        !r$base %in% c("pass","fail") || !scalar(r[["expected"]]) ||
        !(scalar(r[["input"]]) || identical(r[["input"]],"NA")) ||
        !identical(sort(names(r)),sort(c("id","label","file","fn","input","expected","base"))))
      stop("Check case IDs, R source names, scalar values and expected base outcomes.")
    r$id
  },"")
  if (anyDuplicated(ids) || anyDuplicated(names(manifest)) ||
      !setequal(names(manifest),c("title","cases"))) stop("Use unique case IDs and the supported manifest fields.")
  invisible(TRUE)
}

# Only conventional modifications of existing R sources. Each selected chunk
# is applied to the original index. Git regenerates offsets and blob IDs.
patch_split <- function(text) {
  if (!is.character(text) || length(text)!=1L || !nzchar(text) || !endsWith(text,"\n") ||
      nchar(text,type="bytes")>512*1024 || grepl("\r",text))
    stop("Use a UTF-8 unified Git patch under 512 KiB with LF line endings.")
  lines <- strsplit(text,"\n",fixed=TRUE)[[1]]
  starts <- which(startsWith(lines,"diff --git "))
  check <- function(ok) if(!isTRUE(ok)) stop("Only ordinary Git text changes to existing R/*.R files are supported.")
  check(length(starts)>0L && starts[1]==1L)
  chunks <- list()
  files <- character()
  for (i in seq_along(starts)) {
    end <- c(starts,length(lines)+1L)[i+1L]-1L
    part <- lines[starts[i]:end]
    file <- sub("^diff --git a/([^ ]+) b/.*$","\\1",part[1])
    check(grepl("^R/[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]R$",file) &&
          identical(part[1],paste0("diff --git a/",file," b/",file)) && !file %in% files)
    files <- c(files,file)
    if (grepl("^index [a-f0-9]+[.][.][a-f0-9]+ 100644$",part[2])) part <- part[-2]
    check(identical(part[2:3],c(paste0("--- a/",file),paste0("+++ b/",file))))
    offsets <- which(startsWith(part,"@@ "))
    check(length(offsets)>0L && offsets[1]==4L)
    for (j in seq_along(offsets)) {
      h <- part[offsets[j]:(c(offsets,length(part)+1L)[j+1L]-1L)]
      check(length(h)>1L && grepl("^@@ -[0-9]+(,[0-9]+)? [+][0-9]+(,[0-9]+)? @@",h[1]) &&
            all(grepl("^[ +\\-]",h[-1],perl=TRUE)) && any(grepl("^[+-]",h[-1])))
      chunks <- append(chunks,list(list(id=paste0("h",length(chunks)+1L),file=file,
                                        text=paste0(paste(h,collapse="\n"),"\n"))))
    }
  }
  check(length(chunks)<=100L)
  chunks
}

patch_index <- function(pin,selected) {
  hunks <- pin$hunks
  ids <- vapply(hunks,function(h) h$id,"")
  if (!length(selected) || !is.character(selected) || anyDuplicated(selected) ||
      !identical(ids[ids %in% selected],selected)) stop("Select one or more current changes in order.")
  chosen <- hunks[ids %in% selected]
  changes <- unique(vapply(chosen,function(h) h$file,""))
  patch <- paste(vapply(changes,function(file) {
    body <- vapply(Filter(function(h) h$file==file,chosen),function(h) h$text,"")
    paste0("diff --git a/",file," b/",file,"\n--- a/",file,"\n+++ b/",file,"\n",
           paste(body,collapse=""))
  },""),collapse="")
  sandbox <- private_dir(tempfile())
  on.exit(unlink(sandbox,recursive=TRUE))
  git <- function(...) patch_git(sandbox,...)
  git(c("init","--quiet","--template="))
  git(c("update-index","--index-info"),pin$index)
  tree <- function() trimws(git(c("write-tree","--missing-ok")))
  if (!identical(tree(),pin$tree)) stop("The pinned tree changed.")
  for (file in names(pin$sources)) {
    oid <- trimws(git(c("hash-object","-w","--stdin"),pin$sources[[file]]))
    entry <- paste0("100644 blob ",oid,"\t",file,"\n")
    if (!grepl(entry,pin$index,fixed=TRUE)) stop("The selected source differs from its pinned blob.")
  }
  git(c("apply","--cached","--whitespace=nowarn","-"),patch)
  diff <- function(extra) git(c("diff","--cached","--no-ext-diff","--no-textconv","--no-renames",
                                extra,pin$tree,"--"))
  touched <- strsplit(diff("--name-only"),"\n",fixed=TRUE)[[1]]
  if (!setequal(touched,changes)) stop("The resulting files differ from the selection.")
  source <- pin$sources
  for (file in changes) source[[file]] <- git(c("show",paste0(":",file)))
  final <- diff("--full-index")
  if (!length(patch_split(final))) stop("The candidate is empty.")
  list(selected=as.list(selected),tree=tree(),patch=final,hash=patch_hash(final),sources=source)
}

register_patch <- function(root,repo,ref,manifest,patch,example=FALSE) {
  patch_contract(manifest)
  chunks <- patch_split(patch)
  cases <- manifest$cases
  files <- unique(vapply(chunks,function(h) h$file,""))
  if (!setequal(files,vapply(cases,function(r) r$file,"")))
    stop("Every changed file needs independent tests. Include only those files in the manifest.")
  git <- function(...) patch_git(repo,...)
  revision <- function(ref) trimws(git(c("rev-parse","--verify","--end-of-options",ref)))
  base <- revision(paste0(ref,"^{commit}"))
  tree <- revision(paste0(base,"^{tree}"))
  index <- git(c("ls-tree","-r",base))
  sources <- lapply(files,function(file) {
    value <- git(c("cat-file","blob",paste0(base,":",file)))
    if (nchar(value,type="bytes")>256*1024 || !endsWith(value,"\n") || grepl("\r",value))
      stop("Use LF-terminated R source files under 256 KiB.")
    value
  })
  names(sources) <- files
  dirty <- nzchar(git(c("status","--porcelain","--untracked-files=normal")))
  id <- short_id()
  pin <- list(id=id,format=1L,example=example,repository=if (example) "Weekend tools" else basename(normalizePath(repo)),
              created=stamp(),base=base,tree=tree,index=index,dirty=dirty,head=revision("HEAD"),
              manifest=manifest,contract=patch_hash(as_json(manifest)),input=patch_hash(patch),
              sources=sources,hunks=chunks)
  candidate <- patch_index(pin,vapply(chunks,function(h) h$id,""))
  home <- private_dir(patch_dir(root))
  dir <- private_dir(tempfile(".new-",home))
  on.exit(unlink(dir,recursive=TRUE))
  write_json(file.path(dir,"pin.json"),pin)
  state <- list(id=id,pin=file_hash(file.path(dir,"pin.json")),revision=short_id(),
                candidate=candidate,history=list(),status="ready")
  write_json(file.path(dir,"review.json"),state)
  if (!file.rename(dir,job_path(home,id))) stop("Could not save the coding task.")
  id
}

patch_example <- function(root) {
  dir <- private_dir(tempfile())
  on.exit(unlink(dir,recursive=TRUE))
  private_dir(file.path(dir,"R"))
  git <- function(...) patch_git(dir,...)
  git(c("init","--quiet","--template="))
  replace_text(file.path(dir,"R","a.R"),"f <- function(x) x + 0")
  replace_text(file.path(dir,"R","b.R"),"g <- function(x) x - 1")
  git(c("add","--","R"))
  tree <- trimws(git("write-tree"))
  person <- "Fixture <fixture@example.invalid> 1609459200 +0000"
  object <- paste0("tree ",tree,"\nauthor ",person,"\ncommitter ",person,"\n\nExample base\n")
  commit <- trimws(git(c("hash-object","-w","-t","commit","--stdin"),object))
  git(c("update-ref","HEAD",commit))
  replay <- read_json(assets("fixtures","coding.json"))
  extra <- paste0("diff --git a/R/b.R b/R/b.R\n--- a/R/b.R\n+++ b/R/b.R\n",
                  "@@ -1 +1 @@\n-g <- function(x) x - 1\n+g <- function(x) x + 1\n")
  register_patch(root,dir,commit,read_json(assets("fixtures","checks.json")),
                 paste0(replay$patch,extra),TRUE)
}
