# 11_station_covariates.R
# Local covariates around each AQMN station point, per station-year
# (Stage 1, Step 5; DECISIONS.md D23-D28, D78).
#
# Inputs : data/processed/stations.csv, data/processed/aqmn_tubes.csv
#          data/raw/naptan/naptan_stops_extract.csv.gz     (R/03)
#          data/raw/osm/osm_taxi_raw.tsv                   (R/09)
#          data/raw/osm/osm_taxi_raw_500m.tsv              (R/09; 500 m check, D78)
#          data/raw/traffic/dft_aadf_extract.csv.gz        (R/10)
#          data/raw/traffic/os_major_roads_extract.csv.gz  (R/10)
# Output : data/processed/station_covariates.csv (one row per AQMN station-year)
#
# All distances are straight-line on the British National Grid from the
# station point (D9); radii 100 m and 300 m (D23), plus 500 m for Stage 2
# check (viii) (D78). Taxi counts within 100 and 300 m come from the 14 December
# OSM snapshot, within 500 m from the 15 December one.
#   Bus/coach stops (D24): active NaPTAN BCT, BCS, BCQ.
#   Taxi ranks (D28): OpenStreetMap amenity=taxi, excluding features also
#     tagged office or shop; counts and present/absent.
#   Road traffic (D25-D27): DfT annual average daily flow (AADF, all motor
#     vehicles) for that year, on motorways and A roads (OS Open Roads):
#     - traffic load = sum over road links of AADF x length inside the buffer
#       (vehicle-km per day);
#     - nearest major road: distance and its AADF (cross-check).
#     Each OS road link takes the AADF of the nearest DfT count point on the same
#     road number in that year (D26).
# Bus, taxi and road-length values come from single snapshots, so they are the
# same in every year for a station; AADF varies by year.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
  library(sf)
})

RADII       <- c(100, 300, 500)                     # D23; 500 m for check (viii), D78
BUS_TYPES   <- c("BCT", "BCS", "BCQ")               # D24
MATCH_MAX_M <- 5000                                 # D26: same-road count point must be this close

stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE) |>
  select(station_code, easting, northing)
st_years <- read_csv("data/processed/aqmn_tubes.csv", col_types = cols(.default = col_character())) |>
  distinct(station_code, year) |>
  mutate(year = as.integer(year))
stopifnot(all(st_years$station_code %in% stations$station_code))
YEARS <- sort(unique(st_years$year))

# Count points within each radius of each station; `pts` has e, n columns.
count_within <- function(pts, prefix, radii = RADII) {
  near <- stations |>
    cross_join(pts) |>
    mutate(dist = sqrt((e - easting)^2 + (n - northing)^2)) |>
    filter(dist <= max(radii))
  out <- stations |> select(station_code)
  for (r in radii) {
    out[[paste0(prefix, "_", r, "m")]] <- vapply(out$station_code,
      function(s) sum(near$station_code == s & near$dist <= r), integer(1))
  }
  out
}

# ---- Bus/coach stops: NaPTAN (D24) ----------------------------------------------
bus <- read_csv("data/raw/naptan/naptan_stops_extract.csv.gz", show_col_types = FALSE) |>
  filter(stop_type %in% BUS_TYPES, status == "active") |>
  transmute(e = easting, n = northing)
stopifnot(!anyNA(bus))
bus_n <- count_within(bus, "n_bus")

# ---- Taxi ranks: OpenStreetMap (D28) ------------------------------------------------
read_taxi <- function(f) {
  osm <- read_tsv(f, col_types = cols(.default = col_character()), quote = "", na = "")
  n_osm <- nrow(osm)
  osm <- osm |> filter(is.na(office), is.na(shop))
  message(basename(f), ": OSM taxi features: ", n_osm, "; excluded as office/shop: ", n_osm - nrow(osm))
  xy <- st_coordinates(st_transform(st_as_sf(osm, coords = c("@lon", "@lat"), crs = 4326), 27700))
  tibble(e = xy[, 1], n = xy[, 2])
}
taxi_n <- count_within(read_taxi("data/raw/osm/osm_taxi_raw.tsv"), "n_taxi", c(100, 300))
taxi_500 <- count_within(read_taxi("data/raw/osm/osm_taxi_raw_500m.tsv"), "n_taxi", c(300, 500))
# D78: does the newer snapshot give the same 300 m counts as the main one?
taxi_cmp <- taxi_n |> select(station_code, old = n_taxi_300m) |>
  left_join(taxi_500 |> select(station_code, new = n_taxi_300m), by = "station_code")
message("Taxi ranks within 300 m, 15 Dec snapshot vs 14 Dec: ", sum(taxi_cmp$old == taxi_cmp$new),
        " of ", nrow(taxi_cmp), " stations identical")
if (any(taxi_cmp$old != taxi_cmp$new)) print(as.data.frame(filter(taxi_cmp, old != new)))
taxi_n <- taxi_n |> left_join(taxi_500 |> select(station_code, n_taxi_500m), by = "station_code")

# ---- Road traffic: OS major roads + DfT AADF (D25-D27) --------------------------------
dft <- read_csv("data/raw/traffic/dft_aadf_extract.csv.gz", show_col_types = FALSE)
stopifnot(all(YEARS %in% dft$year))
roads <- read_csv("data/raw/traffic/os_major_roads_extract.csv.gz", show_col_types = FALSE) |>
  st_as_sf(wkt = "wkt", crs = 27700)
st_pts <- st_as_sf(stations, coords = c("easting", "northing"), crs = 27700, remove = FALSE)

# D26: AADF for each road link and year = the nearest count point on the same
# road number (DfT road_name) within MATCH_MAX_M of the link.
dft_pts <- st_as_sf(dft, coords = c("easting", "northing"), crs = 27700, remove = FALSE)
link_aadf <- bind_rows(lapply(split(seq_len(nrow(roads)), roads$road_classification_number), function(ix) {
  num  <- roads$road_classification_number[ix[1]]
  cand <- dft_pts[dft_pts$road_name == num, ]
  if (nrow(cand) == 0) return(tibble(road_link_id = roads$road_link_id[ix], year = NA_integer_,
                                     aadf = NA_real_, match_m = NA_real_))
  bind_rows(lapply(YEARS, function(yr) {
    cy <- cand[cand$year == yr, ]
    if (nrow(cy) == 0) return(tibble(road_link_id = roads$road_link_id[ix], year = yr,
                                     aadf = NA_real_, match_m = NA_real_))
    dm <- st_distance(roads[ix, ], cy)                   # links x count points, metres
    j  <- apply(dm, 1, which.min)
    tibble(road_link_id = roads$road_link_id[ix], year = yr,
           aadf = cy$all_motor_vehicles[j], match_m = as.numeric(dm[cbind(seq_along(ix), j)]))
  }))
})) |>
  filter(!is.na(year)) |>
  mutate(aadf = if_else(match_m <= MATCH_MAX_M, aadf, NA_real_))

# Length of each link inside each station buffer.
seg <- bind_rows(lapply(RADII, function(r) {
  b <- st_buffer(st_pts, r)
  x <- suppressWarnings(st_intersection(roads[, c("road_link_id", "road_classification_number")],
                                        b[, "station_code"]))
  tibble(station_code = x$station_code, road_link_id = x$road_link_id,
         road_number = x$road_classification_number, radius = r,
         len_km = as.numeric(st_length(x)) / 1000)
}))

# Road numbers that OS classes as A roads but DfT never counts (no count point on
# that number in any year) are not on DfT's major road network: left out of
# traffic load and road length, and listed (D26).
not_in_dft <- setdiff(unique(seg$road_number), unique(dft$road_name))
if (length(not_in_dft)) {
  message("Road numbers in a buffer with no DfT count point in any year (left out): ")
  print(seg |> filter(road_number %in% not_in_dft) |>
          group_by(station_code, road_number, radius) |>
          summarise(length_m = round(sum(len_km) * 1000), .groups = "drop") |> as.data.frame())
  seg <- seg |> filter(!road_number %in% not_in_dft)
}

load <- seg |>
  cross_join(tibble(year = YEARS)) |>
  semi_join(st_years, by = c("station_code", "year")) |>
  left_join(link_aadf |> select(road_link_id, year, aadf), by = c("road_link_id", "year"))
unmatched <- load |> filter(is.na(aadf))
if (nrow(unmatched)) {
  message("Road links in a buffer without a same-road count point within ", MATCH_MAX_M, " m:")
  print(unmatched |> distinct(station_code, year, road_number, radius) |> as.data.frame())
  stop("Unmatched road links inside buffers (D26)")
}
load_w <- load |>
  group_by(station_code, year, radius) |>
  summarise(traffic_load = sum(aadf * len_km), road_km = sum(len_km), .groups = "drop") |>
  pivot_wider(names_from = radius, values_from = c(traffic_load, road_km), names_glue = "{.value}_{radius}m")

# Nearest major road (D27): distance to the nearest OS motorway/A-road link, and
# that link's AADF in the year.
nr <- st_nearest_feature(st_pts, roads)
nearest <- tibble(station_code = stations$station_code,
                  nearest_major_road = roads$road_classification_number[nr],
                  road_link_id = roads$road_link_id[nr],
                  nearest_major_road_m = as.numeric(st_distance(st_pts, roads[nr, ], by_element = TRUE)))
nearest_y <- st_years |>
  left_join(nearest, by = "station_code") |>
  left_join(link_aadf |> select(road_link_id, year, nearest_major_road_aadf = aadf),
            by = c("road_link_id", "year")) |>
  select(-road_link_id)

# ---- Assemble --------------------------------------------------------------------------
out <- st_years |>
  left_join(bus_n, by = "station_code") |>
  left_join(taxi_n, by = "station_code") |>
  mutate(taxi_100m = n_taxi_100m > 0, taxi_300m = n_taxi_300m > 0) |>
  left_join(load_w, by = c("station_code", "year")) |>
  mutate(across(starts_with("traffic_load_") | starts_with("road_km_"), ~ coalesce(.x, 0))) |>
  left_join(nearest_y, by = c("station_code", "year")) |>
  transmute(station_code, year,
            n_bus_100m, n_bus_300m,
            n_taxi_100m, n_taxi_300m, taxi_100m, taxi_300m,
            traffic_load_100m = round(traffic_load_100m, 1), traffic_load_300m = round(traffic_load_300m, 1),
            major_road_m_100m = round(road_km_100m * 1000, 1), major_road_m_300m = round(road_km_300m * 1000, 1),
            nearest_major_road, nearest_major_road_m = round(nearest_major_road_m, 1),
            nearest_major_road_aadf,
            # 500 m versions, Stage 2 check (viii) only (D78)
            n_bus_500m, n_taxi_500m,
            traffic_load_500m = round(traffic_load_500m, 1),
            major_road_m_500m = round(road_km_500m * 1000, 1)) |>
  arrange(station_code, year)

stopifnot(nrow(out) == nrow(st_years), !any(duplicated(out[c("station_code", "year")])),
          all(out$n_bus_300m >= out$n_bus_100m), all(out$n_taxi_300m >= out$n_taxi_100m),
          all(out$traffic_load_300m >= out$traffic_load_100m - 1e-6),
          all(out$n_bus_500m >= out$n_bus_300m), all(out$traffic_load_500m >= out$traffic_load_300m - 1e-6))
if (anyNA(out$nearest_major_road_aadf)) {
  print(out |> filter(is.na(nearest_major_road_aadf)) |> as.data.frame())
  stop("Nearest major road without a matched count point (D26)")
}

write_csv(out, "data/processed/station_covariates.csv")
message("Wrote data/processed/station_covariates.csv: ", nrow(out), " station-years, ",
        n_distinct(out$station_code), " stations")

# ---- Report -------------------------------------------------------------------------------
st1 <- out |> group_by(station_code) |> slice(1) |> ungroup()
cat("\nPer station (first year for traffic): min / median / max; stations with zero\n")
for (v in c("n_bus_100m", "n_bus_300m", "n_bus_500m", "n_taxi_100m", "n_taxi_300m", "n_taxi_500m",
            "traffic_load_100m", "traffic_load_300m", "traffic_load_500m",
            "nearest_major_road_m", "nearest_major_road_aadf"))
  cat(sprintf("  %-24s %10.1f / %10.1f / %10.1f   zero: %d\n", v, min(st1[[v]]), median(st1[[v]]),
              max(st1[[v]]), sum(st1[[v]] == 0)))
cat("\nStations with a taxi rank: within 100 m", sum(st1$taxi_100m), "; within 300 m", sum(st1$taxi_300m),
    "(of", nrow(st1), ")\n")
cat("Count point match distance for links inside buffers (m): ")
print(summary(link_aadf$match_m[link_aadf$road_link_id %in% seg$road_link_id]))
