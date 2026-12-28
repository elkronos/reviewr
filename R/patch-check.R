# The contract, inputs and returned values are separate. Never treat process
# success or equal totals as evidence that a particular case passed.
patch_engine <- function() {
  binary <- file.path(R.home(),"bin","exec","R")
  list(schema=2L,runner=file_hash(assets("worker","check-functions.R")),
       supervisor=file_hash(assets("worker","check-patch.R")),
       binary=if (file.exists(binary)) file_hash(binary) else "unavailable",
       platform=R.version$platform,os=unname(Sys.info()[["release"]]),r=R.version.string,
       harnessr=as.character(utils::packageVersion("harnessr")),
       jsonlite=as.character(utils::packageVersion("jsonlite")),
       processx=as.character(utils::packageVersion("processx")),
       profile=patch_hash(paste(deparse(body(harnessr::ag_seatbelt_profile)),collapse="\n")),
       isolation="Restricted macOS process, numeric R functions and CSV cells",options="vanilla, UTC, no default packages",
       repeats=2L,timeout=5L,randomness="none")
}

patch_request <- function(pin,state) {
  cnd <- state$candidate
  # The completed attempt was not present when the request was recorded.
  prior <- state$history
  n <- length(prior)
  if (n && identical(prior[[n]]$revision,state$revision)) prior <- prior[-n]
  list(previous=patch_hash(as_json(prior)),id=state$id,revision=state$revision,pin=state$pin,baseCommit=pin$base,baseTree=pin$tree,
       contract=pin$contract,patch=cnd$hash,tree=cnd$tree,selected=cnd$selected,
       engine=patch_engine(),base=pin$sources,candidate=cnd$sources,
       inputs=lapply(pin$manifest$cases,function(r) r[c("id","file",
         if (endsWith(r$file,".csv")) c("key","column") else c("fn","input"))]))
}

patch_compare <- function(cases,result) {
  unavailable <- function(reason) list(status="incomplete",message=reason,rows=list())
  if (!is.list(result) || anyDuplicated(names(result)) ||
      !all(names(result) %in% c("request","passes","error")))
    return(unavailable("Unexpected check report."))
  if (!is.null(result[["error"]])) return(unavailable(result[["error"]]))
  if (!is.list(cases) || !length(cases) || !is.list(result[["passes"]]) ||
      !is.null(names(result[["passes"]])) || length(result[["passes"]])!=2L)
    return(unavailable("Required cases or repeats are missing."))
  ids <- vapply(cases,function(r) r$id,"")
  lookup <- function(pass,side) {
    if (!is.list(pass) || !identical(sort(names(pass)),c("base","candidate"))) return(NULL)
    rows <- pass[[side]]
    if (!is.list(rows) || length(rows)!=length(ids) || anyDuplicated(ids)) return(NULL)
    keys <- vapply(rows,function(r) if (is.list(r) && is.character(r[["id"]]) &&
                length(r[["id"]])==1L) r[["id"]] else "","")
    if (!setequal(keys,ids)) return(NULL)
    rows[match(ids,keys)]
  }
  runs <- lapply(result$passes,function(pass) list(base=lookup(pass,"base"),candidate=lookup(pass,"candidate")))
  if (any(vapply(runs,function(r) !length(r$base) || !length(r$candidate),logical(1))))
    return(unavailable("Missing, duplicate or unexpected case IDs."))
  verdict <- function(row,expected) {
    value <- row[["value"]]
    if (!identical(sort(names(row)),c("id","value"))) return("unavailable")
    if (is.character(expected)) {
      if (!is.list(value) || !identical(names(value),"text") ||
          !is.character(value$text) || length(value$text)!=1L || is.na(value$text))
        return("unavailable")
      return(if (identical(value$text,expected)) "pass" else "fail")
    }
    if (is.list(value) && identical(names(value),"number")) {
      raw <- value[["number"]]
      if (!is.character(raw) || length(raw)!=1L || !isTRUE(grepl(
          "^-?[0-9]+([.][0-9]+)?(e[+-]?[0-9]+)?$",raw))) return("unavailable")
      # as.numeric() can miss the last digit where long doubles are short, as
      # on Apple silicon. The JSON reader rounds correctly everywhere.
      value <- tryCatch(jsonlite::fromJSON(raw),error=function(e) NULL)
    }
    if (length(value)!=1L ||
        !(is.numeric(value) || is.logical(value)) || !is.finite(value)) return("unavailable")
    if (is.logical(value)==is.logical(expected) && value==expected) "pass" else "fail"
  }
  display <- function(row) {
    value <- row[["value"]]
    if (is.list(value)) {
      if (identical(names(value),"text")) value$text else value[["number"]]
    } else if (!identical(value,"error")) value
  }
  rows <- lapply(seq_along(cases),function(i) {
    r <- cases[[i]]
    b <- runs[[1]]$base[[i]]
    a <- runs[[1]]$candidate[[i]]
    before <- verdict(b,r$expected)
    after <- verdict(a,r$expected)
    outcome <- if (!identical(b,runs[[2]]$base[[i]]) || !identical(a,runs[[2]]$candidate[[i]]))
      "unstable" else if ("unavailable" %in% c(before,after)) "unavailable" else
      if (after=="pass") if (before=="fail") "fixed" else "passed" else
        if (before=="pass") "new failure" else "existing failure"
    list(id=r$id,before=before,after=after,base=display(b),candidate=display(a),
         outcome=outcome,expectedBase=identical(before,r$base))
  })
  outcomes <- vapply(rows,function(r) r$outcome,"")
  incomplete <- any(outcomes %in% c("unavailable","unstable")) ||
    !all(vapply(rows,function(r) r$expectedBase,logical(1)))
  failed <- sum(outcomes %in% c("new failure","existing failure"))
  list(status=if (incomplete) "incomplete" else if (failed) "blocked" else "passed",
       message=if (incomplete) "A result is unavailable, changed between repeats or differs from the expected base."
         else if (failed) sprintf("New failures %d. Existing failures %d. Fixed %d.",
              sum(outcomes=="new failure"),sum(outcomes=="existing failure"),sum(outcomes=="fixed"))
         else sprintf("All %d required cases passed twice.",length(rows)),rows=rows)
}

patch_launch <- function(dir,request) {
  write_json(file.path(dir,"request.json"),request)
  key <- file_hash(file.path(dir,"request.json"))
  log <- file.path(dir,"check.log")
  child <- processx::process$new(file.path(R.home("bin"),"Rscript"),
    c("--vanilla","check-patch.R",normalizePath(dir),key),wd=assets("worker"),env=local_env(),
    stdout=log,stderr="2>&1",cleanup=FALSE,supervise=FALSE)
  list(key=key,process=child)
}
