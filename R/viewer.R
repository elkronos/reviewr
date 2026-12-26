# Use positions only when the phrase maps to a unique, whole sequence of
# words on the cited page. The text view remains available in every case.
quote_boxes <- function(words, quote, size) {
  if (!nrow(words) || !nzchar(quote)) return(list())
  tokens <- strsplit(quote, " ", fixed = TRUE)[[1L]]
  last <- length(tokens)
  endings <- paste0(tokens[last],c("",",",".",";",":","!","?"))
  starts <- if (last==1L) which(words$text %in% endings) else which(words$text == tokens[1L])
  if (length(starts) > 10000L) return(list())
  starts <- starts[starts + length(tokens) - 1L <= nrow(words)]
  hits <- starts[vapply(starts, function(start) {
    actual <- words$text[start + seq_along(tokens) - 1L]
    actual[last] %in% endings && identical(actual[-last],tokens[-last])
  }, logical(1))]
  if (length(hits) != 1L) return(list())
  box <- words[hits[1L] + seq_along(tokens) - 1L, ]
  x <- (box$x - size$left) / size$width
  y <- (box$y - size$top) / size$height
  w <- box$width / size$width
  h <- box$height / size$height
  if (!isTRUE(all(x >= 0 & y >= 0 & w > 0 & h > 0 & x+w <= 1 & y+h <= 1)))
    return(list())
  lapply(seq_along(tokens), function(i) list(x = x[i], y = y[i], w = w[i], h = h[i]))
}

pdf_page <- function(path, page, quote) {
  # Some macOS installations of Poppler have no system fontconfig file.
  if (identical(Sys.info()[["sysname"]], "Darwin") &&
      !nzchar(Sys.getenv("FONTCONFIG_FILE")) && !nzchar(Sys.getenv("FONTCONFIG_PATH")) &&
      !any(file.exists(c("/etc/fonts/fonts.conf", "/opt/homebrew/etc/fonts/fonts.conf",
                         "/usr/local/etc/fonts/fonts.conf")))) {
    Sys.setenv(FONTCONFIG_FILE = assets("fonts", "mac.conf"))
    on.exit(Sys.unsetenv("FONTCONFIG_FILE"))
  }
  config <- pdftools::poppler_config()
  if (!isTRUE(config$can_render)) return(NULL)
  size <- pdftools::pdf_pagesize(path)[page, ]
  side <- max(size$width, size$height)
  if (!is.finite(side) || side <= 0 || side > 3500) return(NULL)
  dpi <- min(168, floor(72 * 1440 / side))
  pixels <- pdftools::pdf_render_page(path, page, dpi = dpi)
  boxes <- list()
  if (!is.null(quote) && isTRUE(config$has_pdf_data)) {
    boxes <- tryCatch(quote_boxes(pdftools::pdf_data(path)[[page]], quote, size),
                      error = function(e) list())
  }
  list(png = jsonlite::base64_enc(png::writePNG(pixels)),
       width = dim(pixels)[2], height = dim(pixels)[3], boxes = boxes)
}

# Each session holds at most three page images. Never use a cache entry until
# source_view has checked the current file hash.
page_cache <- function() {
  recent <- list()
  function(dir, claim, page) {
    key <- paste(basename(dir), claim$id, claim$hash, page, sep = "/")
    if (!is.null(recent[[key]])) return(recent[[key]])
    quote <- if (page == claim$page) claim$quote else NULL
    result <- tryCatch(pdf_page(file.path(dir, claim$file), page, quote),
                       error = function(e) NULL)
    recent[[key]] <<- result
    if (length(recent) > 3L) recent <<- recent[-1L]
    result
  }
}
