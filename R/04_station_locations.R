# 04_station_locations.R
# Locate every AQMN station (2022-2025) using the NaPTAN snapshot.
#
# Inputs : data/processed/aqmn_tubes.csv
#          data/raw/naptan/naptan_rail_stations.csv.gz  (from R/03)
#          data/raw/naptan/naptan_stops_extract.csv.gz  (from R/03)
# Output : data/processed/stations.csv  (one row per AQMN station code)
# Coordinates: British National Grid (EPSG:27700); longitude/latitude (WGS84)
# are derived from it.
#
# D8 : tube-ID prefix -> CRS via a checked lookup for the 5 prefixes that are
#      not the station's CRS code; every match is checked by name.
# D9 : station point = mean of the station's active NaPTAN entrances (RSE),
#      falling back to the NaPTAN station point (RLY) where there are none.
# D10: where a CRS has two RLY entries, both are used (entrances pooled;
#      fallback point is the mean of the two).

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(stringr)
})

tubes <- read_csv("data/processed/aqmn_tubes.csv", col_types = cols(.default = col_character()))
rail  <- read_csv("data/raw/naptan/naptan_rail_stations.csv.gz", show_col_types = FALSE)
ent   <- read_csv("data/raw/naptan/naptan_stops_extract.csv.gz", show_col_types = FALSE,
                  col_types = cols(atco_code = "c", .default = col_guess())) |>
  filter(stop_type == "RSE", status == "active")

# ---- D8: prefixes that are not the station's CRS code ----------------------------
prefix_to_crs <- tribble(
  ~station_code, ~crs,  ~expected_name,
  "AYL",         "AYS", "Aylesbury",   # NaPTAN AYL = Aylesford
  "BRT",         "BTN", "Brighton",    # NaPTAN BRT = Barlaston
  "LTN",         "LUT", "Luton",       # NaPTAN LTN = Luton Airport Parkway
  "GCN",         "GCR", "Gloucester",  # GCN is not a CRS code
  "TWK",         "TWI", "Twickenham"   # TWK is not a CRS code
)
# Names that differ only in wording between the AQMN report and NaPTAN.
known_name_variants <- tribble(
  ~station_code, ~aqmn_name,              ~naptan_variant,
  "NWP",         "Newport (South Wales)", "Newport (S Wales)",
  "PRE",         "Preston (Lancs)",       "Preston",
  "SWI",         "Swindon (Wilts)",       "Swindon",
  "WSB",         "Westbury",              "Westbury (Wilts)"
)

# ---- AQMN stations ------------------------------------------------------------
stations <- tubes |>
  arrange(desc(year)) |>                       # most recent report's spelling
  group_by(station_code) |>
  summarise(station_name = first(station_name),
            aqmn_years   = paste(sort(unique(year)), collapse = ";"),
            .groups = "drop") |>
  left_join(prefix_to_crs |> select(station_code, crs), by = "station_code") |>
  mutate(crs_differs_from_prefix = !is.na(crs),
         crs = coalesce(crs, station_code))

# ---- Match to NaPTAN rail stations ----------------------------------------------
rly <- rail |>
  filter(stop_type == "RLY", status == "active") |>
  mutate(naptan_name = str_remove(coalesce(station_name_naptan, common_name), " Rail Station$"),
         tiploc_root = str_remove(atco_code, "^9100"))

unmatched <- setdiff(stations$crs, rly$crs)
if (length(unmatched) > 0) stop("CRS codes not found among active NaPTAN rail stations: ",
                                paste(unmatched, collapse = ", "))

norm <- function(x) str_to_lower(str_replace_all(x, "[^A-Za-z]", ""))
names_naptan <- rly |> filter(crs %in% stations$crs) |> distinct(crs, naptan_name)
stopifnot(!any(duplicated(names_naptan$crs)))   # one name per AQMN CRS
chk <- stations |>
  left_join(names_naptan, by = "crs") |>
  left_join(known_name_variants, by = "station_code") |>
  mutate(name_ok = norm(station_name) == norm(naptan_name) |
                   (station_name %in% aqmn_name & naptan_name %in% naptan_variant))
bad <- chk |> filter(!name_ok)
if (nrow(bad) > 0) {
  print(bad |> select(station_code, crs, station_name, naptan_name))
  stop("Station names differ between AQMN and NaPTAN; check the CRS lookup")
}

# ---- D9/D10: station points -----------------------------------------------------
ent <- ent |> mutate(tiploc_root = str_remove(substr(atco_code, 5, 100), "[0-9]+$"))

rly_pts <- rly |>
  filter(crs %in% stations$crs) |>
  group_by(crs) |>
  summarise(naptan_name   = first(naptan_name),
            naptan_atco   = paste(sort(atco_code), collapse = ";"),
            tiploc        = paste(sort(tiploc), collapse = ";"),
            n_naptan_station_entries = n(),
            rly_easting   = mean(easting), rly_northing = mean(northing),
            rly_point_coarse = any(easting %% 100 == 0 & northing %% 100 == 0),
            .groups = "drop")

ent_pts <- rly |>
  filter(crs %in% stations$crs) |>
  select(crs, tiploc_root) |>
  inner_join(ent, by = "tiploc_root", relationship = "one-to-many") |>
  group_by(crs) |>
  summarise(n_entrances   = n(),
            ent_easting   = mean(easting), ent_northing = mean(northing),
            entrance_atco = paste(sort(atco_code), collapse = ";"),
            entrance_spread_m = round(max(sqrt((easting - mean(easting))^2 +
                                               (northing - mean(northing))^2))),
            .groups = "drop")

out <- stations |>
  left_join(rly_pts, by = "crs") |>
  left_join(ent_pts, by = "crs") |>
  mutate(
    n_entrances  = coalesce(n_entrances, 0L),
    point_source = if_else(n_entrances > 0, "naptan_entrances_mean", "naptan_station_point"),
    easting      = if_else(n_entrances > 0, ent_easting, rly_easting),
    northing     = if_else(n_entrances > 0, ent_northing, rly_northing),
    dist_to_naptan_station_point_m = round(sqrt((easting - rly_easting)^2 + (northing - rly_northing)^2))
  )

# A station point far from NaPTAN's own point would suggest a wrong entrance match.
far <- out |> filter(dist_to_naptan_station_point_m > 300)
if (nrow(far) > 0) {
  print(far |> select(station_code, n_entrances, dist_to_naptan_station_point_m))
  stop("Entrance mean more than 300 m from the NaPTAN station point")
}

# Longitude/latitude are derived from the BNG point (some NaPTAN entrances
# have easting/northing but no longitude/latitude). EPSG:27700 -> EPSG:4326.
ll <- sf::st_coordinates(sf::st_transform(
  sf::st_as_sf(out, coords = c("easting", "northing"), crs = 27700, remove = FALSE), 4326))
out$longitude <- ll[, "X"]
out$latitude  <- ll[, "Y"]
stopifnot(!anyNA(out$easting), !anyNA(out$latitude))

out <- out |>
  transmute(station_code, crs, crs_differs_from_prefix, station_name, naptan_name,
            aqmn_years, easting = round(easting, 1), northing = round(northing, 1),
            longitude = round(longitude, 6), latitude = round(latitude, 6),
            point_source, n_entrances, entrance_spread_m,
            rly_point_coarse, dist_to_naptan_station_point_m,
            n_naptan_station_entries, naptan_atco, tiploc, entrance_atco) |>
  arrange(station_code)

write_csv(out, "data/processed/stations.csv", na = "")
message("Wrote data/processed/stations.csv: ", nrow(out), " stations")

# ---- Report -------------------------------------------------------------------
options(width = 160)
cat("\nPrefixes that are not the station's CRS code:\n")
print(as.data.frame(out |> filter(crs_differs_from_prefix) |> select(station_code, crs, station_name, naptan_name)), row.names = FALSE)
cat("\nPoint source:\n"); print(count(out, point_source))
cat("\nStations using the NaPTAN station point (no entrances):\n")
print(as.data.frame(out |> filter(point_source == "naptan_station_point") |>
        select(station_code, station_name, rly_point_coarse)), row.names = FALSE)
cat("\nStations with more than one NaPTAN station entry:\n")
print(as.data.frame(out |> filter(n_naptan_station_entries > 1) |> select(station_code, naptan_atco)), row.names = FALSE)
cat("\nDistance from chosen point to NaPTAN station point (m):\n")
print(summary(out$dist_to_naptan_station_point_m))
cat("\nLargest entrance spreads (m, farthest entrance from the mean):\n")
print(as.data.frame(out |> arrange(desc(entrance_spread_m)) |> select(station_code, station_name, n_entrances, entrance_spread_m) |> head(8)), row.names = FALSE)
