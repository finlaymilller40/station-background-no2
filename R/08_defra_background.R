# 08_defra_background.R
# Look up Defra modelled background values for each AQMN station-year
# (DECISIONS.md D17-D20).
#
# Inputs : data/raw/defra_maps/defra_maps_extract.csv.gz (R/07)
#          data/processed/stations.csv, data/processed/aqmn_tubes.csv
# Output : data/processed/defra_background.csv (one row per station-year)
#
# Values (µg/m³) for the 1 km square containing the station point, and the mean
# of the 3 x 3 block centred on it. The mean uses only squares with a value in
# every year (2022-2025) of that map, so each year averages the same squares;
# coastal squares that some years lack are left out, and the count is recorded.
# NOx sector values are "NOx as NO2".

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(tidyr)
})

ext <- read_csv("data/raw/defra_maps/defra_maps_extract.csv.gz", show_col_types = FALSE)
stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE) |>
  mutate(gx = floor(easting / 1000) * 1000 + 500, gy = floor(northing / 1000) * 1000 + 500)
st_years <- read_csv("data/processed/aqmn_tubes.csv", col_types = cols(.default = col_character())) |>
  distinct(station_code, year) |>
  mutate(year = as.integer(year)) |>
  left_join(stations |> select(station_code, gx, gy), by = "station_code")
stopifnot(!anyNA(st_years$gx))

# Map variables used, and their output names.
road_in <- c("nox_Motorway_in", "nox_Trunk_A_Rd_in", "nox_Primary_A_Rd_in", "nox_Minor_Rd+Cold_Start_in")
wide <- ext |>
  filter((map == "laqm2021" & variable %in% c("no2_Total_NO2", "nox_Total_NOx", "nox_Rail_in", road_in)) |
         (map == "pcm" & variable == "no2_Total_NO2")) |>
  mutate(variable = paste(map, variable, sep = "__")) |>
  select(-map) |>
  pivot_wider(names_from = variable, values_from = value) |>
  mutate(laqm_nox_road_in = rowSums(across(all_of(paste0("laqm2021__", road_in))))) |>
  transmute(year, x, y,
            laqm_no2         = `laqm2021__no2_Total_NO2`,
            pcm_no2          = `pcm__no2_Total_NO2`,
            laqm_nox         = `laqm2021__nox_Total_NOx`,
            laqm_nox_rail_in = `laqm2021__nox_Rail_in`,
            laqm_nox_road_in)

own <- st_years |>
  left_join(wide, by = c("year", "gx" = "x", "gy" = "y"))

# 3 x 3 means use only squares that have a value in every year of that map
# (D20), so a year whose map covers extra squares (PCM 2025 includes coastal
# squares the 2022-2024 files leave out) is averaged over the same squares.
YEARS <- 2022:2025
stopifnot(setequal(unique(wide$year), YEARS))
all_years <- function(v) wide |>
  filter(!is.na(.data[[v]])) |>
  count(x, y) |>
  filter(n == length(YEARS)) |>
  transmute(x, y, keep = TRUE)
keep_laqm <- all_years("laqm_no2") |> rename(keep_laqm = keep)
keep_pcm  <- all_years("pcm_no2")  |> rename(keep_pcm = keep)

block <- st_years |>
  cross_join(expand_grid(dx = -1:1, dy = -1:1)) |>
  mutate(x = gx + 1000 * dx, y = gy + 1000 * dy) |>
  left_join(wide, by = c("year", "x", "y")) |>
  left_join(keep_laqm, by = c("x", "y")) |>
  left_join(keep_pcm,  by = c("x", "y")) |>
  mutate(laqm_no2 = if_else(coalesce(keep_laqm, FALSE), laqm_no2, NA_real_),
         pcm_no2  = if_else(coalesce(keep_pcm,  FALSE), pcm_no2,  NA_real_)) |>
  group_by(station_code, year) |>
  summarise(laqm_no2_3x3   = mean(laqm_no2, na.rm = TRUE),
            pcm_no2_3x3    = mean(pcm_no2, na.rm = TRUE),
            n_squares_3x3_laqm = sum(!is.na(laqm_no2)),
            n_squares_3x3_pcm  = sum(!is.na(pcm_no2)),
            .groups = "drop")

out <- own |>
  left_join(block, by = c("station_code", "year")) |>
  transmute(station_code, year, grid_x = gx, grid_y = gy,
            laqm_no2 = round(laqm_no2, 3), laqm_no2_3x3 = round(laqm_no2_3x3, 3),
            pcm_no2 = round(pcm_no2, 3), pcm_no2_3x3 = round(pcm_no2_3x3, 3),
            n_squares_3x3_laqm, n_squares_3x3_pcm,
            laqm_nox = round(laqm_nox, 3), laqm_nox_rail_in = round(laqm_nox_rail_in, 4),
            laqm_nox_road_in = round(laqm_nox_road_in, 4),
            rail_in_share_of_nox = round(laqm_nox_rail_in / laqm_nox, 4)) |>
  arrange(station_code, year)

if (anyNA(out$laqm_no2) || anyNA(out$pcm_no2) || anyNA(out$laqm_nox)) {
  print(out |> filter(is.na(laqm_no2) | is.na(pcm_no2) | is.na(laqm_nox)))
  stop("Missing map values for some station squares")
}

write_csv(out, "data/processed/defra_background.csv", na = "")
message("Wrote data/processed/defra_background.csv: ", nrow(out), " station-years")

# ---- Report -------------------------------------------------------------------
options(width = 160)
cat("\nBy year (means across station-years):\n")
print(out |> group_by(year) |>
        # cor() and the difference come before laqm_no2/pcm_no2 are replaced by their means
        summarise(n = n(), r_laqm_pcm = cor(laqm_no2, pcm_no2),
                  laqm_3x3_minus_own = mean(laqm_no2_3x3 - laqm_no2),
                  laqm_no2 = mean(laqm_no2), pcm_no2 = mean(pcm_no2),
                  rail_share_median = median(rail_in_share_of_nox)))
cat("\nLargest in-square rail share of NOx:\n")
print(as.data.frame(out |> arrange(desc(rail_in_share_of_nox)) |>
        select(station_code, year, laqm_nox, laqm_nox_rail_in, rail_in_share_of_nox) |> head(8)), row.names = FALSE)
cat("\nStation-years whose 3x3 block has fewer than 9 squares present in every year:",
    sum(out$n_squares_3x3_laqm < 9), "(LAQM),", sum(out$n_squares_3x3_pcm < 9), "(PCM)\n")
