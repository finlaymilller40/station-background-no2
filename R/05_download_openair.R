# 05_download_openair.R
# Snapshot openair site metadata and annual NO2 statistics, 2022-2025.
#
# Networks (DECISIONS.md D12): AURN, SAQN (Scotland), WAQN (Wales), AQE (Air
# Quality England). Every network is required: if one cannot be downloaded the
# script stops rather than building without it (D13). The one exception is WAQN
# (D22): if it is still unavailable once Step 5 is finished, run with
# OPENAIR_SKIP_SOURCES=waqn to build without it; the manifest records the skip.
#
# Outputs (committed; D16), in data/raw/openair/:
#   openair_meta_no2.csv.gz    NO2 site metadata (one row per network site, as served)
#   openair_annual_no2.csv.gz  annual mean NO2 and data capture, per site-year
#   manifest.csv               openair version and download time
# If the outputs already exist this script does nothing, unless the environment
# variable OPENAIR_REFRESH=true is set.
#
# Source: openair (Carslaw & Ropkins), data from Defra UK-AIR / Ricardo and the
# devolved administrations' networks (Open Government Licence).

suppressPackageStartupMessages({
  library(openair)
  library(dplyr)
  library(readr)
  library(purrr)
})

SOURCES <- c("aurn", "saqn", "waqn", "aqe")
YEARS   <- 2022:2025

out_dir <- Sys.getenv("OPENAIR_DIR", "data/raw/openair")
# Networks to leave out, comma-separated. Only "waqn" is allowed (D22); the
# skipped networks are recorded in the manifest (networks_skipped).
skip <- trimws(strsplit(tolower(Sys.getenv("OPENAIR_SKIP_SOURCES")), ",")[[1]])
skip <- skip[skip != ""]
if (length(setdiff(skip, "waqn")))
  stop("OPENAIR_SKIP_SOURCES may only contain 'waqn' (DECISIONS.md D22); got: ",
       paste(skip, collapse = ", "), call. = FALSE)
sources <- setdiff(SOURCES, skip)
if (length(skip)) message("Building without network(s): ", paste(skip, collapse = ", "), " (D22)")

meta_f <- file.path(out_dir, "openair_meta_no2.csv.gz")
ann_f  <- file.path(out_dir, "openair_annual_no2.csv.gz")
man_f  <- file.path(out_dir, "manifest.csv")

refresh <- tolower(Sys.getenv("OPENAIR_REFRESH")) == "true"
if (file.exists(meta_f) && file.exists(ann_f) && !refresh) {
  man <- read_csv(man_f, show_col_types = FALSE)
  message("openair snapshot already present (downloaded ", man$downloaded_utc[1],
          "). Nothing to do; set OPENAIR_REFRESH=true to download again.")
} else {
  dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
  t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

  fail <- function(src, what, e) {
    stop("Could not download ", what, " for network '", src, "': ", conditionMessage(e),
         "\nAll networks are required (DECISIONS.md D13). Try again later.", call. = FALSE)
  }

  meta <- map_dfr(sources, function(src) {
    m <- tryCatch(suppressWarnings(importMeta(source = src, all = TRUE)), error = function(e) fail(src, "metadata", e))
    if (is.null(m) || nrow(m) == 0) fail(src, "metadata", simpleError("no rows returned"))
    m |> filter(variable == "NO2") |>
      transmute(source, code, site, site_type, latitude, longitude,
                start_date = as.Date(start_date), end_date = as.Date(end_date),
                ratified_to = as.Date(ratified_to), zone, agglomeration, local_authority)
  })

  ann <- map_dfr(sources, function(src) {
    a <- tryCatch(suppressWarnings(importUKAQ(site = "all", year = YEARS, source = src,
                                              data_type = "annual", pollutant = "no2", progress = FALSE)),
                  error = function(e) fail(src, "annual statistics", e))
    if (is.null(a) || nrow(a) == 0) fail(src, "annual statistics", simpleError("no rows returned"))
    a |> transmute(source, code, site, year = as.integer(format(date, "%Y")), no2, no2_capture)
  })

  write_csv(meta, meta_f)
  write_csv(ann, ann_f)
  write_csv(tibble(openair_version = as.character(packageVersion("openair")),
                   downloaded_utc = t0,
                   networks = paste(sources, collapse = ";"),
                   networks_skipped = paste(skip, collapse = ";"),
                   years = paste(range(YEARS), collapse = "-")), man_f)
  message("Wrote ", meta_f, " (", nrow(meta), " rows) and ", ann_f, " (", nrow(ann), " rows)")
  print(count(ann |> filter(!is.na(no2)), source, year) |> tidyr::pivot_wider(names_from = year, values_from = n))
}
