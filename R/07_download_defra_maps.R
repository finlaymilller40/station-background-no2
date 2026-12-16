# 07_download_defra_maps.R
# Download Defra modelled background maps (1 km grid) for 2022-2025 and write
# a small extract around each AQMN station (DECISIONS.md D17-D21).
#
# Maps:
#   LAQM background maps, base year 2021 (projections), NO2 and NOx with
#     source-sector splits, per region (England, Wales, Scotland; not NI)
#     https://uk-air.defra.gov.uk/data/laqm-background-maps?year=2021
#   PCM modelled maps for each actual year, NO2 annual mean
#     2022-2024: https://uk-air.defra.gov.uk/data/pcm-data
#     2025 (shapefile): https://www.gov.uk/government/publications/air-quality-compliance-assessment-2025-modelled-data-and-reports
#
# Outputs:
#   data/raw/defra_maps/full/                 full downloads (ignored by git)
#   data/interim/defra_maps/pcm_no2_2025/     unzipped 2025 PCM shapefile (ignored by git)
#   data/raw/defra_maps/manifest.csv          URL, download time, size, SHA-256
#   data/raw/defra_maps/defra_maps_extract.csv.gz  committed extract, long format:
#     map, year, x, y (square centre, BNG), variable, value
#     covering the 5 x 5 block of squares around every station's square.
# Does nothing if the extract exists unless DEFRA_MAPS_REFRESH=true, but always
# checks that the extract covers every station in data/processed/stations.csv.
#
# Crown copyright, Open Government Licence v3.0.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
  library(purrr)
  library(stringr)
})

YEARS   <- 2022:2025
REGIONS <- c("East_of_England", "Greater_London", "Midlands", "Northern_England",
             "Scotland", "Southern_England", "Wales")
BLOCK   <- 2       # squares either side of the station square (5 x 5 block)
PCM_2025_URL <- "https://assets.publishing.service.gov.uk/media/6abce521943e890cb55e5cf4/Nitrogen_dioxide_annual_mean_2025__1kmx1km_.zip"

dir_m   <- "data/raw/defra_maps"
dir_f   <- file.path(dir_m, "full")
ext_f   <- file.path(dir_m, "defra_maps_extract.csv.gz")
man_f   <- file.path(dir_m, "manifest.csv")

stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE) |>
  mutate(gx = floor(easting / 1000) * 1000 + 500, gy = floor(northing / 1000) * 1000 + 500)
needed <- stations |>
  select(station_code, gx, gy) |>
  cross_join(expand_grid(dx = -BLOCK:BLOCK, dy = -BLOCK:BLOCK)) |>
  transmute(x = gx + 1000 * dx, y = gy + 1000 * dy) |>
  distinct()

check_extract <- function(ext) {
  # Every station's own square must be present for every map and year
  # (coastal squares in the wider block may legitimately be absent).
  own <- stations |> distinct(x = gx, y = gy)
  combos <- ext |> distinct(map, year)
  missing <- combos |> cross_join(own) |>
    anti_join(ext |> distinct(map, year, x, y), by = c("map", "year", "x", "y"))
  if (nrow(missing) > 0) {
    print(missing)
    stop("Extract lacks some station squares; rerun with DEFRA_MAPS_REFRESH=true")
  }
  stopifnot(setequal(unique(ext$year), YEARS))
  invisible(TRUE)
}

refresh <- tolower(Sys.getenv("DEFRA_MAPS_REFRESH")) == "true"
if (file.exists(ext_f) && !refresh) {
  check_extract(read_csv(ext_f, show_col_types = FALSE))
  message("Defra map extract present and covers all stations. Nothing to do; ",
          "set DEFRA_MAPS_REFRESH=true to download again.")
} else {

  dir.create(dir_f, showWarnings = FALSE, recursive = TRUE)

  dl <- function(url, dest) {
    # Files are written to <dest>.part and renamed only once complete, so a file
    # at <dest> is always a finished download. An interrupted run resumes by
    # skipping those (unless DEFRA_MAPS_REFRESH=true); its manifest time is the
    # file's modification time.
    if (file.exists(dest) && !refresh) {
      return(tibble(file = basename(dest), url = url,
                    downloaded_utc = format(file.mtime(dest), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                    bytes = file.size(dest), sha256 = digest::digest(file = dest, algo = "sha256")))
    }
    t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
    part <- paste0(dest, ".part")
    # The UK-AIR server occasionally drops or stalls a connection. An attempt is
    # abandoned if under 1 kB/s arrives for 120 s (or no connection in 60 s), and
    # HTTP error responses count as failures rather than being saved as data.
    # Retry a few times, logging why each attempt failed.
    for (attempt in 1:4) {
      h <- curl::new_handle(low_speed_limit = 1024, low_speed_time = 120,
                            connecttimeout = 60, failonerror = TRUE)
      err <- tryCatch({ curl::curl_download(url, part, quiet = TRUE, handle = h); NULL },
                      error = function(e) conditionMessage(e))
      if (is.null(err)) { file.rename(part, dest); break }
      unlink(part)
      if (attempt == 4) stop("Download failed after 4 attempts: ", url, "\n  Last error: ", err)
      message("Retrying (", attempt, "): ", basename(dest), " -- ", err)
      Sys.sleep(10 * attempt)
    }
    Sys.sleep(0.5)   # be gentle with the server
    tibble(file = basename(dest), url = url, downloaded_utc = t0, bytes = file.size(dest),
           sha256 = digest::digest(file = dest, algo = "sha256"))
  }

  # ---- Download ---------------------------------------------------------------
  laqm_url <- function(region, pollutant, year) paste0(
    "https://uk-air.defra.gov.uk/data/laqm-background-maps.php?view=data&bkgrd-region=", region,
    "&bkgrd-pollutant=", pollutant, "&bkgrd-year=", year, "&action=data&year=2021&submit=Download+CSV")

  jobs <- bind_rows(
    expand_grid(region = REGIONS, pollutant = c("no2", "nox"), year = YEARS) |>
      mutate(url = laqm_url(region, pollutant, year),
             file = file.path(dir_f, paste0("laqm2021_", pollutant, "_", region, "_", year, ".csv"))),
    tibble(year = 2022:2024) |>
      mutate(url = paste0("https://uk-air.defra.gov.uk/datastore/pcm/mapno2", year, ".csv"),
             file = file.path(dir_f, paste0("pcm_no2_", year, ".csv"))),
    tibble(year = 2025L, url = PCM_2025_URL, file = file.path(dir_f, "pcm_no2_2025.zip"))
  )
  message("Downloading ", sum(!file.exists(jobs$file) | refresh), " of ", nrow(jobs), " files (the rest already complete)")
  manifest <- map2_dfr(jobs$url, jobs$file, dl)
  write_csv(manifest, man_f)

  # ---- Read LAQM files ------------------------------------------------------------
  read_laqm <- function(f) {
    hdr <- read_lines(f, n_max = 6)
    stopifnot(any(str_detect(hdr, "base year 2021")))
    d <- read_csv(f, skip = 5, col_types = cols(.default = col_character()))
    yr  <- as.integer(str_match(basename(f), "_(\\d{4})\\.csv$")[, 2])
    pol <- str_match(basename(f), "^laqm2021_([a-z0-9]+)_")[, 2]
    vals <- setdiff(names(d), c("Local_Auth_Code", "x", "y", "geo_area", "EU_zone_agglom_01"))
    d |>
      pivot_longer(all_of(vals), names_to = "variable", values_to = "value") |>
      transmute(map = "laqm2021", year = yr, x = as.numeric(x), y = as.numeric(y),
                variable = paste0(pol, "_", str_remove(variable, "_\\d{2}$")),
                value = suppressWarnings(as.numeric(value)))   # "MISSING" -> NA
  }
  laqm <- map_dfr(jobs$file[str_detect(jobs$file, "laqm2021_")], read_laqm)
  # Squares on regional/council boundaries appear more than once; values must agree.
  dups <- laqm |> group_by(map, year, x, y, variable) |>
    summarise(n = n(), spread = max(value) - min(value), value = first(value), .groups = "drop")
  if (any(dups$spread > 1e-6, na.rm = TRUE)) stop("Duplicated LAQM squares with differing values")
  laqm <- dups |> select(-n, -spread)

  # ---- Read PCM files --------------------------------------------------------------
  pcm_csv <- map_dfr(2022:2024, function(yr) {
    d <- read_csv(file.path(dir_f, paste0("pcm_no2_", yr, ".csv")), skip = 5,
                  col_types = cols(.default = col_character()))
    stopifnot(all(c("x", "y", paste0("no2", yr)) %in% names(d)))
    tibble(map = "pcm", year = yr, x = as.numeric(d$x), y = as.numeric(d$y),
           variable = "no2_Total_NO2", value = suppressWarnings(as.numeric(d[[paste0("no2", yr)]])))
  })
  # Unzip outside data/raw/, which holds only files as downloaded (D21).
  unz_dir <- "data/interim/defra_maps/pcm_no2_2025"
  dir.create(unz_dir, showWarnings = FALSE, recursive = TRUE)
  unzip(file.path(dir_f, "pcm_no2_2025.zip"), exdir = unz_dir)
  shp <- sf::st_drop_geometry(sf::st_read(list.files(unz_dir, "\\.shp$", full.names = TRUE), quiet = TRUE))
  stopifnot(all(c("CENTER_X", "CENTER_Y", "BAND_1") %in% names(shp)),
            all(shp$CENTER_X %% 1000 == 500), all(shp$CENTER_Y %% 1000 == 500))
  pcm25 <- tibble(map = "pcm", year = 2025L, x = shp$CENTER_X, y = shp$CENTER_Y,
                  variable = "no2_Total_NO2", value = as.numeric(shp$BAND_1))
  pcm <- bind_rows(pcm_csv, pcm25)
  stopifnot(!any(duplicated(pcm[c("year", "x", "y")])))

  # ---- Extract around stations -----------------------------------------------------
  ext <- bind_rows(laqm, pcm) |>
    semi_join(needed, by = c("x", "y")) |>
    filter(!is.na(value)) |>
    arrange(map, year, variable, x, y)
  check_extract(ext)
  write_csv(ext, ext_f)
  message("Wrote ", ext_f, ": ", nrow(ext), " rows")
  print(count(ext, map, year))
}
