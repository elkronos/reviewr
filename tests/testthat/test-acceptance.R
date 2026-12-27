test_that("RV174 changing the cited words or page never reuses old highlights", {
  path <- tempfile(fileext = ".pdf")
  grDevices::pdf(path)
  graphics::plot.new()
  graphics::text(.5, .5, "Weekend visits reached 512")
  grDevices::dev.off()
  load <- page_cache()
  claim <- list(file = basename(path), id = "claim-1", hash = file_hash(path),
                page = 1, quote = "Weekend visits reached 512")
  read <- function() load(dirname(path), claim, 1L)
  expect_length(read()$boxes, 4)
  claim$quote <- "512"
  expect_length(read()$boxes, 1)
  claim$page <- 2
  expect_length(read()$boxes, 0)
  claim$page <- 1
  claim$quote <- "An unsupported number"
  expect_length(read()$boxes, 0)
})

test_that("RV175 the cache evicts the least recent pages and skips oversized or failed renders", {
  calls <- integer()
  render <- function(path, page, quote) {
    calls <<- c(calls, page)
    if (page == 5) stop("unavailable")
    list(png = strrep(letters[page], if (page == 4) 50000 else 10000))
  }
  load <- page_cache(max_bytes = 26000, render = render)
  claim <- list(file = "test.pdf", id = "claim-1", hash = "hash", page = 1, quote = "word")
  read <- function(page) load("sample", claim, page)
  for (page in c(1, 2, 1, 3, 1, 2)) invisible(read(page))
  expect_identical(calls, c(1, 2, 3, 2))
  expect_length(environment(load)$recent, 2)
  expect_lte(as.numeric(utils::object.size(environment(load)$recent)), 26000)
  expect_equal(nchar(read(4)$png), 50000)
  expect_null(read(5))
  expect_null(read(5))
  for (page in c(1, 2, 4)) invisible(read(page))
  expect_identical(calls, c(1, 2, 3, 2, 4, 5, 5, 4))
  expect_length(environment(load)$recent, 2)
})
