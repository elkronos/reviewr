# The progress file is diagnostic, not a source of checkpoint identity.
# Project text, arbitrary messages, paths and raw IDs never enter this view.
map_scalar <- function(x) is.character(x) && length(x)==1L && !is.na(x)
map_number <- function(x) is.numeric(x) && length(x)==1L && is.finite(x) && x>=0
map_count <- function(x) if (map_number(x) && x==floor(x) && x<=2^53-1) x
map_time <- function(x) {
  if (map_scalar(x) && grepl("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?Z$",x))
    if (!is.na(as.POSIXct(x,format="%Y-%m-%dT%H:%M:%OSZ",tz="UTC"))) x
}
map_elapsed <- function(start,end) {
  if (is.null(map_time(start)) || is.null(map_time(end))) return(NULL)
  t <- as.numeric(as.POSIXct(c(start,end),format="%Y-%m-%dT%H:%M:%OSZ",tz="UTC"))
  delta <- round(1000*(t[2]-t[1]))
  if (map_number(delta)) delta
}
map_delta <- function(a,b) if (map_number(a) && map_number(b) && b>=a) b-a

map_events <- function(dir,attempt,count) {
  empty <- list(steps=vector("list",5L),partial=FALSE)
  if (is.null(attempt)) return(empty)
  folder <- job_path(dir,attempt)
  file <- file.path(folder,"progress.jsonl")
  if (!file.exists(file) || nzchar(Sys.readlink(folder)) || nzchar(Sys.readlink(file)) ||
      !isTRUE(file.size(file)<=8*1024^2)) {
    empty$partial <- TRUE
    return(empty)
  }
  lines <- readLines(file,n=20001L,warn=FALSE,encoding="UTF-8")
  out <- empty
  active <- 0L
  last <- 0L
  allowed <- c("ingest","segment","preflight","screen.decide","extract.chunk")
  sources <- paste0("excerpt-",seq_len(count),".txt")
  for (line in utils::head(lines,20000L)) {
    x <- tryCatch(jsonlite::parse_json(line,simplifyVector=FALSE),error=function(e) NULL)
    if (!is.list(x) || !map_scalar(x[["event"]]) || !map_scalar(x[["label"]]) ||
        is.null(map_count(x[["seq"]])) || x$seq<=last) {
      out$partial <- TRUE
      active <- 0L
      next
    }
    # A missing record might have ended the stage. Wait for a new explicit
    # boundary rather than attaching the next operation to a guessed source.
    if (x$seq!=last+1L) {
      out$partial <- TRUE
      active <- 0L
    }
    last <- x$seq
    label <- x$label
    type <- x$event
    if (label=="run" && type %in% c("run_start","run_end")) next
    k <- match(label,flow_names(),nomatch=0L)
    if (k>=2L && type=="start") {
      if (active!=0L || length(out$steps[[k]])) out$partial <- TRUE
      active <- k
    }
    if (!active || !type %in% c("start","end","note")) next
    if ((k>1L && k!=active) || (label=="screen.decide" && active!=3L) ||
        (label=="extract.chunk" && active!=4L) || (label %in% allowed && !active %in% 3:4)) {
      active <- 0L
      out$partial <- TRUE
      next
    }
    if (k!=active && !label %in% allowed) next
    index <- if (map_scalar(x[["source"]])) match(x$source,sources,nomatch=0L) else 0L
    item <- list(seq=x$seq,label=label,event=type,time=map_time(x[["time"]]),
                 source=if (index>0L) index,calls=map_count(x[["calls"]]),
                 usd=if (map_number(x[["usd_total"]])) x$usd_total,
                 ok=if (is.logical(x[["ok"]]) && length(x$ok)==1L) x$ok)
    out$steps[[active]] <- append(out$steps[[active]],list(item))
    if (k==active && type=="end") active <- 0L
  }
  if (length(lines)>20000L || !length(lines)) out$partial <- TRUE
  out
}

map_metrics <- function(events,stage) {
  empty <- list(ms=NULL,calls=NULL,usd=NULL)
  boundaries <- vapply(events,function(e) identical(e$label,stage),logical(1))
  if (sum(boundaries)!=2L) return(empty)
  start <- events[[1L]]
  end <- events[[length(events)]]
  if (!identical(start$label,stage) || !identical(end$label,stage) ||
      start$event!="start" || end$event!="end") return(empty)
  list(ms=map_elapsed(start$time,end$time),calls=map_delta(start$calls,end$calls),
       usd=map_delta(start$usd,end$usd))
}
