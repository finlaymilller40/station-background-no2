# 21_gap_fill_year_shift.R
# Year-shifted estimate for the 4 situation 1 gap cases (DECISIONS.md D96), using the
# D94 method, which was ADDED AFTER SEEING THE MAIN STAGE 2 RESULTS. A comparison only:
# the official gap estimates (D90, results/gap_fill/gap_fill.csv) are unchanged.
#
#   estimate = mean of the station's usable model rows
#              + (year effect of the gap year - mean year effect of those rows' years)
#   Year effects: OLS bg_no2 ~ factor(station_code) + factor(year) on all 284 model rows.
#   No prediction interval: the method has no inner loop, so no empirical interval (D71).
#   Rail contribution: in-station mean (as gap_fill.csv, D91) minus the year-shifted
#   estimate, as a point value only.
#
# Input : data/processed/station_year.csv, results/gap_fill/gap_fill.csv (R/18)
# Output: results/gap_fill/year_shift_situation1.csv  one row per situation 1 gap case
#         results/gap_fill/year_effects_all_rows.csv  year effects from all 284 rows

source("R/13_stage2_functions.R")

OUT <- "results/gap_fill"
d   <- model_rows("main", read_station_year())
gap <- read_csv(file.path(OUT, "gap_fill.csv"), show_col_types = FALSE) |> filter(situation == 1)
stopifnot(nrow(gap) == 4)

fit <- lm(bg_no2 ~ factor(station_code) + factor(year), data = d)
eff <- setNames(c(0, coef(fit)[paste0("factor(year)", YEARS[-1])]), YEARS)
stopifnot(!anyNA(eff))
write_csv(tibble(year = YEARS, effect_vs_2022 = unname(eff),
                 effect_centred = unname(eff) - mean(eff), n_rows = nrow(d)),
          file.path(OUT, "year_effects_all_rows.csv"))

e <- function(y) unname(eff[as.character(y)])
out <- gap |>
  rowwise() |>
  mutate(
    model_years   = paste(sort(d$year[d$station_code == station_code]), collapse = ", "),
    station_years_estimate = mean(d$bg_no2[d$station_code == station_code]),
    year_adjustment = e(year) - mean(e(d$year[d$station_code == station_code])),
    year_shift_estimate = station_years_estimate + year_adjustment) |>
  ungroup() |>
  mutate(
    official_estimate = estimate,
    rail_contribution_official   = rail_contribution,
    rail_contribution_year_shift = instation_no2_mean - year_shift_estimate,
    interval = "none: the year-shift method has no prediction interval") |>
  select(station_code, station_name, year, model_years, official_estimate,
         station_years_estimate, year_adjustment, year_shift_estimate,
         instation_no2_mean, rail_contribution_official, rail_contribution_year_shift, interval)
stopifnot(isTRUE(all.equal(out$official_estimate, out$station_years_estimate)))
write_csv(out, file.path(OUT, "year_shift_situation1.csv"))
print(as.data.frame(out |> select(-interval, -station_name)))
message("Wrote ", OUT, "/year_shift_situation1.csv and year_effects_all_rows.csv")
