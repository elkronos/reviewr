# This script runs inside the restricted R process. It receives case inputs,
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
    if (is.symbol(x) && as.character(x) %in% arg) return(invisible(TRUE))
    if (is.atomic(x) && length(x)==1L && typeof(x) %in% c("double","integer","logical")) return(invisible(TRUE))
    if (!is.call(x) || !is.symbol(x[[1]]) || !as.character(x[[1]]) %in% permitted ||
        !is.null(names(x))) stop("Unsupported expression")
    for (i in seq_along(x)[-1]) validate(x[[i]],arg,depth+1L)
  }
  functions <- list()
  tables <- list()
  # A source may define its own round() or abs(). A call to that name would
  # reach base R here but the project's version in use, so refuse to judge it.
  own <- unlist(lapply(inputs$sources[!endsWith(names(inputs$sources),".csv")],function(src)
    lapply(parse(text=src,keep.source=FALSE),function(x)
      if (is.call(x) && length(x)==3L && is.symbol(x[[2]])) as.character(x[[2]]))),use.names=FALSE)
  permitted <- setdiff(allowed,own)
  for (file in names(inputs$sources)) {
    src <- inputs$sources[[file]]
    if (endsWith(file,".csv")) {
      # Plain CSV lookups are text only. Never parse a field as R.
      rows <- strsplit(strsplit(src,"\n",fixed=TRUE)[[1L]],",",fixed=TRUE)
      tab <- do.call(rbind,rows[-1L])
      dimnames(tab) <- list(tab[,1L],rows[[1L]])
      tables[[file]] <- tab
      next
    }
    expressions <- parse(text=src,keep.source=FALSE)
    defs <- list()
    for (x in expressions) {
      if (!is.call(x) || length(x)!=3L || !identical(x[[1]],as.name("<-")) ||
          !is.symbol(x[[2]])) stop("Expected function definition")
      name <- as.character(x[[2]])
      f <- x[[3]]
      if (!is.call(f) || !identical(f[[1]],as.name("function")) ||
          !length(f[[2]]) || length(f[[2]])>8L ||
          !identical(unname(as.list(f[[2]])),rep(unname(as.list(formals(function(x) NULL))),length(f[[2]]))) ||
          name %in% names(defs)) stop("Expected a unique function with positional arguments")
      arg <- names(f[[2]])
      if (anyDuplicated(arg) || !all(grepl("^[A-Za-z][A-Za-z0-9_.]*$",arg))) stop("Unsupported argument")
      validate(f[[3]],arg)
      defs[[name]] <- list(expr=f[[3]],arg=arg)
    }
    required <- unique(vapply(Filter(function(r) r$file==file,inputs$cases),function(r) r$fn,""))
    if (!setequal(names(defs),required)) stop("Every function needs a check")
    functions[[file]] <- defs
  }
  for (r in inputs$cases) {
    if (endsWith(r$file,".csv")) {
      cell <- tables[[r$file]][r$key,r$column]
      cat(r$id,"\ttext:",cell,"\n",sep="")
      next
    }
    f <- functions[[r$file]][[r$fn]]
    frame <- new.env(parent=safe)
    args <- if (is.list(r$input)) r$input else list(r$input)
    if (length(args)!=length(f$arg)) stop("Case arity does not match function")
    # JSON does not say whether 450 is an integer. Use the ordinary R number,
    # as a caller typing 450 would, so division by zero and large products agree.
    for (i in seq_along(args)) {
      x <- args[[i]]
      assign(f$arg[i],if (identical(x,"NA")) NA_real_ else if (is.numeric(x)) as.numeric(x) else x,envir=frame)
    }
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
