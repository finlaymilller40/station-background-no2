# 09_download_osm_taxi.R
# Snapshot OpenStreetMap taxi ranks (amenity=taxi) near AQMN stations
# (Stage 1, Step 5; DECISIONS.md D28, D78).
#
# NaPTAN's taxi ranks are too incomplete to use: none of the 14 stations with an
# AQMN taxi-rank tube has one within 300 m. OSM is used instead.
#
# Input : data/processed/stations.csv (R/04; station longitude/latitude)
# Outputs (all small and committed), in data/raw/osm/, for each snapshot (300 m:
# main; 500 m: Stage 2 check viii, D78; the 500 m files carry a _500m suffix):
#   taxi_query.overpassql  the Overpass query sent (every OSM node, way or
#                          relation tagged amenity=taxi within the radius of a station)
#   osm_taxi_raw.tsv       the response as served: type, id, centre lat/lon, name,
#                          operator, office, shop
#   manifest.csv           Overpass endpoint, radius (500 m snapshot), OSM data
#                          timestamp, download time, size and SHA-256 of the response
# Each snapshot is downloaded only if missing, or if OSM_REFRESH=true.
#
# Data (c) OpenStreetMap contributors, Open Database Licence (ODbL) 1.0.

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
})

ENDPOINT <- "https://overpass-api.de/api/interpreter"
TS_URL   <- "https://overpass-api.de/api/timestamp"
dir_o    <- "data/raw/osm"

# Two snapshots, each a query, the response as served and a manifest:
#   300 m (2026-12-14): main values, radii 100 m and 300 m (D23, D28)
#   500 m (2026-12-15): Stage 2 check (viii), 500 m buffers (D78)
SNAPSHOTS <- list(
  list(radius = 300, query = "taxi_query.overpassql",      raw = "osm_taxi_raw.tsv",
       manifest = "manifest.csv"),
  list(radius = 500, query = "taxi_query_500m.overpassql", raw = "osm_taxi_raw_500m.tsv",
       manifest = "manifest_500m.csv"))

refresh <- tolower(Sys.getenv("OSM_REFRESH")) == "true"

snapshot <- function(radius, query_f, raw_f, man_f) {
  if (file.exists(raw_f) && file.exists(man_f) && !refresh) {
    man <- read_csv(man_f, show_col_types = FALSE)
    message("OSM taxi snapshot (", radius, " m) already present (OSM data as of ", man$osm_base_utc[1],
            "). Nothing to do; set OSM_REFRESH=true to download a new snapshot.")
    return(invisible())
  }
  dir.create(dir_o, showWarnings = FALSE, recursive = TRUE)
  stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE)
  stopifnot(!anyNA(stations$latitude), !anyNA(stations$longitude))

  # Tab-separated output with a header row; `out center` gives a centre point
  # for ways and relations (rank areas).
  q <- c(paste0('[out:csv(::type,::id,::lat,::lon,name,operator,office,shop;true;"', "\t", '")][timeout:180];'),
         "(",
         sprintf('  nwr["amenity"="taxi"](around:%d,%.6f,%.6f);', radius, stations$latitude, stations$longitude),
         ");",
         "out center;")
  writeLines(q, query_f)

  fetch <- function(h, url) {
    r <- curl::curl_fetch_memory(url, handle = h)
    if (r$status_code != 200) stop("Overpass returned HTTP ", r$status_code, " for ", url, call. = FALSE)
    r$content
  }
  base_handle <- function() curl::new_handle(useragent = "rssb-aqmn-background research script",
                                             connecttimeout = 60, timeout = 300)
  osm_base <- trimws(rawToChar(fetch(base_handle(), TS_URL)))   # OSM data timestamp
  t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  h <- base_handle()
  curl::handle_setopt(h, postfields = paste0("data=", curl::curl_escape(paste(q, collapse = "\n"))))
  body <- fetch(h, ENDPOINT)
  writeBin(body, raw_f)

  d <- read_tsv(raw_f, col_types = cols(.default = col_character()), quote = "", na = "")
  stopifnot(identical(names(d), c("@type", "@id", "@lat", "@lon", "name", "operator", "office", "shop")),
            nrow(d) > 0, !anyNA(d$`@lat`), !anyNA(d$`@lon`))
  write_csv(tibble(endpoint = ENDPOINT, radius_m = radius, osm_base_utc = osm_base, downloaded_utc = t0,
                   features = nrow(d), bytes = file.size(raw_f),
                   sha256 = digest::digest(file = raw_f, algo = "sha256")), man_f)
  message("Wrote ", raw_f, ": ", nrow(d), " OSM taxi features (OSM data as of ", osm_base, ")")
}

for (sn in SNAPSHOTS)
  snapshot(sn$radius, file.path(dir_o, sn$query), file.path(dir_o, sn$raw), file.path(dir_o, sn$manifest))
