
flow_copy_refs <- function(child,plan,refs) {
  for (i in seq_along(plan$papers)) {
    source <- plan$lineage$indices[[i]]
    ref <- refs[[as.character(source)]]
    if (is.null(ref)) next
    if (!identical(ref$hash,plan$papers[[i]]$hash)) stop("A reference belongs to another paper.")
    inherited <- list(project=plan$id,index=i,file=ref$file,hash=ref$hash,original=ref$original,
      before=ref$original,fields=ref$fields,revision=1L,changes=as.list(names(ref$fields)),
      reason="Inherited the saved citation fields from the parent review.",
      origin=list(project=plan$lineage$parent,index=source,revision=ref$revision),
      actor="workflow",updated_at=plan$created,affected=list())
    sqlite(child,paste0("INSERT INTO reference_history VALUES(",i,",1,",sql_text(as_json(inherited)),");"))
  }
}

# Build a self-contained child under a staging root. Only verified, complete
# prefixes can cross the boundary. Never copy verdicts, notes or writing.
flow_save <- function(dir,preview,method="form") project_lock(dir,{
  if (!isTRUE(method %in% c("form","conversation"))) stop("Unknown revision method.")
  fresh <- flow_preview(dir,preview$version,preview$edit)
  if (!identical(preview,fresh)) stop("The workflow or original review changed. Preview it again.")
  root <- dirname(dir)
  staging <- private_dir(tempfile(".revision-",root))
  on.exit(unlink(staging,recursive=TRUE,expand=FALSE))
  plan <- fresh$plan
  plan$id <- short_id()
  plan$created <- stamp()
  plan$lineage <- fresh$link
  if (!is.null(plan[["settings"]])) {
    diff <- settings_diff(workflow_defaults(),fresh$values)
    plan$settings_history <- list(list(revision=1L,actor="human",method=method,created=plan$created,
                  changes=fresh$values[vapply(diff,function(row) row$key,"")],diff=diff))
  }
  child <- private_dir(job_path(staging,plan$id))
  parent <- check_plan(dir)
  for (i in seq_along(plan$papers)) {
    src <- parent$papers[[fresh$link$indices[[i]]]]
    if (!file.copy(file.path(dir,src$file),file.path(child,plan$papers[[i]]$file)) ||
        !original_unchanged(child,plan$papers[[i]])) stop("A paper changed while creating the revision.")
  }
  for (name in names(fresh$link$receipts)) {
    receipt <- read_json(file.path(dir,name))
    if (!identical(file_hash(file.path(dir,name)),fresh$link$receipts[[name]]) ||
        !all(grepl("^(pages-[0-9]+[.]json|excerpt-[0-9]+[.]txt|stage-[234][.]json)$",names(receipt))))
      stop("A reusable checkpoint changed. Preview again.")
    copy_parts(dir,child,c(name,names(receipt)))
  }
  write_json(file.path(child,"plan.json"),plan)
  write_json(file.path(child,"status.json"),list(state="planned",step=1L))
  plan <- check_plan(child)
  write_json(file.path(child,"recipe.json"),workflow_recipe(plan))
  last <- verify_steps(child,plan)
  flow_start(child,plan,job_status(child),last)
  init_reviews(child)
  refs <- latest_references(dir)
  if (!identical(workflow_version(refs),preview$references)) stop("Citation fields changed. Preview again.")
  flow_copy_refs(child,plan,refs)
  if (!file.rename(child,job_path(root,plan$id))) stop("Could not publish the workflow revision.")
  plan$id
})
