# Regenerate the public-safe Unified Model golden trajectories from the
# official CRAN chillR source. Only the two published response functions are
# sourced; no package data or private observations are used.
#
# Example:
#   Rscript test/fixtures/generate_unified_chillr.R \
#     /tmp/chillR /tmp/phenor test/fixtures/unified_chillr_0_77.csv

args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 3L) {
  stop(paste(
    "usage: generate_unified_chillr.R",
    "CHILLR_SOURCE_ROOT PHENOR_SOURCE_ROOT OUTPUT_CSV"
  ))
}

chillr_root <- normalizePath(args[[1]], mustWork = TRUE)
phenor_root <- normalizePath(args[[2]], mustWork = TRUE)
output <- args[[3]]
description <- read.dcf(file.path(chillr_root, "DESCRIPTION"))
version <- unname(description[1L, "Version"])
if (version != "0.77") {
  stop("expected chillR 0.77, received ", version)
}

reference <- file.path(chillr_root, "R", "UnifiedModel.R")
expected_md5 <- "4d4bea56a01d51c8a9031b727facd24f"
source_md5 <- unname(tools::md5sum(reference))
if (source_md5 != expected_md5) {
  stop("unexpected UnifiedModel.R checksum: ", source_md5)
}
source(reference, local = TRUE)

temperature <- c(2:10, rep(15, 21))
parameters <- list(
  ac = 0.05,
  bc = 0.2,
  cc = 5,
  bf = -0.25,
  cf = 12,
  k = -0.08,
  Cr = 3,
  tc = 10
)

run_scenario <- function(name, w) {
  with(parameters, {
    chilling <- ChuineCF(temperature, ac, bc, cc)
    chilling_accumulated <- cumsum(chilling)
    chilling_at_cutoff <- chilling_accumulated[[tc]]
    forcing_requirement <- ChuineFstar(chilling_at_cutoff, w, k)
    forcing <- ChuineCF(temperature, 0, bf, cf)

    # Both chillR's t1:tend slice and phenor's cumulative mask include the
    # daily interval on which Cstar is first reached.
    forcing_mask <- chilling_accumulated >= Cr
    forcing_accumulated <- cumsum(forcing * forcing_mask)
    release_interval <- which(forcing_mask)[[1L]]
    event_interval <- which(forcing_accumulated >= forcing_requirement)[[1L]]
    boundary <- 0:event_interval

    data.frame(
      scenario = name,
      boundary = boundary,
      temperature = temperature[boundary + 1L],
      chilling = chilling[boundary + 1L],
      forcing = forcing[boundary + 1L],
      chilling_accumulated = c(0, chilling_accumulated)[boundary + 1L],
      forcing_accumulated = c(0, forcing_accumulated)[boundary + 1L],
      chilling_at_cutoff = chilling_at_cutoff,
      forcing_requirement = forcing_requirement,
      dormancy_released = boundary >= release_interval,
      match = boundary >= event_interval,
      release_interval = release_interval,
      event_interval = event_interval,
      w = w,
      stringsAsFactors = FALSE
    )
  })
}

fixture <- rbind(
  run_scenario("event_after_cutoff", w = 5),
  run_scenario("event_before_cutoff", w = 0.5)
)

# Cross-check the two event indices against phenor's independent full `UN`
# implementation. Pin both the repository commit and the source checksum so a
# future upstream change cannot silently redefine the fixture.
phenor_reference <- file.path(phenor_root, "R", "phenology_models.R")
phenor_expected_sha256 <-
  "dab7acf02591f2d0c4b316fbf673c61a13e1195b8b0631e99630f3d78d7188af"
phenor_sha256 <- unname(tools::sha256sum(phenor_reference))
if (phenor_sha256 != phenor_expected_sha256) {
  stop("unexpected phenor phenology_models.R checksum: ", phenor_sha256)
}
phenor_description <- read.dcf(file.path(phenor_root, "DESCRIPTION"))
phenor_version <- unname(phenor_description[1L, "Version"])
if (phenor_version != "1.4") {
  stop("expected phenor 1.4, received ", phenor_version)
}
phenor <- new.env(parent = globalenv())
phenor$shape_model_output <- function(data, doy) doy
sys.source(phenor_reference, envir = phenor)
phenor_data <- list(
  Ti = matrix(temperature, ncol = 1L),
  doy = seq_along(temperature)
)
phenor_fixed <- with(parameters, c(tc, ac, bc, cc, bf, cf))
phenor_events <- c(
  event_after_cutoff = phenor$UN(
    c(phenor_fixed, 5, parameters$k, parameters$Cr), phenor_data
  ),
  event_before_cutoff = phenor$UN(
    c(phenor_fixed, 0.5, parameters$k, parameters$Cr), phenor_data
  )
)
if (!identical(unname(phenor_events), c(14L, 8L))) {
  stop("unexpected phenor UN events: ", paste(phenor_events, collapse = ", "))
}

format_number <- function(x) sprintf("%.17g", x)
rows <- vapply(seq_len(nrow(fixture)), function(index) {
  paste(
    fixture$scenario[[index]],
    fixture$boundary[[index]],
    format_number(fixture$temperature[[index]]),
    format_number(fixture$chilling[[index]]),
    format_number(fixture$forcing[[index]]),
    format_number(fixture$chilling_accumulated[[index]]),
    format_number(fixture$forcing_accumulated[[index]]),
    format_number(fixture$chilling_at_cutoff[[index]]),
    format_number(fixture$forcing_requirement[[index]]),
    tolower(fixture$dormancy_released[[index]]),
    tolower(fixture$match[[index]]),
    fixture$release_interval[[index]],
    fixture$event_interval[[index]],
    format_number(fixture$w[[index]]),
    sep = ","
  )
}, character(1))

metadata <- c(
  "# source=CRAN chillR 0.77 R/UnifiedModel.R",
  paste0("# source_md5=", source_md5),
  "# archive_sha256=32c92b04bea4741a955e4e19d893fd2527ad50ca549e0fed8ffc1dc4496adb69",
  "# crosscheck=phenor 1.4 UN commit 5637b046c7073a9bc6624a2ccb531977605dfa9f",
  paste0("# phenor_source_sha256=", phenor_sha256),
  "# interval_contract=row i acts over boundary i-1 to i; boundary zero is prepended",
  "# parameters=ac:0.05,bc:0.2,cc:5,bf:-0.25,cf:12,k:-0.08,Cr:3,tc:10",
  paste(
    "scenario,boundary,temperature,chilling,forcing,chilling_accumulated,",
    "forcing_accumulated,chilling_at_cutoff,forcing_requirement,",
    "dormancy_released,match,release_interval,event_interval,w",
    sep = ""
  )
)
dir.create(dirname(output), recursive = TRUE, showWarnings = FALSE)
writeLines(c(metadata, rows), output, useBytes = TRUE)
