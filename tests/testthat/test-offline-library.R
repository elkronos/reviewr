test_that("RV185 worker library paths preserve brackets and literal spaces", {
  base <- private_dir(tempfile())
  path <- private_dir(file.path(base,"R library [1]"))
  other <- private_dir(file.path(base,"R library 1"))
  check <- function() {
    old <- setwd(path)
    on.exit(setwd(old))
    before <- .libPaths()
    on.exit(.libPaths(before),add=TRUE)
    .libPaths(".")
    env <- local_env()
    processx::run(file.path(R.home("bin"),"Rscript"),
      c("--vanilla","-e","cat(.libPaths()[1])"),env=env)$stdout
  }
  found <- check()
  expect_identical(found,normalizePath(path))
  expect_false(identical(found,normalizePath(other)))
})
