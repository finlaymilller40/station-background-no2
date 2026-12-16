# 11b_download_station_usage.R
# Download ORR "Estimates of station usage" and write the small extract that R/12
# uses for station footfall (Stage 1, Step 6; DECISIONS.md D65).
#
# Source:
#   Office of Rail and Road, Estimates of station usage, Table 1415a: time series of
#   passenger entries and exits by station, Great Britain, April 1997 to March 2026,
#   https://dataportal.orr.gov.uk/statistics/usage/estimates-of-station-usage/
#   (Open Government Licence v3.0). Entries + exits only; interchanges (Table 1415b)
#   are not used.
#
# Outputs:
#   data/raw/orr/full/table-1415-...ods         full download (ignored by git)
#   data/raw/orr/manifest.csv                   URL, download time, size, SHA-256,
#                                               publication date read from the cover sheet
#   data/raw/orr/orr_station_usage_extract.csv  every station's entries + exits for the
#       financial years April 2022 to March 2026 (committed)
# Does nothing if the extract exists, unless ORR_REFRESH=true.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
})

FYS <- c("Apr 2022 to Mar 2023", "Apr 2023 to Mar 2024",
         "Apr 2024 to Mar 2025", "Apr 2025 to Mar 2026")

dir_o <- "data/raw/orr"
dir_f <- file.path(dir_o, "full")
man_f <- file.path(dir_o, "manifest.csv")
ext_f <- file.path(dir_o, "orr_station_usage_extract.csv")
ods_f <- file.path(dir_f, "table-1415-time-series-of-passenger-entries-and-exits-and-interchanges-by-station.ods")

ORR_URL <- "https://dataportal.orr.gov.uk/media/1908/table-1415-time-series-of-passenger-entries-and-exits-and-interchanges-by-station.ods"

refresh <- tolower(Sys.getenv("ORR_REFRESH")) == "true"
if (file.exists(ext_f) && !refresh) {
  message("ORR station usage extract already present. Nothing to do; set ORR_REFRESH=true to download again.")
} else {
  dir.create(dir_f, showWarnings = FALSE, recursive = TRUE)

  # Same download pattern as R/07 and R/10 (D21)
  t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  part <- paste0(ods_f, ".part")
  for (attempt in 1:4) {
    h <- curl::new_handle(low_speed_limit = 1024, low_speed_time = 120, connecttimeout = 60,
                          failonerror = TRUE, followlocation = TRUE, useragent = "R (curl)")
    err <- tryCatch({ curl::curl_download(ORR_URL, part, quiet = TRUE, handle = h); NULL },
                    error = function(e) conditionMessage(e))
    if (is.null(err)) { file.rename(part, ods_f); break }
    unlink(part)
    if (attempt == 4) stop("Download failed after 4 attempts: ", ORR_URL, "\n  Last error: ", err)
    message("Retrying (", attempt, "): ", err)
    Sys.sleep(10 * attempt)
  }

  # Publication date and coverage, from the cover sheet
  cover <- suppressMessages(readODS::read_ods(ods_f, sheet = "Cover_sheet", col_names = FALSE))
  cover_txt <- unlist(cover, use.names = FALSE)
  cover_txt <- cover_txt[!is.na(cover_txt)]
  pub  <- grep("initially published", cover_txt, value = TRUE)
  revs <- grep("revisions to the data", cover_txt, value = TRUE)
  if (length(pub) != 1) stop("Could not find the publication date on the cover sheet.")
  if (!any(grepl("April 2025 to March 2026", cover_txt)))
    stop("The table does not cover April 2025 to March 2026.")

  write_csv(tibble(file = basename(ods_f), url = ORR_URL, downloaded_utc = t0,
                   bytes = file.size(ods_f), sha256 = digest::digest(file = ods_f, algo = "sha256"),
                   publication = pub, revisions = paste(revs, collapse = " ")),
            man_f)

  # ---- Table 1415a: entries and exits ------------------------------------------
  x <- suppressMessages(readODS::read_ods(ods_f, sheet = "1415a_Entries_and_Exits",
                                          col_names = FALSE, col_types = NA))
  hdr_row <- which(x[[1]] == "Sort")
  stopifnot(length(hdr_row) == 1)
  hdr <- unlist(x[hdr_row, ], use.names = FALSE)
  hdr <- gsub("\\s+", " ", hdr)
  hdr <- sub(" \\[b\\]$", "", hdr)          # 2022-23 carries [b], break in series (D65)
  body <- x[(hdr_row + 1):nrow(x), ]
  names(body) <- hdr
  need <- c("Station name", "Three Letter Code (TLC)", "National Location Code (NLC)",
            "Region", "Local authority: district or unitary", FYS)
  miss <- setdiff(need, names(body))
  if (length(miss)) stop("Columns missing from Table 1415a: ", paste(miss, collapse = ", "))

  ext <- body |>
    select(all_of(need)) |>
    rename(orr_station_name = `Station name`, tlc = `Three Letter Code (TLC)`,
           nlc = `National Location Code (NLC)`, region = Region,
           local_authority = `Local authority: district or unitary`) |>
    filter(!is.na(orr_station_name)) |>
    pivot_longer(all_of(FYS), names_to = "financial_year", values_to = "value_raw") |>
    mutate(fy_start_year = as.integer(sub("^Apr (\\d{4}).*", "\\1", financial_year)),
           value_raw = trimws(as.character(value_raw)),
           # [x] not available, [z] not applicable: kept as markers, value blank
           entries_exits = suppressWarnings(as.numeric(gsub(",", "", value_raw))),
           marker = ifelse(is.na(entries_exits), value_raw, NA_character_)) |>
    select(tlc, nlc, orr_station_name, region, local_authority, financial_year,
           fy_start_year, entries_exits, marker) |>
    arrange(tlc, fy_start_year)

  bad <- ext |> filter(is.na(entries_exits), !marker %in% c("[x]", "[z]"))
  if (nrow(bad)) stop("Unexpected non-numeric entries/exits values: ",
                      paste(unique(bad$marker), collapse = ", "))
  write_csv(ext, ext_f, na = "")
  message("Wrote ", ext_f, ": ", n_distinct(ext$orr_station_name), " stations x ",
          length(FYS), " financial years")
}
