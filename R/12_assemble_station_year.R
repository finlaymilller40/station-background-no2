# 12_assemble_station_year.R
# Assemble one row per AQMN station-year (Stage 1, Step 6; DECISIONS.md D29-D32, D41, D65).
#
# Inputs : data/processed/aqmn_tubes.csv          (R/01)
#          data/processed/stations.csv            (R/04)
#          data/processed/standin_sites.csv       (R/06)
#          data/processed/defra_background.csv    (R/08)
#          data/processed/station_covariates.csv  (R/11)
#          data/raw/orr/orr_station_usage_extract.csv (R/11b)
# Output : data/processed/station_year.csv
#
# Blocks of columns:
#   station          name, CRS, grid reference, how the station point was found
#   background tube  the station-year's background tube, its flags, bg_status (D29)
#   gap case         is_gap_case = background tube missing or unusable (D29)
#   in-station NO2   count, mean and max of in-station tubes (D31)
#   stand-in sites   ranks 1-4 spread wide (D15), counts, mean distances (D30),
#                    and the Stage 2 baseline: mean NO2 and mean distance of the
#                    qualifying sites, blank with fewer than 2 (D34, D41)
#   Defra maps       every column of defra_background.csv
#   covariates       every column of station_covariates.csv
#   footfall         ORR entries + exits for the financial year starting in April
#                    of the calendar year (2023 -> Apr 2023 to Mar 2024) (D65)
# The baseline is the only estimate stored here; the model belongs to Stage 2 (D30, D41).

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
})

# D31: tubes outside the station, road-dominated (the report's "other" category)
OUTSIDE_PATTERN <- "taxi|roadside|bus stop"

tubes <- read_csv("data/processed/aqmn_tubes.csv",
  col_types = cols(flags_raw_mean = "c", flags_raw_rail = "c",
                   station_manager = "c", correction_note = "c",
                   .default = col_guess()))
stations  <- read_csv("data/processed/stations.csv", show_col_types = FALSE)
standin   <- read_csv("data/processed/standin_sites.csv", show_col_types = FALSE)
defra     <- read_csv("data/processed/defra_background.csv", show_col_types = FALSE)
covs      <- read_csv("data/processed/station_covariates.csv", show_col_types = FALSE)
orr       <- read_csv("data/raw/orr/orr_station_usage_extract.csv",
                      col_types = cols(nlc = "c", marker = "c", .default = col_guess()))

# ---- Station-years and station block --------------------------------------
st_years <- tubes |> distinct(station_code, year) |> arrange(station_code, year)

station_block <- stations |>
  select(station_code, station_name, crs, easting, northing, point_source)

# ---- Background tube block (D29) -------------------------------------------
bg <- tubes |> filter(is_background)
if (anyDuplicated(bg[c("station_code", "year")]))
  stop("More than one background tube in a station-year; D29 assumes at most one.")

bg_block <- bg |>
  transmute(station_code, year,
            bg_tube_id     = tube_id,
            bg_location    = location_description,
            bg_no2         = annual_mean_no2,
            bg_annualised  = flag_annualised,
            bg_low_capture = flag_lowcapture_not_annualised)

# Flag d anywhere at the station-year (2024-25 only; the 2022-23 report has no such flag)
flag_d <- tubes |>
  group_by(station_code, year) |>
  summarise(flag_d = if (all(year < 2024)) NA
                     else any(flag_no_suitable_background %in% TRUE |
                              rail_contribution_status == "no_suitable_background_flag"),
            .groups = "drop")

# ---- In-station NO2 block (D31) ---------------------------------------------
instation <- tubes |>
  filter(rail_contribution_status == "reported",
         !grepl(OUTSIDE_PATTERN, location_description, ignore.case = TRUE),
         !(flag_lowcapture_not_annualised %in% TRUE)) |>
  group_by(station_code, year) |>
  summarise(n_instation_tubes  = n(),
            instation_no2_mean = round(mean(annual_mean_no2), 2),
            instation_no2_max  = max(annual_mean_no2),
            .groups = "drop")

# ---- Stand-in site block (D15, D30) -------------------------------------------
wales <- standin |> distinct(station_code, year, in_wales, waqn_unavailable)
if (anyDuplicated(wales[c("station_code", "year")]))
  stop("in_wales / waqn_unavailable differ within a station-year.")

standin_wide <- standin |>
  select(station_code, year, rank, network, site_code, site_name, site_type,
         distance_km, no2 = no2_annual_mean, capture = no2_capture,
         within_rules, ratified) |>
  pivot_wider(names_from = rank, values_from = -c(station_code, year, rank),
              names_glue = "s{rank}_{.value}")
standin_wide <- standin_wide[c("station_code", "year",
  as.vector(t(outer(paste0("s", 1:4, "_"),
                    c("network", "site_code", "site_name", "site_type",
                      "distance_km", "no2", "capture", "within_rules", "ratified"),
                    paste0))))]

mean_dist <- function(d, k) if (length(d) >= k) round(mean(sort(d)[1:k]), 2) else NA_real_
standin_summary <- standin |>
  group_by(station_code, year) |>
  summarise(n_standin_sites   = n(),
            n_within_rules    = sum(within_rules),
            mean_dist_2_km    = mean_dist(distance_km[within_rules], 2),
            mean_dist_3_km    = mean_dist(distance_km[within_rules], 3),
            mean_dist_4_km    = mean_dist(distance_km[within_rules], 4),
            # Stage 2 baseline (D34): plain mean of all qualifying sites, only with >= 2
            baseline_no2          = if (sum(within_rules) >= 2)
                                      round(mean(no2_annual_mean[within_rules]), 3) else NA_real_,
            baseline_mean_dist_km = if (sum(within_rules) >= 2)
                                      round(mean(distance_km[within_rules]), 2) else NA_real_,
            .groups = "drop")

# ---- Footfall block (D65) -------------------------------------------------------
# Calendar year Y takes the ORR financial year April Y to March Y+1, matched on the
# real CRS code (D8). ORR's 2022-23 figures precede a method change (break in series).
footfall <- st_years |>
  left_join(stations |> select(station_code, crs), by = "station_code") |>
  left_join(orr |> select(tlc, fy_start_year, orr_station_name, financial_year, entries_exits),
            by = c("crs" = "tlc", "year" = "fy_start_year"), relationship = "many-to-one") |>
  transmute(station_code, year,
            footfall_entries_exits = entries_exits,
            footfall_financial_year = financial_year,
            footfall_break_in_series = year == 2022,
            orr_station_name)
unmatched <- footfall |> filter(is.na(footfall_entries_exits))
if (nrow(unmatched)) {
  print(unmatched, n = Inf)
  stop(nrow(unmatched), " station-years have no ORR entries + exits (listed above).")
}
norm <- function(x) gsub("[^a-z]", "", tolower(x))
name_diff <- footfall |>
  left_join(stations |> select(station_code, station_name), by = "station_code") |>
  filter(norm(station_name) != norm(orr_station_name)) |>
  distinct(station_code, station_name, orr_station_name)
if (nrow(name_diff)) {
  message("ORR station names that differ from the AQMN name (check the CRS match):")
  print(name_diff, n = Inf)
}
footfall <- footfall |> select(-orr_station_name)

# ---- Assemble ----------------------------------------------------------------
join1 <- function(x, y, name) {
  out <- left_join(x, y, by = intersect(c("station_code", "year"), names(y)),
                   relationship = "many-to-one")
  if (nrow(out) != nrow(x)) stop("Join with ", name, " changed the row count.")
  out
}

sy <- st_years |>
  join1(station_block, "stations") |>
  join1(wales, "stand-in Wales flags") |>
  join1(bg_block, "background tubes") |>
  join1(flag_d, "flag d") |>
  mutate(has_bg_tube = !is.na(bg_tube_id),
         bg_status = case_when(
           has_bg_tube & bg_low_capture %in% TRUE ~ "low_capture",
           has_bg_tube                            ~ "usable",
           flag_d %in% TRUE                       ~ "absent_flag_d",
           TRUE                                   ~ "absent_other"),
         is_gap_case = bg_status != "usable") |>
  join1(instation, "in-station tubes") |>
  mutate(n_instation_tubes = coalesce(n_instation_tubes, 0L)) |>
  join1(standin_summary, "stand-in summary") |>
  join1(standin_wide, "stand-in sites") |>
  join1(defra, "Defra maps") |>
  join1(covs, "covariates") |>
  join1(footfall, "footfall")

sy <- sy |>
  relocate(has_bg_tube, bg_status, is_gap_case, .after = flag_d)

# ---- Checks --------------------------------------------------------------------
stopifnot(
  nrow(sy) == nrow(st_years),
  !anyDuplicated(sy[c("station_code", "year")]),
  !anyNA(sy$station_name), !anyNA(sy$in_wales),
  !anyNA(sy$n_standin_sites),          # every station-year has stand-in sites
  !anyNA(sy$laqm_no2),                 # every station-year has a Defra value
  !anyNA(sy$traffic_load_300m),        # every station-year has covariates
  !anyNA(sy$footfall_entries_exits)    # every station-year has footfall (D65)
)

write_csv(sy, "data/processed/station_year.csv", na = "")

# ---- Report --------------------------------------------------------------------
message("Wrote data/processed/station_year.csv: ", nrow(sy), " rows, ",
        ncol(sy), " columns.")
print(count(sy, bg_status))
message("Gap cases: ", sum(sy$is_gap_case))
miss <- colSums(is.na(sy))
miss <- miss[miss > 0 & !grepl("^s[1-4]_", names(miss))]
message("Columns with missing values (excluding stand-in rank columns):")
print(miss)
