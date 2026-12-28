flow_summary <- function(dir,p=check_plan(dir)) {
  link <- flow_link(p)
  list(id=p$id,version=workflow_version(p),question=p$question,created=p$created,
       state=job_status(dir)$state,values=workflow_values(p),count=length(p$papers),
       parent=if (is.null(p[["restored_from"]])) link$parent,first=link$first,reason=link$reason)
}

flow_overview <- function(dir) {
  p <- check_plan(dir)
  root <- dirname(dir)
  family <- flow_family(p)
  others <- lapply(recent_plans(root),function(item) tryCatch({
    path <- job_path(root,item$id)
    other <- check_plan(path)
    if (p$id!=item$id && identical(flow_family(other),family)) flow_summary(path,other)
  },error=function(e) NULL))
  templates <- flow_templates(root)
  list(run=flow_summary(dir,p),editable=workflow_info(dir,p)$editable,
       papers=lapply(p$papers,function(x) list(index=x$index,name=x$name,coded=!is.null(x$coding))),
       others=Filter(Negate(is.null),others),templates=Filter(Negate(is.null),templates),
       unavailable=sum(vapply(templates,is.null,logical(1))),budget=allowance_known(allowance_view(dir))$remaining)
}

flow_results <- function(dir,p) {
  summary <- flow_summary(dir,p)
  if (summary$state!="complete" || verify_steps(dir,p)!=5L ||
      !all(vapply(p$papers,function(x) original_unchanged(dir,x),logical(1))))
    stop("Compare completed runs with unchanged papers.")
  pages <- stage_data(dir,2L)
  screen <- stage_data(dir,3L)
  extracted <- stage_data(dir,4L)
  job <- catalogue(dir)
  outstanding <- function(items) sum(vapply(items,function(x)
    !isTRUE(x$judged) || x$pending,logical(1)))
  summary$metrics <- as.list(c(paste(length(pages),"sources"),
    paste(sum(vapply(pages,function(x) x$count,numeric(1))),"pages"),
    paste(sum(vapply(screen,function(x) x$decision=="include",logical(1))),"matched"),
    paste(length(extracted),"sources with evidence"),
    paste(length(job$claims),"claims,",outstanding(job$claims),"pending.",
          length(job$findings),"findings,",outstanding(job$findings),"pending.")))
  sources <- lapply(screen,function(x) {
    if (x$decision!="include") return(paste("Manual review.",x$reason))
    paste0("Page ",x$page," \u00b7 ",x$quote,
           if (!is.null(x$matched$finding)) paste0(" / ",x$matched$finding))
  })
  names(sources) <- vapply(screen,function(x) x$hash,"")
  list(summary=summary,sources=sources)
}

# Only step exchanges and questions about this exact pair. Never carry
# paragraph text, attachments, private judgments or pending proposals over.
flow_discussion <- function(dir,run,peer) {
  entries <- Filter(function(t) {
    ctx <- t[["context"]]
    if (identical(ctx$type,"comparison"))
      return(identical(ctx$peer,peer$id) && identical(ctx$peerVersion,peer$version) &&
             identical(ctx$version,run$version))
    identical(ctx$type,"step") || (!is.null(t[["step"]]) && identical(t$method,"scripted"))
  },read_thread(dir))
  lapply(entries,function(x) c(list(run=run$id),x[intersect(names(x),c("id","label","created","question","answer"))]))
}

flow_compare <- function(dir,id,ask=NULL) {
  other <- job_path(dirname(dir),id)
  p <- check_plan(dir)
  peer <- check_plan(other)
  if (p$id==peer$id || !identical(flow_family(p),flow_family(peer)))
    stop("Select another run of this workflow.")
  a <- flow_results(other,peer)
  b <- flow_results(dir,p)
  papers <- c(peer$papers,p$papers)
  hashes <- vapply(papers,function(x) x$hash,"")
  rows <- lapply(unique(hashes),function(h) {
    before <- a$sources[[h]]
    after <- b$sources[[h]]
    list(name=papers[[match(h,hashes)]]$name,before=before,after=after,
         change=if (is.null(before)) "Added" else if (is.null(after)) "Removed" else
           if (identical(before,after)) "Same" else "Changed")
  })
  if (!is.null(ask)) {
    step <- match(ask[["step"]],flow_names())
    if (length(step)!=1L || is.na(step) || !identical(ask$version,b$summary$version) ||
        !identical(ask$peerVersion,a$summary$version))
      stop("Reopen this comparison before asking.")
    context <- list(type="comparison",peer=id,peerVersion=ask$peerVersion,version=ask$version,step=step)
    label <- flow_names()[step]
    describe <- function(s) paste0(substr(s$id,1,7)," \u00b7 ",s$metrics[[step]],
      if (step==1L) paste0(" \u00b7 ",s$question),
      if (step==3L) paste0(" \u00b7 Minimum ",s$values$minimum," for uncoded papers"),
      if (!is.null(s$first) && step>1L) if (step<s$first) " (reused)" else " (rerun)")
    row <- list(project=p$id,id=short_id(),label=paste(label,"comparison"),context=context,
      question=paste("What changed at",paste0(label,"?")),method="local rules",created=stamp(),
      answer=paste(describe(a$summary),describe(b$summary),sep=" / "))
    sqlite(dir,paste0("INSERT INTO conversation(body) VALUES(",sql_text(as_json(row)),");"))
  }
  list(before=a$summary,after=b$summary,rows=rows,
       settings=if (identical(a$summary$values,b$summary$values)) list()
                else settings_diff(a$summary$values,b$summary$values),
       asked=if (!is.null(ask)) row$id,
       thread=c(flow_discussion(other,a$summary,b$summary),flow_discussion(dir,b$summary,a$summary)))
}
