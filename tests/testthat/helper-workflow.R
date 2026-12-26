flow_fixture <- function(coded=FALSE) {
  root <- private_dir(tempfile())
  id <- if (coded) citation_trial(root) else new_plan(root,"How did weekend visits change?",example_files())
  dir <- job_path(root,id)
  open_project(dir)
  flow_finish(dir)
  dir
}

flow_finish <- function(d) {
  w <- start_worker(d)
  w$wait(25000)
  state <- job_status(d)
  stopifnot(state$state=="complete",w$get_exit_status()==0L)
  state
}

proposal9 <- function(d,indices=seq_along(p$papers),question=p$question,
                      values=workflow_values(p),restart="Auto") {
  p <- check_plan(d)
  edit <- list(indices=indices,question=question,values=values,restart=restart)
  flow_preview(d,workflow_version(p),edit)
}

fork9 <- function(d,x=proposal9(d)) {
  id <- flow_save(d,x)
  child <- job_path(dirname(d),id)
  open_project(child)
  child
}
