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
    on.exit(unlink(path,expand=FALSE))
    write_bytes(path,charToRaw(enc2utf8(input)))
  }
  res <- processx::run(Sys.which("git"),c("--no-pager","-c","core.hooksPath=/dev/null",
      "-c","core.fsmonitor=false","-c","core.autocrlf=false","-c","core.quotePath=true",args),
    wd=dir,env=env,stdin=if (!is.null(input)) path,timeout=60,error_on_status=FALSE,
    encoding="UTF-8")
  if (res$status!=0L) stop("Git could not verify this revision or apply the selected changes to the pinned base.")
  res$stdout
}

# Checking for uncommitted work compares file contents, and Git can pass those
# through a filter program named in the repository's settings. Blank each one
# for this command. A submodule has its own settings, so do not look inside.
patch_status <- function(git) {
  keys <- strsplit(git(c("config","--list","--name-only")),"\n",fixed=TRUE)[[1L]]
  filters <- unique(sub("[.][^.]*$","",grep("^filter[.].*[.](clean|process|required)$",keys,value=TRUE)))
  if (any(grepl("=",filters,fixed=TRUE)))
    stop("This repository uses a content filter that cannot be turned off here. Register from a fresh clone.")
  off <- unlist(lapply(filters,function(f)
    c("-c",paste0(f,".clean="),"-c",paste0(f,".process="),"-c",paste0(f,".required=false"))))
  git(c(off,"status","--porcelain","--untracked-files=normal","--ignore-submodules=dirty"))
}

patch_dir <- function(root) file.path(root,"Code reviews")

patch_label <- function(x) {
  if (!is.character(x) || length(x)!=1L || is.na(x) || !nzchar(trimws(x)) ||
      nchar(x)>240 || grepl("[[:cntrl:]]",x)) stop("Provide a short task and named checks.")
  x
}

patch_file <- function(file) {
  grepl("^(R|scripts)/[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]R$",file) ||
    grepl("^data/[A-Za-z0-9_-][A-Za-z0-9_.-]*[.]csv$",file)
}

patch_contract <- function(manifest) {
  patch_label(manifest$title)
  cases <- manifest[["cases"]]
  if (!is.list(cases) || !length(cases) || length(cases)>100L)
    stop("Supply an independent test manifest with 1 to 100 required cases.")
  scalar <- function(x) (is.logical(x) || is.numeric(x)) && length(x)==1L && is.finite(x)
  ids <- vapply(cases,function(r) {
    for (k in c("id","file","label","base")) patch_label(r[[k]])
    table <- endsWith(r$file,".csv")
    keys <- c("id","label","file","expected","base",if (table) c("key","column") else c("fn","input"))
    if (!identical(sort(names(r)),sort(keys)) || !grepl("^[A-Za-z0-9_.-]+$",r$id) ||
        !patch_file(r$file) || !r$base %in% c("pass","fail"))
      stop("Check case IDs, files, inputs and expected base outcomes.")
    if (table) {
      for (k in c("key","column","expected")) patch_label(r[[k]])
      if (r$column=="id" || any(grepl('[,"]',c(r$key,r$column,r$expected))))
        stop("Use plain text for CSV cases and a column other than id.")
    } else {
      patch_label(r$fn)
      args <- if (is.list(r$input)) r$input else list(r$input)
      if (!grepl("^[A-Za-z][A-Za-z0-9_.]*$",r$fn) || !scalar(r$expected) ||
          !is.null(names(args)) || !length(args) || length(args)>8L ||
          !all(vapply(args,function(x) scalar(x) || identical(x,"NA"),logical(1))))
        stop("Use one to eight positional scalar inputs and a scalar expected value.")
      for (value in c(args,list(r$expected))) {
        if (is.numeric(value) && !isTRUE(value==jsonlite::fromJSON(as_json(value))))
          stop("This case would lose precision in the saved manifest. Use an exact numeric value.")
      }
    }
    r$id
  },"")
  if (anyDuplicated(ids) || anyDuplicated(names(manifest)) ||
      !setequal(names(manifest),c("title","cases"))) stop("Use unique case IDs and the supported manifest fields.")
  invisible(TRUE)
}

# Only conventional modifications of supported sources. Each selected chunk
# is applied to the original index. Git regenerates offsets and blob IDs.
patch_split <- function(text) {
  if (!is.character(text) || length(text)!=1L || !nzchar(text) || !endsWith(text,"\n") ||
      !validUTF8(text) || nchar(text,type="bytes")>512*1024 || grepl("\r",text))
    stop("Use a UTF-8 unified Git patch under 512 KiB with LF line endings.")
  lines <- strsplit(text,"\n",fixed=TRUE)[[1]]
  starts <- which(startsWith(lines,"diff --git "))
  check <- function(ok) if(!isTRUE(ok)) stop("Use ordinary Git text changes to existing R/*.R, scripts/*.R or data/*.csv files.")
  check(length(starts)>0L && starts[1]==1L)
  chunks <- list()
  files <- character()
  for (i in seq_along(starts)) {
    end <- c(starts,length(lines)+1L)[i+1L]-1L
    part <- lines[starts[i]:end]
    file <- sub("^diff --git a/([^ ]+) b/.*$","\\1",part[1])
    check(patch_file(file) &&
          identical(part[1],paste0("diff --git a/",file," b/",file)) && !file %in% files)
    files <- c(files,file)
    blobs <- NULL
    if (grepl("^index [a-f0-9]{4,40}[.][.][a-f0-9]{4,40} 100644$",part[2])) {
      blobs <- strsplit(sub(" 100644$","",substring(part[2],7L)),"..",fixed=TRUE)[[1L]]
      part <- part[-2]
    }
    check(identical(part[2:3],c(paste0("--- a/",file),paste0("+++ b/",file))))
    offsets <- which(startsWith(part,"@@ "))
    check(length(offsets)>0L && offsets[1]==4L)
    for (j in seq_along(offsets)) {
      h <- part[offsets[j]:(c(offsets,length(part)+1L)[j+1L]-1L)]
      check(length(h)>1L && grepl("^@@ -[0-9]+(,[0-9]+)? [+][0-9]+(,[0-9]+)? @@",h[1]) &&
            all(grepl("^[ +\\-]",h[-1],perl=TRUE)) && any(grepl("^[+-]",h[-1])))
      chunks <- append(chunks,list(list(id=paste0("h",length(chunks)+1L),file=file,blobs=as.list(blobs),
                                        text=paste0(paste(h,collapse="\n"),"\n"))))
    }
  }
  check(length(chunks)<=100L)
  chunks
}

# Git apply can relocate a hunk to matching text at a different offset.
# Reconstruct it at its declared original lines, then use Git to produce
# and independently replay the final diff for the selected subset.
patch_lines <- function(source,hunks,complete) {
  lines <- strsplit(source,"\n",fixed=TRUE)[[1L]]
  taken <- 0L
  shift <- 0L
  out <- character()
  for (h in hunks) {
    raw <- strsplit(h$text,"\n",fixed=TRUE)[[1L]]
    header <- strsplit(raw[1]," ",fixed=TRUE)[[1L]]
    span <- function(field) {
      parts <- as.numeric(strsplit(substring(field,2L),",",fixed=TRUE)[[1]])
      n <- if (length(parts)>1L) parts[2] else 1
      list(start=parts[1]-as.integer(n>0),size=n)
    }
    a <- span(header[2])
    b <- span(header[3])
    body <- raw[-1]
    old <- substring(body[!startsWith(body,"+")],2L)
    new <- substring(body[!startsWith(body,"-")],2L)
    if (!isTRUE(a$start>=taken && a$start+a$size<=length(lines) &&
                length(old)==a$size && length(new)==b$size &&
                (!complete || b$start==a$start+shift) &&
                identical(lines[a$start+seq_along(old)],old)))
      stop("Hunk coordinates or contents differ from the pinned source.")
    if (a$start>taken) out <- c(out,lines[(taken+1):a$start])
    out <- c(out,new)
    taken <- a$start+a$size
    shift <- shift+b$size-a$size
  }
  if (taken<length(lines)) out <- c(out,lines[(taken+1):length(lines)])
  if (!length(out)) stop("A selected file would be empty.")
  paste0(paste(out,collapse="\n"),"\n")
}

patch_index <- function(pin,selected) {
  hunks <- pin$hunks
  ids <- vapply(hunks,function(h) h$id,"")
  if (!length(selected) || !is.character(selected) || anyDuplicated(selected) ||
      !identical(ids[ids %in% selected],selected)) stop("Select one or more current changes in order.")
  chosen <- hunks[ids %in% selected]
  changes <- unique(vapply(chosen,function(h) h$file,""))
  sandbox <- private_dir(tempfile())
  on.exit(unlink(sandbox,recursive=TRUE,expand=FALSE))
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
  source <- pin$sources
  for (file in changes) {
    pieces <- Filter(function(h) h$file==file,chosen)
    complete <- length(pieces)==sum(vapply(hunks,function(h) h$file==file,logical(1)))
    next_text <- patch_lines(source[[file]],pieces,complete)
    if (nchar(next_text,type="bytes")>256*1024) stop("Keep each source under 256 KiB.")
    if (endsWith(file,".csv")) patch_table_cases(file,source[[file]],next_text,pin$manifest$cases)
    blobs <- pieces[[1]]$blobs
    oid <- trimws(git(c("hash-object","-w","--stdin"),next_text))
    if (length(blobs)) {
      old <- trimws(git(c("hash-object","--stdin"),source[[file]]))
      if (!startsWith(old,blobs[[1]]) || (complete && !startsWith(oid,blobs[[2]])))
        stop("Patch blob identifiers differ from the pinned files.")
    }
    git(c("update-index","--cacheinfo",paste("100644",oid,file,sep=",")))
    source[[file]] <- next_text
  }
  diff <- function(extra) git(c("diff","--cached","--no-ext-diff","--no-textconv","--no-renames",
                                extra,pin$tree,"--"))
  touched <- strsplit(diff("--name-only"),"\n",fixed=TRUE)[[1]]
  if (!setequal(touched,changes)) stop("The resulting files differ from the selection.")
  expected <- tree()
  final <- diff("--full-index")
  if (!length(patch_split(final))) stop("The candidate is empty.")
  git(c("update-index","--index-info"),pin$index)
  git(c("apply","--cached","--whitespace=nowarn","-"),final)
  if (!identical(tree(),expected)) stop("Patch replay produced a different tree.")
  list(selected=as.list(selected),tree=expected,patch=final,hash=patch_hash(final),sources=source)
}

# The runner never sees unchanged files. One of them can define its own round()
# or abs(), so a checked function that calls it would be judged by base R.
patch_base_names <- c("abs","sqrt","round","floor","ceiling","sign","min","max","is.na","is.finite",
  "+","-","*","/","%%","%/%","^","<","<=",">",">=","==","!=","!","&","|","&&","||","if","(","{")
patch_defined <- function(text) {
  text <- sub("^\ufeff","",text)
  code <- tryCatch(parse(text=text,keep.source=FALSE),error=function(e) NULL)
  # Read a file that this R cannot parse line by line instead.
  if (is.null(code)) return(gsub("[`\"' ]","",regmatches(text,gregexpr(
    "(?m)^\\s*\\K[`\"']?[^\\s`\"'(]+[`\"']?(?=\\s*(?:<<?-|=)\\s*(?:function|\\\\))",text,perl=TRUE,useBytes=TRUE))[[1L]],useBytes=TRUE))
  # A constant with this name is no function, so calls still reach base R.
  constant <- function(x) is.atomic(x) || (is.call(x) && is.symbol(x[[1L]]) &&
    as.character(x[[1L]]) %in% c("-","c") && all(vapply(as.list(x)[-1L],constant,logical(1))))
  # A definition can sit inside if or braces, or share an assignment.
  walk <- function(x) {
    if (!is.call(x)) return(NULL)
    head <- if (is.symbol(x[[1L]])) as.character(x[[1L]]) else ""
    if (head %in% c("<-","=","<<-","assign","setGeneric") && length(x)>=2L) {
      to <- x[[2L]]
      value <- if (length(x)>=3L) x[[3L]]
      return(c(if ((is.symbol(to) || is.character(to)) && (is.null(value) || !constant(value))) as.character(to),
               walk(value)))
    }
    if (head %in% c("{","(","if","for","while","repeat","local","suppressWarnings","suppressMessages"))
      unlist(lapply(as.list(x)[-1L],function(y) if (!missing(y)) walk(y)),use.names=FALSE)
  }
  unlist(lapply(code,walk),use.names=FALSE)
}
patch_unseen <- function(git,base,index,sources,chunks) {
  entries <- strsplit(index,"\n",fixed=TRUE)[[1L]]
  # Git quotes a path that has unusual characters.
  files <- sub("^[^\t]*\t\"?","",entries)
  code <- Filter(function(f) !endsWith(f,".csv"),names(sources))
  if (!length(code)) return(invisible())
  after <- vapply(code,function(f)
    patch_lines(sources[[f]],Filter(function(h) h$file==f,chunks),TRUE),"")
  used <- intersect(patch_base_names,unlist(lapply(c(unlist(sources[code]),after),function(text)
    tryCatch(all.names(parse(text=text,keep.source=FALSE)),error=function(e) character()))))
  # A script normally loads the project's functions from R or beside itself.
  where <- if (any(startsWith(code,"scripts/"))) "^(?:R|scripts)/.+[.][RrSsq]\"?$" else "^R/.+[.][RrSsq]\"?$"
  for (i in which(grepl(where,files,perl=TRUE,useBytes=TRUE) & !files %in% names(sources))) {
    blob <- strsplit(entries[i],"[ \t]")[[1L]]
    if (blob[2L]!="blob" || blob[1L]=="120000") next
    own <- intersect(used,patch_defined(git(c("cat-file","blob",blob[3L]))))
    if (length(own)) stop("This patch calls ",own[1L],", which ",sub("\"$","",files[i]),
      " defines for the project. The checker can only run the base R version. Test this patch in the project.",call.=FALSE)
  }
}

register_patch <- function(root,repo,ref,manifest,patch,example=FALSE,run=NULL) {
  patch_contract(manifest)
  chunks <- patch_split(patch)
  cases <- manifest$cases
  files <- unique(vapply(chunks,function(h) h$file,""))
  if (!setequal(files,vapply(cases,function(r) r$file,"")))
    stop("Every changed file needs independent tests. Include only those files in the manifest.")
  git <- function(...) patch_git(repo,...)
  revision <- function(ref) trimws(git(c("rev-parse","--verify","--end-of-options",ref)))
  base <- revision(paste0(ref,"^{commit}"))
  if (!is.null(run) && (!identical(base,run$base) || !identical(run$patch,patch_hash(patch))))
    stop("The saved run and patch must match this exact base commit.")
  tree <- revision(paste0(base,"^{tree}"))
  index <- git(c("ls-tree","-r",base))
  sources <- lapply(files,function(file) {
    value <- git(c("cat-file","blob",paste0(base,":",file)))
    if (nchar(value,type="bytes")>256*1024 || !endsWith(value,"\n") || grepl("\r",value))
      stop("Use LF-terminated source files under 256 KiB.")
    value
  })
  names(sources) <- files
  patch_unseen(git,base,index,sources,chunks)
  dirty <- nzchar(patch_status(git))
  id <- short_id()
  pin <- list(id=id,format=1L,example=example,repository=if (example) "Weekend tools" else basename(normalizePath(repo)),
              created=stamp(),base=base,tree=tree,index=index,dirty=dirty,head=revision("HEAD"),
              manifest=manifest,contract=patch_hash(as_json(manifest)),input=patch_hash(patch),
              sources=sources,hunks=chunks)
  if (!is.null(run)) pin$run <- run
  patch_register_pin(root,pin)
}

patch_register_pin <- function(root,pin,candidate=NULL) {
  id <- pin$id
  if (is.null(candidate)) candidate <- patch_index(pin,vapply(pin$hunks,function(h) h$id,""))
  home <- private_dir(patch_dir(root))
  dir <- private_dir(tempfile(".new-",home))
  on.exit(unlink(dir,recursive=TRUE,expand=FALSE))
  write_json(file.path(dir,"pin.json"),pin)
  state <- list(id=id,pin=file_hash(file.path(dir,"pin.json")),revision=short_id(),
                candidate=candidate,history=list(),status="ready")
  write_json(file.path(dir,"review.json"),state)
  if (!file.rename(dir,job_path(home,id))) stop("Could not save the coding task.")
  id
}

patch_example <- function(root) {
  dir <- private_dir(tempfile())
  on.exit(unlink(dir,recursive=TRUE,expand=FALSE))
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
