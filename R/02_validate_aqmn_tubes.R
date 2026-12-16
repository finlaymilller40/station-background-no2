# 02_validate_aqmn_tubes.R
# Validate data/processed/aqmn_tubes.csv against figures printed in the reports.
# Writes the full report to data/processed/validation_aqmn_tubes.txt and prints it.
#
# Checks:
#   1. Tube and station counts per year vs counts stated in the report text.
#   2. Min / quartiles / median / mean / max per year vs each report's summary
#      table (2022-23 Table 5; 2024-25 Table 5 and Table 14).
#   3. rail_contribution = tube - station background tube, where both exist.
#   4. 20 random rows with page numbers for spot-checking against the PDFs.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
})

tubes <- read_csv("data/processed/aqmn_tubes.csv",
                  col_types = cols(flags_raw_mean = "c", flags_raw_rail = "c",
                                   station_manager = "c", correction_note = "c", .default = col_guess()))

out_file <- "data/processed/validation_aqmn_tubes.txt"
sink(out_file, split = TRUE)
options(width = 140, pillar.width = 140)
on.exit(sink(), add = TRUE)

cat("Validation of data/processed/aqmn_tubes.csv\n")
cat("Rows:", nrow(tubes), "\n\n")

# ---- 1. Counts --------------------------------------------------------------
# Stated in the reports' text (section 5.1 of each report):
#  2022-23: "105 stations (516 individual diffusion tubes) in 2022 and
#            71 stations (405 individual diffusion tubes) in 2023"
#  2024-25: "73 stations (418 individual diffusion tubes) in 2024 and 2025";
#           Table 5 gives "Number of tubes" 410 (2024) and 407 (2025), which
#           excludes tubes with <25% data capture.
stated <- tribble(
  ~year, ~stated_stations, ~stated_tubes, ~stated_tubes_in_stats,
  2022,  105,              516,           NA,
  2023,   71,              405,           NA,
  2024,   73,              418,           410,
  2025,   73,              418,           407
)
counts <- tubes |>
  group_by(year) |>
  summarise(stations = n_distinct(station_code),
            tubes    = n(),
            tubes_excl_lowcapture = sum(!(flag_lowcapture_not_annualised %in% TRUE)),
            .groups = "drop") |>
  left_join(stated, by = "year") |>
  mutate(stations_ok = stations == stated_stations,
         tubes_ok    = tubes == stated_tubes,
         stats_n_ok  = is.na(stated_tubes_in_stats) | tubes_excl_lowcapture == stated_tubes_in_stats)
cat("== 1. Counts per year ==\n")
print(as.data.frame(counts), row.names = FALSE)

cat("\nStations in the 2024-25 table, by year (tubes with a printed value):\n")
st24 <- tubes |> filter(year %in% c(2024, 2025)) |> distinct(year, station_code)
cat("  only in 2024:", paste(setdiff(st24$station_code[st24$year == 2024], st24$station_code[st24$year == 2025]), collapse = ", "), "\n")
cat("  only in 2025:", paste(setdiff(st24$station_code[st24$year == 2025], st24$station_code[st24$year == 2024]), collapse = ", "), "\n")
cat("  distinct across both years:", n_distinct(st24$station_code), "\n")
tb24 <- tubes |> filter(year %in% c(2024, 2025)) |> distinct(year, tube_id)
cat("  tubes only in 2024:", paste(setdiff(tb24$tube_id[tb24$year == 2024], tb24$tube_id[tb24$year == 2025]), collapse = ", "), "\n")
cat("  tubes only in 2025:", paste(setdiff(tb24$tube_id[tb24$year == 2025], tb24$tube_id[tb24$year == 2024]), collapse = ", "), "\n")
cat("  distinct tubes across both years:", n_distinct(tb24$tube_id), "\n")

# ---- 2. Summary statistics ----------------------------------------------------
published <- tribble(
  ~year, ~min, ~lq,  ~median, ~mean, ~uq,  ~max,
  2022,  5.2,  19.4, 26.5,    31.5,  35.8, 204.5,
  2023, 11.6,  27.4, 35.3,    43.0,  46.9, 327.8,
  2024, 12.0,  26.2, 33.2,    41.5,  45.4, 319.7,
  2025, 11.5,  25.0, 31.6,    39.5,  43.0, 319.4
)
stat_fun <- function(d, type) {
  d |> group_by(year) |>
    summarise(n = n(), min = min(annual_mean_no2),
              lq = quantile(annual_mean_no2, 0.25, type = type),
              median = median(annual_mean_no2), mean = mean(annual_mean_no2),
              uq = quantile(annual_mean_no2, 0.75, type = type),
              max = max(annual_mean_no2), .groups = "drop")
}
compare <- function(calc, label) {
  long_c <- calc |> pivot_longer(c(min, lq, median, mean, uq, max), names_to = "stat", values_to = "calc")
  long_p <- published |> pivot_longer(-year, names_to = "stat", values_to = "published")
  cmp <- left_join(long_c, long_p, by = c("year", "stat")) |>
    mutate(calc = round(calc, 1), diff = round(calc - published, 1))
  cat("\n--", label, "--\n")
  print(as.data.frame(cmp |> select(year, n, stat, calc, published, diff) |>
          pivot_wider(names_from = stat, values_from = c(calc, published, diff)) |>
          select(year, n, starts_with("diff"))), row.names = FALSE)
  invisible(cmp)
}
cat("\n== 2. Summary statistics vs published (differences shown; 0 = match to 1 d.p.) ==\n")
cat("Published values: 2022-23 report Table 5; 2024-25 report Table 5 / Table 14.\n")
cat("2024-25 text says tubes with <25% capture are excluded from the statistics.\n")
all_rows  <- tubes
excl_low  <- tubes |> filter(!(flag_lowcapture_not_annualised %in% TRUE))
c7a <- compare(stat_fun(all_rows, 7), "All tube-years, quartiles type 7 (Excel QUARTILE.INC)")
c7e <- compare(stat_fun(excl_low, 7), "Excluding <25% capture (flag c), quartiles type 7")
c6e <- compare(stat_fun(excl_low, 6), "Excluding <25% capture (flag c), quartiles type 6 (Excel QUARTILE.EXC)")

# ---- 3. Rail contribution ---------------------------------------------------
cat("\n== 3. rail_contribution vs (tube - station background) ==\n")
bg <- tubes |> filter(is_background) |>
  group_by(station_code, year) |>
  summarise(n_bg = n(), bg_value = first(annual_mean_no2), bg_tube = first(tube_id), .groups = "drop")
cat("Station-years with more than one background tube:", sum(bg$n_bg > 1), "\n")
rc <- tubes |>
  filter(!is.na(rail_contribution)) |>
  left_join(bg, by = c("station_code", "year")) |>
  mutate(recalc = annual_mean_no2 - bg_value,
         diff   = round(rail_contribution - recalc, 2))
# Each printed value is rounded to 0.1, so the recomputed difference can be off
# by up to 0.15 (three rounding errors of up to 0.05 each).
cat("Corrections applied (flag_corrected):\n")
print(as.data.frame(tubes |> filter(flag_corrected) |>
        select(tube_id, year, rail_contribution_printed, rail_contribution, correction_note)), row.names = FALSE)
cat("Printed values compared with recomputed values (before correction):",
    sum(abs(rc$rail_contribution_printed - rc$recalc) > 0.15 + 1e-9, na.rm = TRUE), "mismatches\n")
cat("Reported rail contributions (after correction):", nrow(rc), "\n")
cat("  with no background value at the station that year:", sum(is.na(rc$bg_value)), "\n")
cat("  |diff| <= 0.05:", sum(abs(rc$diff) <= 0.05 + 1e-9, na.rm = TRUE), "\n")
cat("  0.05 < |diff| <= 0.15 (rounding):", sum(abs(rc$diff) > 0.05 + 1e-9 & abs(rc$diff) <= 0.15 + 1e-9, na.rm = TRUE), "\n")
cat("  |diff| > 0.15 (mismatch):", sum(abs(rc$diff) > 0.15 + 1e-9, na.rm = TRUE), "\n")
mism <- rc |> filter(is.na(bg_value) | abs(diff) > 0.15 + 1e-9) |>
  select(tube_id, year, location_description, annual_mean_no2, flags_raw_mean, bg_tube, bg_value,
         rail_contribution, recalc, diff, source_page) |>
  arrange(year, tube_id)
if (nrow(mism) > 0) {
  cat("\nMismatches and rail contributions without a background value:\n")
  print(as.data.frame(mism), row.names = FALSE)
}

cat("\nWhy rail contribution is blank, by year:\n")
print(as.data.frame(tubes |> count(year, rail_contribution_status) |>
        pivot_wider(names_from = year, values_from = n, values_fill = 0)), row.names = FALSE)

# ---- Other checks -----------------------------------------------------------
cat("\n== Other checks ==\n")
cat("is_background (bold) vs description text disagreements:", sum(tubes$background_marker_disagree), "\n")
cat("Station-years with a background tube flagged <25% capture:\n")
print(as.data.frame(tubes |> filter(is_background, flag_lowcapture_not_annualised %in% TRUE) |>
        select(tube_id, year, annual_mean_no2, source_page)), row.names = FALSE)
cat("\nValues outside the range of the rest of their station-year (|z| > 3 within station):\n")
odd <- tubes |> group_by(station_code, year) |>
  mutate(med = median(annual_mean_no2), ratio = annual_mean_no2 / med) |> ungroup() |>
  filter(ratio < 0.25) |>
  select(tube_id, year, location_description, annual_mean_no2, med, flags_raw_mean, source_page)
cat("(shown: values less than a quarter of their station-year median)\n")
print(as.data.frame(odd), row.names = FALSE)

# ---- 4. Random rows for spot-checking -----------------------------------------
cat("\n== 4. 20 random rows for spot-checking (seed 20261213) ==\n")
set.seed(20261213)
spot <- tubes |> slice_sample(n = 20) |>
  select(source_report, source_page, tube_id, station_name, location_description, is_background,
         year, annual_mean_no2, rail_contribution, flags_raw_mean, flags_raw_rail) |>
  arrange(source_report, source_page, tube_id, year)
print(as.data.frame(spot), row.names = FALSE)
cat("\nNote: source_page is the PDF page number. The number printed at the foot of the page is\n",
    "4 lower in the 2022-23 report and 5 lower in the 2024-25 report.\n")
