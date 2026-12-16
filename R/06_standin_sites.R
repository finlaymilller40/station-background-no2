# 06_standin_sites.R
# For each AQMN station-year, find candidate stand-in background monitoring
# sites following Defra's annualisation guidance (LAQM TG22).
#
# Inputs : data/processed/stations.csv, data/processed/aqmn_tubes.csv,
#          data/raw/openair/openair_meta_no2.csv.gz, openair_annual_no2.csv.gz,
#          manifest.csv (R/05); data/raw/naptan/naptan_stops_extract.csv.gz (R/03)
# Output : data/processed/standin_sites.csv  (one row per station-year-site)
#
# Rules (DECISIONS.md D12-D15):
#   - networks AURN, SAQN, WAQN, AQE; one copy of a site listed in two networks
#     (within 100 m), priority AURN > SAQN/WAQN > AQE;
#   - background site types only: Urban, Suburban and Rural Background;
#   - annual NO2 data capture >= 85% in that year;
#   - within 80 km (~50 miles) of the station point; nearest 4 kept, ranked;
#   - where fewer than 2 qualify, add the nearest sites (same type and capture
#     rules) between 80 and 150 km, up to 4 in total, with within_rules = FALSE.
# Distances are straight-line on the British National Grid (EPSG:27700).
# If the openair snapshot was built without WAQN (D22), rows for stations in
# Wales have waqn_unavailable = TRUE.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(sf)
})

openair_dir <- Sys.getenv("OPENAIR_DIR", "data/raw/openair")
out_f       <- Sys.getenv("STANDIN_OUT", "data/processed/standin_sites.csv")

BG_TYPES     <- c("Urban Background", "Suburban Background", "Rural Background")
MIN_CAPTURE  <- 0.85
MAX_KM       <- 80
EXT_MAX_KM   <- 150
N_KEEP       <- 4
MIN_SITES    <- 2
DUP_M        <- 100
PRIORITY     <- c(aurn = 1, saqn = 2, waqn = 2, aqe = 3)

meta <- read_csv(file.path(openair_dir, "openair_meta_no2.csv.gz"), show_col_types = FALSE)
ann  <- read_csv(file.path(openair_dir, "openair_annual_no2.csv.gz"), show_col_types = FALSE)
stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE)
tubes    <- read_csv("data/processed/aqmn_tubes.csv", col_types = cols(.default = col_character()))

# ---- Welsh stations and a skipped WAQN network (D22) -----------------------------
# A station is in Wales if most local (non-rail) NaPTAN stops within 500 m of
# it have an ATCO code in a Welsh administrative area (codes 5xx). If the
# snapshot was built without WAQN, its Welsh station-years are flagged.
man <- read_csv(file.path(openair_dir, "manifest.csv"), col_types = cols(.default = col_character()))
skipped <- if ("networks_skipped" %in% names(man) && !is.na(man$networks_skipped[1]))
  strsplit(man$networks_skipped[1], ";")[[1]] else character()
local_stops <- read_csv("data/raw/naptan/naptan_stops_extract.csv.gz", show_col_types = FALSE) |>
  filter(!startsWith(atco_code, "910")) |>
  transmute(area = substr(atco_code, 1, 3), e = easting, n = northing)
wales <- stations |>
  select(station_code, easting, northing) |>
  cross_join(local_stops) |>
  filter((e - easting)^2 + (n - northing)^2 <= 500^2) |>
  group_by(station_code) |>
  summarise(in_wales = mean(startsWith(area, "5")) > 0.5, .groups = "drop")
stopifnot(setequal(wales$station_code, stations$station_code))
message("Stations in Wales: ", paste(wales$station_code[wales$in_wales], collapse = ", "),
        if ("waqn" %in% skipped) " (WAQN skipped in this snapshot: flagged, D22)" else "")

# ---- Sites: one metadata row per network site -----------------------------------
# A few codes have more than one NO2 metadata row (e.g. instrument changes); use
# the most recent, and the latest ratification date.
sites <- meta |>
  group_by(source, code) |>
  arrange(desc(start_date), .by_group = TRUE) |>
  summarise(site = first(site), site_type = first(site_type),
            latitude = first(latitude), longitude = first(longitude),
            ratified_to = suppressWarnings(max(ratified_to, na.rm = TRUE)),
            .groups = "drop") |>
  mutate(ratified_to = if_else(is.finite(ratified_to), ratified_to, as.Date(NA)))
xy <- st_coordinates(st_transform(st_as_sf(sites, coords = c("longitude", "latitude"), crs = 4326), 27700))
sites$site_easting  <- xy[, "X"]
sites$site_northing <- xy[, "Y"]

sy <- ann |>
  filter(!is.na(no2)) |>
  left_join(sites |> select(-site), by = c("source", "code"))
no_meta <- sy |> filter(is.na(site_type))
if (nrow(no_meta) > 0) {
  message(nrow(no_meta), " site-years excluded: no site metadata (",
          paste(unique(no_meta$source), collapse = ", "), ")")
}
sy <- sy |>
  filter(site_type %in% BG_TYPES) |>
  mutate(priority = PRIORITY[source],
         ratified = ratified_to >= as.Date(paste0(year, "-12-31")))

# ---- One copy of each physical site ------------------------------------------
# Within each year, walk site-years from highest to lowest network priority and
# drop any within DUP_M metres of one already kept.
dedupe_year <- function(d) {
  d <- d |> arrange(priority, source, code)
  keep <- logical(nrow(d))
  for (i in seq_len(nrow(d))) {
    k <- which(keep)
    near <- length(k) > 0 &&
      any(sqrt((d$site_easting[k] - d$site_easting[i])^2 + (d$site_northing[k] - d$site_northing[i])^2) < DUP_M)
    keep[i] <- !near
  }
  d[keep, ]
}
n_before <- nrow(sy)
sy <- sy |> group_split(year) |> lapply(dedupe_year) |> bind_rows()
message(n_before - nrow(sy), " background site-years dropped as duplicates across networks")

qual <- sy |> filter(no2_capture >= MIN_CAPTURE)

# ---- Candidates per AQMN station-year -------------------------------------------
st_years <- tubes |>
  distinct(station_code, year) |>
  mutate(year = as.integer(year)) |>
  left_join(stations |> select(station_code, easting, northing), by = "station_code")
stopifnot(!anyNA(st_years$easting))

cand <- st_years |>
  inner_join(qual, by = "year", relationship = "many-to-many") |>
  mutate(distance_km = sqrt((site_easting - easting)^2 + (site_northing - northing)^2) / 1000) |>
  filter(distance_km <= EXT_MAX_KM) |>
  group_by(station_code, year) |>
  arrange(distance_km, .by_group = TRUE) |>
  mutate(n_within = sum(distance_km <= MAX_KM)) |>
  filter(distance_km <= MAX_KM | n_within < MIN_SITES) |>
  slice_head(n = N_KEEP) |>
  mutate(rank = row_number(),
         within_rules = distance_km <= MAX_KM) |>
  ungroup()

out <- cand |>
  left_join(wales, by = "station_code") |>
  transmute(station_code, year, rank, within_rules,
            in_wales, waqn_unavailable = in_wales & "waqn" %in% skipped,
            network = source, site_code = code, site_name = site, site_type,
            distance_km = round(distance_km, 2),
            no2_annual_mean = round(no2, 2), no2_capture = round(no2_capture, 4),
            ratified, ratified_to,
            site_easting = round(site_easting), site_northing = round(site_northing)) |>
  arrange(station_code, year, rank)

write_csv(out, out_f, na = "")
message("Wrote ", out_f, ": ", nrow(out), " rows")

# ---- Report -------------------------------------------------------------------
options(width = 160)
per_sy <- st_years |>
  left_join(out |> group_by(station_code, year) |>
              summarise(n_within = sum(within_rules), n_outside = sum(!within_rules), .groups = "drop"),
            by = c("station_code", "year")) |>
  mutate(across(c(n_within, n_outside), ~ coalesce(.x, 0L)))
cat("\nStation-years:", nrow(per_sy), "\n")
cat("Qualifying sites within rules (capped at", N_KEEP, "):\n")
print(table(per_sy$n_within))
cat("\nStation-years with fewer than", MIN_SITES, "sites within rules:\n")
print(as.data.frame(per_sy |> filter(n_within < MIN_SITES) |>
        left_join(out |> filter(!within_rules) |> group_by(station_code, year) |>
                    summarise(added = paste0(site_name, " (", round(distance_km), " km)", collapse = "; "), .groups = "drop"),
                  by = c("station_code", "year")) |>
        select(station_code, year, n_within, n_outside, added)), row.names = FALSE)
cat("\nSites by network and type (rows in output):\n")
print(count(out, network, site_type))
cat("\nRows not ratified to the end of their year:", sum(!out$ratified, na.rm = TRUE),
    "; ratification unknown:", sum(is.na(out$ratified)), "\n")
