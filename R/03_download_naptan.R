# 03_download_naptan.R
# Download a NaPTAN snapshot and write the small extracts later scripts use.
#
# NaPTAN is updated daily and the API serves only the current version
# (DECISIONS.md D11). To keep the project reproducible:
#   - full downloads go to data/raw/naptan/ (ignored by git);
#   - their download time and SHA-256 go to data/raw/naptan/manifest.csv;
#   - compressed extracts (committed) go to data/raw/naptan/:
#       naptan_rail_stations.csv.gz  rail stations (RLY) with CRS and TIPLOC codes
#       naptan_stops_extract.csv.gz  rail entrances (RSE) and all bus, coach and
#                                    taxi stop types, with coordinates and status
# If the extracts already exist this script does nothing, unless the
# environment variable NAPTAN_REFRESH=true is set.
#
# Source: Department for Transport, NaPTAN API https://naptan.api.dft.gov.uk/
# (Open Government Licence v3.0).

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(stringi)
  library(purrr)
})

dir_n   <- "data/raw/naptan"
xml_f   <- file.path(dir_n, "NaPTAN.xml")
csv_f   <- file.path(dir_n, "Stops.csv")
rail_f  <- file.path(dir_n, "naptan_rail_stations.csv.gz")
stops_f <- file.path(dir_n, "naptan_stops_extract.csv.gz")
man_f   <- file.path(dir_n, "manifest.csv")

refresh <- tolower(Sys.getenv("NAPTAN_REFRESH")) == "true"
if (file.exists(rail_f) && file.exists(stops_f) && !refresh) {
  man <- read_csv(man_f, show_col_types = FALSE)
  message("NaPTAN extracts already present (snapshot downloaded ",
          paste(unique(man$downloaded_utc), collapse = ", "),
          "). Nothing to do; set NAPTAN_REFRESH=true to download a new snapshot.")
} else {

  dir.create(dir_n, showWarnings = FALSE, recursive = TRUE)
  options(timeout = 3600)

  # ---- Download ---------------------------------------------------------------
  urls <- c(xml = "https://naptan.api.dft.gov.uk/v1/access-nodes?dataFormat=xml",
            csv = "https://naptan.api.dft.gov.uk/v1/access-nodes?dataFormat=csv")
  dl <- function(url, dest) {
    message("Downloading ", url)
    t0 <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
    status <- download.file(url, dest, mode = "wb", quiet = TRUE)
    if (status != 0) stop("Download failed: ", url)
    tibble(file = basename(dest), url = url, downloaded_utc = t0,
           bytes = file.size(dest),
           sha256 = digest::digest(file = dest, algo = "sha256"))
  }
  manifest <- bind_rows(dl(urls[["xml"]], xml_f), dl(urls[["csv"]], csv_f))
  write_csv(manifest, man_f)

  # ---- Rail stations with CRS codes (XML only) ------------------------------------
  # The CSV has no CRS column, so CRS comes from <AnnotatedRailRef>/<CrsRef> in
  # the XML. The file is too large to parse whole comfortably, so locate each
  # <StopPoint> block that contains a CrsRef and parse just those blocks.
  message("Reading ", xml_f)
  x <- readChar(xml_f, file.size(xml_f), useBytes = TRUE)
  starts <- stri_locate_all_fixed(x, "<StopPoint ")[[1]][, 1]
  ends   <- stri_locate_all_fixed(x, "</StopPoint>")[[1]][, 2]
  stopifnot(length(starts) == length(ends), all(ends > starts))
  crs_pos <- stri_locate_all_fixed(x, "<CrsRef>")[[1]][, 1]
  blk <- unique(findInterval(crs_pos, starts))
  stopifnot(all(crs_pos[match(blk, findInterval(crs_pos, starts))] < ends[blk]))
  message(length(starts), " stop points; ", length(blk), " contain a CRS code")

  first_text <- function(doc, xp) {
    n <- xml2::xml_find_first(doc, xp)
    if (inherits(n, "xml_missing")) NA_character_ else stri_trim_both(xml2::xml_text(n))
  }
  rail <- map_dfr(blk, function(i) {
    d <- xml2::read_xml(stri_sub(x, starts[i], ends[i]))
    tibble(
      atco_code   = first_text(d, "/StopPoint/AtcoCode"),
      crs         = first_text(d, ".//AnnotatedRailRef/CrsRef"),
      tiploc      = first_text(d, ".//AnnotatedRailRef/TiplocRef"),
      station_name_naptan = first_text(d, ".//AnnotatedRailRef/StationName"),
      common_name = first_text(d, "/StopPoint/Descriptor/CommonName"),
      stop_type   = first_text(d, ".//StopClassification/StopType"),
      status      = xml2::xml_attr(d, "Status")
    )
  })
  rm(x); invisible(gc())
  stopifnot(!anyNA(rail$atco_code), !anyNA(rail$crs))

  # Coordinates from the CSV (same snapshot day), joined on ATCO code.
  stops <- read_csv(csv_f, col_types = cols(.default = col_character()))
  coords <- stops |>
    transmute(atco_code = ATCOCode, easting = as.numeric(Easting), northing = as.numeric(Northing),
              longitude = as.numeric(Longitude), latitude = as.numeric(Latitude),
              csv_status = Status)
  rail <- rail |> left_join(coords, by = "atco_code")
  if (anyNA(rail$easting)) {
    print(rail |> filter(is.na(easting)))
    stop("Rail stations in the XML without coordinates in the CSV")
  }
  write_csv(rail, rail_f)
  message("Wrote ", rail_f, ": ", nrow(rail), " rows")

  # ---- Entrances, bus and taxi stops ------------------------------------------------
  # NaPTAN stop types kept (for Steps 2 and 5):
  #   RSE rail station entrance
  #   BCT on-street bus/coach/trolley stop; BCS bus/coach station bay;
  #   BCQ bus/coach station variable bay; BST bus/coach station access area;
  #   BCE bus/coach station entrance
  #   TXR taxi rank (head of rank); STR shared taxi rank
  keep_types <- c("RSE", "BCT", "BCS", "BCQ", "BST", "BCE", "TXR", "STR")
  ext <- stops |>
    filter(StopType %in% keep_types) |>
    transmute(atco_code = ATCOCode, common_name = CommonName, indicator = Indicator,
              stop_type = StopType, bus_stop_type = BusStopType, status = Status,
              easting = as.numeric(Easting), northing = as.numeric(Northing),
              longitude = as.numeric(Longitude), latitude = as.numeric(Latitude),
              admin_area = AdministrativeAreaCode)
  write_csv(ext, stops_f)
  message("Wrote ", stops_f, ": ", nrow(ext), " rows")
  print(count(ext, stop_type, status))
}
