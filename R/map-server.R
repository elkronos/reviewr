map_offer <- function(dir,map,step,patch) {
  if (!isTRUE(map$editable) || !isTRUE(map$latest) || !is.numeric(step) || !isTRUE(step %in% 1:4))
    stop("Choose the current plan or a completed run to preview a revision.")
  allowed <- list("pause","gather",c("screen","minimum"),"extract")[[step]]
  if (!is.list(patch) || !length(patch) || is.null(names(patch)) || !all(names(patch) %in% allowed))
    stop("This setting is not available for this step.")
  plan <- check_plan(dir)
  if (map$state=="planned") {
    offer <- settings_preview(dir,map$version,patch)
    return(list(revision=FALSE,value=offer,view=offer))
  }
  if (!identical(job_status(dir)$attempt,map$attempt)) stop("The attempt changed. Inspect it again.")
  v <- workflow_patch(workflow_values(plan),patch,has_uncoded(plan))
  if (identical(v,workflow_values(plan))) stop("Change a setting to preview its effect.")
  proposal <- flow_preview(dir,map$version,list(values=v,question=plan$question,restart="Auto",
                                               indices=seq_along(plan$papers)))
  list(revision=TRUE,value=proposal,view=proposal$view)
}

map_question <- function(dir,map,step,question) {
  if (!is.numeric(step) || !isTRUE(step %in% 1:5) || !map_scalar(question) ||
      !nzchar(trimws(question)) || nchar(question)>500L) stop("Ask a short question about the selected step.")
  node <- map$nodes[[step]]
  patch <- setting_request(step,question)
  offer <- if (!is.null(patch)) map_offer(dir,map,step,patch)
  metric <- if (is.null(node$metric)) "Measurement unavailable." else node$metric
  answer <- if (!is.null(offer)) "Review the proposed setting below. Nothing has changed." else
    if (grepl("what|why|how|explain|status|check|summar",question,ignore.case=TRUE))
      paste(c(node$name,node$state,metric,node$summary,unlist(node$warnings),
              vapply(node$settings,function(x) paste(x$name,x$value),"")),collapse=" / ")
    else "Ask what happened here, or request one of this step's listed settings."
  ctx <- list(type="step",step=as.integer(step),label=node$name,version=map$version,
              attempt=map$attempt,state=map$state,summary=metric,revision=workflow_info(dir)$revision,
              links=list(),done=node$ready)
  row <- list(project=basename(dir),id=short_id(),label=node$name,context=ctx,
              question=trimws(question),answer=answer,created=stamp(),method="local rules")
  sqlite(dir,paste0("INSERT INTO conversation(body) VALUES(",sql_text(as_json(row)),");"))
  list(offer=offer,answer=answer)
}

map_server <- function(input,session,root,current) {
  state <- new.env(parent=emptyenv())
  send <- function(name,x) session$sendCustomMessage(name,x)
  shiny::observeEvent(input$mapAction,{
    x <- input$mapAction
    reply <- function(data) send("mapReply",list(request=x$request,data=data))
    tryCatch({
      previous <- state$pending
      state$pending <- NULL
      if (x$op=="patch") {
        reply(list(map=map_patch(job_path(patch_dir(root),x$id),x$revision)))
      } else {
        if (is.null(current()) || !identical(x$project,current())) stop("Reopen the selected review.")
        dir <- job_path(root,current())
        if (x$op=="read") {
          reply(list(map=map_reading(dir,x$attempt)))
        } else if (x$op=="save") {
          if (is.null(previous) || !identical(previous$token,x$token) ||
              !identical(previous$value$project,current())) stop("Preview this change again.")
          if (previous$revision) {
            id <- flow_save(dir,previous$value,previous$method)
            send("recent",list(reviews=recent_plans(root)))
            reply(list(saved=id))
          } else {
            settings_commit(dir,previous$value,previous$method)
            send("job",catalogue(dir))
            reply(list(applied=TRUE))
          }
        } else if (x$op %in% c("ask","preview")) {
          map <- map_reading(dir,if (identical(x$attempt,"planned")) "current" else x$attempt)
          if (!identical(map$version,x$version) || !identical(map$attempt,x$attempt) ||
              !identical(map$state,x$state)) stop("The selected run changed. Refresh the map.")
          answer <- NULL
          if (x$op=="ask") {
            result <- map_question(dir,map,x$step,x$question)
            offer <- result$offer
            answer <- result$answer
            send("thread",list(project=current(),entries=thread_summary(read_thread(dir))))
          } else offer <- map_offer(dir,map,x$step,x$patch)
          if (!is.null(offer)) {
            offer$token <- short_id()
            offer$method <- if (x$op=="ask") "conversation" else "form"
            state$pending <- offer
          }
          reply(list(answer=answer,view=offer$view,revision=offer$revision,token=offer$token))
        } else stop("Reopen the workflow map.")
      }
    },error=function(e) reply(list(error=conditionMessage(e))))
  })
}
