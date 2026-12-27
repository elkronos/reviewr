# Deliberately small CSV dialect for lookup tables. No type inference,
# formula evaluation, missing cells, implicit keys or positional matching.
patch_table <- function(text) {
  lines <- strsplit(text,"\n",fixed=TRUE)[[1L]]
  if (length(lines)<2L || any(grepl('[[:cntrl:]"]|,$',lines)))
    stop("Use a plain CSV table with a header and unquoted cells.")
  rows <- strsplit(lines,",",fixed=TRUE)
  header <- rows[[1L]]
  cells <- unlist(rows,use.names=FALSE)
  if (length(header)<2L || header[1L]!="id" || anyDuplicated(header) ||
      any(lengths(rows)!=length(header)) || any(!nzchar(cells)) ||
      any(nchar(cells)>240L) || any(trimws(cells)!=cells))
    stop("Use id first, unique column names and complete unpadded rows.")
  values <- do.call(rbind,rows[-1L])
  if (anyDuplicated(values[,1L])) stop("Use a unique id for every row.")
  dimnames(values) <- list(values[,1L],header)
  values
}

patch_table_cases <- function(file,before,after,cases) {
  base <- patch_table(before)
  next_table <- patch_table(after)
  if (!identical(dimnames(base),dimnames(next_table)))
    stop("Keep the original CSV columns, row IDs and row order.")
  changed <- base!=next_table
  for (case in cases) if (identical(case$file,file)) {
    if (!case$key %in% rownames(base) || !case$column %in% colnames(base))
      stop("A required CSV case names an unknown row or column.")
    changed[case$key,case$column] <- FALSE
  }
  if (any(changed)) stop("Every changed CSV cell needs an independent case.")
}

patch_table_example <- function(root) {
  dir <- private_dir(tempfile())
  on.exit(unlink(dir,recursive=TRUE,expand=FALSE))
  private_dir(file.path(dir,"scripts"))
  private_dir(file.path(dir,"data"))
  git <- function(...) patch_git(dir,...)
  git(c("init","--quiet","--template="))
  fun <- file.path(dir,"scripts","rate.R")
  table <- file.path(dir,"data","units.csv")
  replace_text(fun,"rate <- function(visits, days) visits * days")
  replace_text(table,c("id,unit","weekend,visits per day","annual,visits per year"))
  git(c("add","--","scripts","data"))
  tree <- trimws(git("write-tree"))
  person <- "Fixture <fixture@example.invalid> 1609459200 +0000"
  object <- paste0("tree ",tree,"\nauthor ",person,"\ncommitter ",person,"\n\nRate example\n")
  commit <- trimws(git(c("hash-object","-w","-t","commit","--stdin"),object))
  git(c("update-ref","HEAD",commit))
  replace_text(fun,"rate <- function(visits, days) visits / days")
  replace_text(table,c("id,unit","weekend,visitors per day","annual,visits per year"))
  diff <- git(c("diff","--no-ext-diff","--no-textconv"))
  git(c("restore","--worktree","--","scripts","data"))
  register_patch(root,dir,commit,read_json(assets("fixtures","rates.json")),diff,TRUE)
}
