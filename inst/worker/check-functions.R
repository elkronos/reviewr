# This script runs inside the restricted R process. It receives scalar inputs,
# never expected values. No repository scripts, dependencies or startup files.
run <- function() {
  inputs <- readRDS("inputs.rds")
  if (file.exists(inputs$guard) && !inherits(try(readLines(inputs$guard,warn=FALSE),silent=TRUE),"try-error"))
    stop("Isolation unavailable")
  if (!identical(Sys.getenv("HOME"),getwd())) stop("Workspace mismatch")
  # Construct a closed language of numeric operations. No name lookup from
  # the search path, dynamic calls, dispatch on user classes or assignments.
  allowed <- c("+","-","*","/","%%","%/%","^","abs","sqrt","round","floor","ceiling",
               "sign","min","max","is.na","is.finite","<","<=",">",">=","==","!=",
               "!","&","|","&&","||","if","(","{")
  safe <- list2env(mget(allowed,baseenv(),inherits=FALSE),parent=emptyenv())
  validate <- function(x,arg,depth=0L) {
    if (depth>64L) stop("Too deeply nested")
    if (is.symbol(x) && identical(x,arg)) return(invisible(TRUE))
    if (is.atomic(x) && length(x)==1L && typeof(x) %in% c("double","integer","logical")) return(invisible(TRUE))
    if (!is.call(x) || !is.symbol(x[[1]]) || !as.character(x[[1]]) %in% allowed ||
        !is.null(names(x))) stop("Unsupported expression")
    for (i in seq_along(x)[-1]) validate(x[[i]],arg,depth+1L)
  }
  functions <- list()
  for (file in names(inputs$sources)) {
    src <- inputs$sources[[file]]
    expressions <- parse(text=src,keep.source=FALSE)
    defs <- list()
    for (x in expressions) {
      if (!is.call(x) || length(x)!=3L || !identical(x[[1]],as.name("<-")) ||
          !is.symbol(x[[2]])) stop("Expected function definition")
      name <- as.character(x[[2]])
      f <- x[[3]]
      if (!is.call(f) || !identical(f[[1]],as.name("function")) ||
          length(f[[2]])!=1L || !identical(unname(as.list(f[[2]])),unname(as.list(formals(function(x) NULL)))) ||
          name %in% names(defs)) stop("Expected a unique one-argument function")
      arg <- names(f[[2]])
      if (!grepl("^[A-Za-z][A-Za-z0-9_.]*$",arg)) stop("Unsupported argument")
      validate(f[[3]],as.name(arg))
      defs[[name]] <- list(expr=f[[3]],arg=arg)
    }
    required <- unique(vapply(Filter(function(r) r$file==file,inputs$cases),function(r) r$fn,""))
    if (!setequal(names(defs),required)) stop("Every function needs a check")
    functions[[file]] <- defs
  }
  for (r in inputs$cases) {
    f <- functions[[r$file]][[r$fn]]
    frame <- new.env(parent=safe)
    assign(f$arg,if (identical(r$input,"NA")) NA_real_ else r$input,envir=frame)
    value <- tryCatch({
      y <- eval(f$expr,frame)
      if (length(y)!=1L || !(is.numeric(y) || is.logical(y)) || !is.finite(y)) "error" else
        if (is.logical(y)) tolower(as.character(y)) else sprintf("%.17g",y)
    },error=function(e) "error",warning=function(w) "error")
    cat(r$id,value,sep="\t")
    cat("\n")
  }
}
tryCatch(run(),error=function(e) quit(save="no",status=41L))
