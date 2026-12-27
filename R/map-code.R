# The replay input has already passed coding_summary(). A local result
# names no functions or files. Sequence is not evidence of a data edge.
map_replay <- function(x) {
  nodes <- lapply(seq_along(x$rounds),function(i) {
    r <- x$rounds[[i]]
    count <- map_count(r$fails)
    step <- map_count(r$step)
    num <- map_count(r$round)
    list(id=paste0("round-",i),name=paste("Attempt",i),step=i,state=r$verdict,
      summary=if (isTRUE(x$example)) r$detail else "Recorded test verdict. Private run text is excluded.",
      fun=if (isTRUE(x$example)) "f() / scripted check",
      metric=if (!is.null(count)) paste(count,if (count==1) "failure" else "failures"),
      inputs=list(),output="Test verdict",
      settings=list(list(name="Recorded round",value=num),list(name="Runner step",value=step),
                    list(name="Run calls (total)",value=map_count(x$calls))),
      metrics=list(ms=NULL,calls=NULL,usd=NULL),
      records=list(list(name=if (isTRUE(x$example)) x$test else "Saved verdict",
                        info=if (isTRUE(x$example)) paste("f(x) =",x$changes[[i]]) else r$verdict)),
      warnings=as.list(c(if (r$verdict=="failed") "The recorded check failed. Inspect this attempt before the next one.",
        if (is.null(num) || is.null(step)) "Some attempt identifiers are missing. Showing file order.")))
  })
  list(type="coding",id=workflow_version(x),title=x$title,engine=x$engine,nodes=nodes,
       step=length(nodes),state=x$status)
}

# Never present a superseded verdict as a certificate for the current patch.
# Match each attempt to its own pinned request, predecessor list and result.
map_patch_check <- function(dir,p,s,i) {
  item <- s$history[[i]]
  path <- job_path(dir,item$id)
  request <- file.path(path,"request.json")
  result <- file.path(path,"result.json")
  if (file.exists(file.path(path,"cancel")) || !file.exists(request) || !file.exists(result) ||
      !identical(file_hash(request),item$key) || !identical(file_hash(result),item$result)) return(NULL)
  req <- read_json(request)
  output <- read_json(result)
  if (!identical(req$previous,patch_hash(as_json(s$history[seq_len(i-1L)]))) ||
      !identical(req$id,s$id) || !identical(req$pin,s$pin) || !identical(req$contract,p$contract) ||
      !identical(req$baseCommit,p$base) || !identical(req$revision,item$revision) ||
      !identical(req$selected,item$selected) || !identical(req$patch,item$hash) ||
      !identical(req$tree,item$tree) || !identical(output$request,item$key)) return(NULL)
  verdict <- patch_compare(p$manifest$cases,output)
  if (!identical(verdict,item$verdict)) return(NULL)
  list(verdict=verdict,engine=req$engine)
}

map_patch <- function(dir,revision) project_lock(dir,{
  data <- patch_read(dir)
  p <- data$pin
  s <- data$state
  if (!identical(s$revision,revision)) stop("The patch selection changed. Reopen the task.")
  nodes <- lapply(seq_along(s$history),function(i) {
    item <- s$history[[i]]
    checked <- tryCatch(map_patch_check(dir,p,s,i),error=function(e) NULL)
    verdict <- checked$verdict
    results <- verdict$rows
    failures <- sum(vapply(results,function(x) x$outcome %in% c("new failure","existing failure"),logical(1)))
    records <- lapply(results,function(x) {
      test <- p$manifest$cases[[match(x$id,vapply(p$manifest$cases,function(t) t$id,""))]]
      label <- if (endsWith(test$file,".csv")) paste(test$key,test$column,sep=" / ") else
        paste0(test$fn,"(",paste(unlist(test$input),collapse=", "),")")
      list(name=label,info=paste(x$before,"to",x$after,"/",x$outcome),
           file=test$file,hunks=unname(lapply(Filter(function(h)
             identical(h$file,test$file) && h$id %in% unlist(item$selected),p$hunks),function(h) h$id)))
    })
    list(id=item$id,name=paste("Check",i),step=i,
      state=if (is.null(verdict)) "Unconfirmed" else verdict$status,
      summary=if (length(results)) "Compared the pinned base and selected patch twice against the same independent cases."
              else "Complete matching check evidence is unavailable.",
      fun="patch_compare()",inputs=list(),output="Independent case results",
      metric=if (length(results)) paste(failures,"failed of",length(results)),
      settings=list(list(name="Base",value=substr(p$base,1,10)),
                    list(name="Changes",value=paste(unlist(item$selected),collapse=", ")),
                    list(name="Repeats per version",value=checked$engine$repeats),
                    list(name="Runner",value=if (!is.null(checked)) substr(checked$engine$runner,1,10))),
      metrics=list(ms=map_elapsed(item$created,item$ended),calls=NULL,usd=NULL),
      records=records,fingerprint=item$tree,selected=item$selected,
      warnings=as.list(c(if (!identical(item$hash,s$candidate$hash)) "Earlier selection. These checks do not cover the current patch.",
                         if (failures) "A required case failed.",
                         if (!identical(verdict$status,"passed")) "This result cannot authorize delivery.")))
  })
  list(type="patch",id=p$id,title=p$manifest$title,engine=NULL,nodes=nodes,
       step=length(nodes),state=s$status)
})
