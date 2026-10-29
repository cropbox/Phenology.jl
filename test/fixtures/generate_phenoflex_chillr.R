# Regenerate the public-safe PhenoFlex golden trajectory from the official
# CRAN chillR source. This script compiles only src/PhenoFlex.cpp, so it needs
# Rcpp but not chillR's unrelated data-processing dependencies.
#
# Example:
#   Rscript test/fixtures/generate_phenoflex_chillr.R \
#     /tmp/chillR test/fixtures/phenoflex_chillr_0_77.csv

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 2L) {
  stop("usage: generate_phenoflex_chillr.R CHILLR_SOURCE_ROOT OUTPUT_CSV")
}

source_root <- normalizePath(args[[1]], mustWork = TRUE)
output <- args[[2]]
description <- read.dcf(file.path(source_root, "DESCRIPTION"))
version <- unname(description[1L, "Version"])
if (version != "0.77") {
  stop("expected chillR 0.77, received ", version)
}

cpp <- file.path(source_root, "src", "PhenoFlex.cpp")
expected_md5 <- "ba3eedd7d0c69cbd2cf4ae7e04968de5"
source_md5 <- unname(tools::md5sum(cpp))
if (source_md5 != expected_md5) {
  stop("unexpected PhenoFlex.cpp checksum: ", source_md5)
}

Rcpp::sourceCpp(cpp)

run_scenario <- function(name, temperature, times, yc, zc) {
  full <- PhenoFlex(
    temp = temperature,
    times = times,
    yc = yc,
    zc = zc,
    stopatzc = FALSE,
    basic_output = FALSE
  )
  event <- PhenoFlex(
    temp = temperature,
    times = times,
    yc = yc,
    zc = zc,
    stopatzc = TRUE,
    basic_output = TRUE
  )$bloomindex
  data.frame(
    scenario = name,
    step = seq_along(temperature),
    elapsed_hour = times - times[[1L]],
    temperature = temperature,
    precursor = full$x,
    chill = full$y,
    forcing = full$z,
    bloomindex = event,
    stringsAsFactors = FALSE
  )
}

hourly_temperature <- c(rep(5, 49), rep(20, 48))
hourly <- run_scenario(
  "hourly_transition",
  hourly_temperature,
  seq_along(hourly_temperature),
  yc = 1,
  zc = 2
)
daily <- run_scenario(
  "daily_constant",
  rep(10, 5),
  1 + 24 * (0:4),
  yc = 40,
  zc = 1e6
)
fixture <- rbind(hourly, daily)

format_number <- function(x) sprintf("%.17g", x)
rows <- vapply(seq_len(nrow(fixture)), function(index) {
  paste(
    fixture$scenario[[index]],
    fixture$step[[index]],
    format_number(fixture$elapsed_hour[[index]]),
    format_number(fixture$temperature[[index]]),
    format_number(fixture$precursor[[index]]),
    format_number(fixture$chill[[index]]),
    format_number(fixture$forcing[[index]]),
    fixture$bloomindex[[index]],
    sep = ","
  )
}, character(1))

metadata <- c(
  "# source=CRAN chillR 0.77 src/PhenoFlex.cpp",
  paste0("# source_md5=", source_md5),
  "# archive_sha256=32c92b04bea4741a955e4e19d893fd2527ad50ca549e0fed8ffc1dc4496adb69",
  "scenario,step,elapsed_hour,temperature,precursor,chill,forcing,bloomindex"
)
dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
writeLines(c(metadata, rows), output, useBytes = TRUE)
