# 10_download_traffic.R
# Download DfT road traffic statistics and OS Open Roads, and write the small
# extracts that R/11 uses for road traffic covariates (Stage 1, Step 5;
# DECISIONS.md D25-D27).
#
# Sources:
#   DfT road traffic statistics, annual average daily flow (AADF) by count point,
#     https://roadtraffic.dft.gov.uk/downloads (Open Government Licence v3.0)
#   OS Open Roads, GB, GeoPackage, https://osdatahub.os.uk/downloads/open/OpenRoads
#     (contains OS data (c) Crown copyright and database right; Open Government Licence v3.0)
#
# Outputs:
#   data/raw/traffic/full/                  full downloads (ignored by git)
#   data/interim/traffic/                   unzipped OS Open Roads GeoPackage (ignored)
#   data/raw/traffic/manifest.csv           URL, download time, size, SHA-256
#   data/raw/traffic/dft_aadf_extract.csv.gz      major-road count points within
#       EXTRACT_DFT_M of a station, 2022-2025, all motor vehicles (committed)
#   data/raw/traffic/os_major_roads_extract.csv.gz  OS Open Roads motorway and
#       A-road links within EXTRACT_OS_M of a station, geometry as WKT (committed)
# Does nothing if both extracts exist, unless TRAFFIC_REFRESH=true.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(purrr)
})

YEARS         <- 2022:2025
EXTRACT_OS_M  <- 2000   # major roads this close to a station are kept (nearest road, D27)
EXTRACT_DFT_M <- 7000   # count points this close: covers matching for roads up to 2 km away (D26)

dir_t <- "data/raw/traffic"
dir_f <- file.path(dir_t, "full")
dir_i <- "data/interim/traffic"
man_f <- file.path(dir_t, "manifest.csv")
dft_x <- file.path(dir_t, "dft_aadf_extract.csv.gz")
os_x  <- file.path(dir_t, "os_major_roads_extract.csv.gz")

DFT_URL <- "https://storage.googleapis.com/dft-statistics/road-traffic/downloads/data-gov-uk/dft_traffic_counts_aadf.zip"
OS_URL  <- "https://api.os.uk/downloads/v1/products/OpenRoads/downloads?area=GB&format=GeoPackage&redirect"

refresh <- tolower(Sys.getenv("TRAFFIC_REFRESH")) == "true"
if (file.exists(dft_x) && file.exists(os_x) && !refresh) {
  message("Traffic extracts already present. Nothing to do; set TRAFFIC_REFRESH=true to download again.")
} else {
  dir.create(dir_f, showWarnings = FALSE, recursive = TRUE)
  dir.create(dir_i, showWarnings = FALSE, recursive = TRUE)

  # Same download pattern as R/07 (D21): .part file renamed when complete, so an
  # interrupted run resumes; stalled attempts abandoned; HTTP errors are failures.
  dl <- function(url, dest) {
    if (file.exists(dest) && !refresh) {
      return(tibble(file = basename(dest), url = url,
                    downloaded_utc = format(file.mtime(dest), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                    bytes = file.size(dest), sha256 = digest::digest(file = dest, algo = "sha256")))
    }
    t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
    part <- paste0(dest, ".part")
    for (attempt in 1:4) {
      h <- curl::new_handle(low_speed_limit = 1024, low_speed_time = 120,
                            connecttimeout = 60, failonerror = TRUE, followlocation = TRUE)
      err <- tryCatch({ curl::curl_download(url, part, quiet = TRUE, handle = h); NULL },
                      error = function(e) conditionMessage(e))
      if (is.null(err)) { file.rename(part, dest); break }
      unlink(part)
      if (attempt == 4) stop("Download failed after 4 attempts: ", url, "\n  Last error: ", err)
      message("Retrying (", attempt, "): ", basename(dest), " -- ", err)
      Sys.sleep(10 * attempt)
    }
    tibble(file = basename(dest), url = url, downloaded_utc = t0, bytes = file.size(dest),
           sha256 = digest::digest(file = dest, algo = "sha256"))
  }

  message("Downloading DfT AADF and OS Open Roads (about 1 GB)")
  manifest <- bind_rows(dl(DFT_URL, file.path(dir_f, "dft_traffic_counts_aadf.zip")),
                        dl(OS_URL,  file.path(dir_f, "oproad_gpkg_gb.zip")))
  write_csv(manifest, man_f)

  stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE) |>
    select(station_code, easting, northing)
  near_any <- function(e, n, r) {   # TRUE where (e, n) is within r of any station
    out <- logical(length(e))
    for (i in seq_len(nrow(stations)))
      out <- out | ((e - stations$easting[i])^2 + (n - stations$northing[i])^2 <= r^2)
    out
  }

  # ---- DfT AADF: major roads, 2022-2025 ------------------------------------------
  aadf <- read_csv(unz(file.path(dir_f, "dft_traffic_counts_aadf.zip"), "dft_traffic_counts_aadf.csv"),
                   col_types = cols(.default = col_character()))
  need <- c("count_point_id", "year", "road_name", "road_category", "road_type", "easting", "northing",
            "link_length_km", "estimation_method", "all_motor_vehicles")
  stopifnot(all(need %in% names(aadf)))
  yrs_present <- sort(unique(as.integer(aadf$year)))
  if (!all(YEARS %in% yrs_present)) stop("DfT AADF lacks years: ", paste(setdiff(YEARS, yrs_present), collapse = ", "))
  dft <- aadf |>
    select(all_of(need)) |>
    mutate(year = as.integer(year), easting = as.numeric(easting), northing = as.numeric(northing),
           link_length_km = as.numeric(link_length_km), all_motor_vehicles = as.numeric(all_motor_vehicles)) |>
    filter(year %in% YEARS, road_type == "Major") |>
    filter(near_any(easting, northing, EXTRACT_DFT_M)) |>
    arrange(count_point_id, year)
  stopifnot(!anyNA(dft$all_motor_vehicles), !any(duplicated(dft[c("count_point_id", "year")])))
  write_csv(dft, dft_x)
  message("Wrote ", dft_x, ": ", nrow(dft), " count point-years")

  # ---- OS Open Roads: motorways and A roads near stations ----------------------------
  unzip(file.path(dir_f, "oproad_gpkg_gb.zip"), exdir = dir_i)
  gpkg <- list.files(dir_i, "\\.gpkg$", full.names = TRUE, recursive = TRUE)
  stopifnot(length(gpkg) == 1)
  lyr <- sf::st_layers(gpkg)$name
  stopifnot("road_link" %in% lyr)
  roads <- sf::st_read(gpkg, quiet = TRUE, query = paste(
    "SELECT * FROM road_link WHERE road_classification IN ('Motorway', 'A Road')"))
  stopifnot(sf::st_crs(roads)$epsg == 27700)
  buf <- sf::st_union(sf::st_buffer(sf::st_as_sf(stations, coords = c("easting", "northing"), crs = 27700),
                                    EXTRACT_OS_M))
  keep <- lengths(sf::st_intersects(roads, buf)) > 0
  os <- roads[keep, ] |>
    sf::st_zm(drop = TRUE) |>
    mutate(wkt = sf::st_as_text(sf::st_geometry(roads[keep, ] |> sf::st_zm(drop = TRUE)))) |>
    sf::st_drop_geometry() |>
    transmute(road_link_id = id, road_classification, road_function, road_classification_number,
              name_1 = if ("name_1" %in% names(roads)) name_1 else NA_character_, length_m = length, wkt) |>
    arrange(road_link_id)
  stopifnot(!anyNA(os$road_classification_number))
  write_csv(os, os_x)
  message("Wrote ", os_x, ": ", nrow(os), " road links")
}
