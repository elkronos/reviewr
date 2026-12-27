# Synthetic scoring tests. No mock participant responses are written to disk.
source("dev/acceptance.R")
revision <- strrep("a",40)
check <- function(forms) study_score(forms,revision)
refuse <- function(forms,pattern) {
  result <- tryCatch(check(forms),error=identity)
  stopifnot(inherits(result,"error"),grepl(pattern,conditionMessage(result)))
}
forms <- study_forms(revision)
refuse(forms,"Incomplete")
forms$tasks$critical[1] <- "lost note"
refuse(forms,"Critical")
forms$sessions <- transform(forms$sessions,first_time="yes",experience="lower",
                            navigation="keyboard",setup="synthetic")
forms$tasks <- transform(forms$tasks,seconds="45",wrong_turn="none",help="none",
                         completed="yes",explained="yes",critical="none")
stopifnot(all(check(forms)$unaided==5L))
wrong <- forms
wrong$tasks[2,] <- wrong$tasks[1,]
refuse(wrong,"repeated")
wrong$tasks <- forms$tasks[-1,]
refuse(wrong,"Missing")
wrong$tasks <- transform(forms$tasks,revision="other")
refuse(wrong,"mismatched")
wrong <- forms
wrong$sessions$first_time[1] <- "no"
refuse(wrong,"first-time")
wrong$sessions <- transform(forms$sessions,navigation="pointer")
refuse(wrong,"access")
wrong$sessions <- transform(forms$sessions,experience="regular")
refuse(wrong,"experience")
wrong <- forms
wrong$tasks$seconds[4] <- "Inf"
refuse(wrong,"positive")
wrong <- forms
wrong$tasks$critical[6] <- "wrong target"
refuse(wrong,"Critical")
stops <- which(forms$tasks$task=="stop" & startsWith(forms$tasks$id,"D"))
forms$tasks$help[stops[1]] <- "hint"
stopifnot(all(check(forms)$target_met))
forms$tasks$explained[stops[2]] <- "no"
result <- check(forms)
stopifnot(nrow(result)==7L,sum(!result$target_met)==1L,
          result$unaided[result$group=="coding" & result$task=="stop"]==3L)
options(reviewr.assets=normalizePath("inst"))
for (f in list.files("R",pattern="[.]R$",full.names=TRUE)) source(f)
fixture <- tempfile()
d <- study_project(fixture)
stopifnot(identical(readLines(file.path(fixture,"sample")),basename(d)),
          length(writing_read(d)$doc$blocks[[1]]$links)==1L,
          identical(file_hash(file.path(fixture,"Harbor.pdf")),file_hash(file.path(d,"1.pdf"))),
          !identical(file_hash(file.path(fixture,"practice","Replacement.pdf")),file_hash(file.path(d,"1.pdf"))),
          inherits(try(study_project(fixture),silent=TRUE),"try-error"))
cat("PASS  disposable session, blank forms, cohort scoring, missing data and critical stops\n")
# Give the browser the same unstarted 80-source exercise as the moderator.
args <- commandArgs(trailingOnly=TRUE)
if (length(args)) {
  plan <- setdiff(list.dirs(dirname(d),full.names=FALSE,recursive=FALSE),basename(d))
  plan <- plan[grepl("^[0-9a-f]{20}$",plan)]
  stopifnot(length(plan)==1L,length(args)==1L,dir.create(args,mode="0700"),
            file.copy(file.path(dirname(d),plan),args,recursive=TRUE))
}
