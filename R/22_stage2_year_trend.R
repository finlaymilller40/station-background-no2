# 22_stage2_year_trend.R
# Descriptive year-trend tables for the technical note (DECISIONS.md D97), ADDED AFTER
# SEEING THE MAIN STAGE 2 RESULTS. No method is fitted or scored here; no existing output
# is changed.
#
#   trend_by_area.csv        mean tube, nearby sites and map per year at stations with a
#                            usable tube in all 4 years (same stations every year), for all
#                            stations, London and outside London (ORR region)
#   trend_slopes.csv         straight-line slope of those yearly means (ug/m3 per year)
#   change_correlations.csv  station by station, consecutive usable years: correlation of
#                            the tube's change with each time-varying input's change
#   year_effects_inputs.csv  year effects (station and year fixed effects, 284 model rows)
#                            for the tube, nearby sites and map, with the bias-adjustment
#                            intercepts and slopes printed in the RSSB reports
#   situation1_by_area.csv   situation 1 bias and MAE, London vs outside London, for the
#                            winner, the year shift (D94) and the lowest-error model (D95)
#
# Input : data/processed/station_year.csv, data/raw/orr/orr_station_usage_extract.csv,
#         data/raw/rssb/bias_adjustment_factors.csv (transcribed from the reports),
#         results/stage2/year_shift/predictions.csv.gz, results/stage2/min_error_model/predictions.csv.gz

source("R/13_stage2_functions.R")
OUT <- "results/stage2/year_trend"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

sy  <- read_station_year()
orr <- read_csv("data/raw/orr/orr_station_usage_extract.csv", show_col_types = FALSE) |> distinct(tlc, region)
area_of <- sy |> distinct(station_code, crs) |> left_join(orr, by = c("crs" = "tlc")) |>
  transmute(station_code, area = if_else(region == "London", "London", "Outside London"))
stopifnot(!anyNA(area_of$area))

# ---- Yearly trend, same stations every year --------------------------------------------------
u <- sy |> filter(bg_status == "usable") |> left_join(area_of, by = "station_code")
full4 <- u |> group_by(station_code) |> filter(n_distinct(year) == length(YEARS)) |> ungroup()
trend_for <- function(d, lab) {
  near_st <- d |> group_by(station_code) |> filter(all(!is.na(baseline_no2))) |> ungroup()
  d |> group_by(year) |> summarise(n_stations = n_distinct(station_code), tube = mean(bg_no2),
                                   map = mean(laqm_no2), .groups = "drop") |>
    left_join(near_st |> group_by(year) |>
                summarise(n_stations_nearby = n_distinct(station_code), nearby = mean(baseline_no2), .groups = "drop"),
              by = "year") |>
    mutate(area = lab, .before = 1)
}
trend <- bind_rows(trend_for(full4, "All"), trend_for(filter(full4, area == "London"), "London"),
                   trend_for(filter(full4, area == "Outside London"), "Outside London"))
write_csv(trend, file.path(OUT, "trend_by_area.csv"))
slope <- function(y, x) unname(coef(lm(y ~ x))[2])
write_csv(trend |> group_by(area) |>
            summarise(n_stations = first(n_stations), tube = slope(tube, year), nearby = slope(nearby, year),
                      map = slope(map, year), .groups = "drop"),
          file.path(OUT, "trend_slopes.csv"))

# ---- Station-level year-to-year changes ------------------------------------------------------
pr <- u |> arrange(station_code, year) |> group_by(station_code) |>
  mutate(gap = year - lag(year),
         d_tube = bg_no2 - lag(bg_no2), d_nearby = baseline_no2 - lag(baseline_no2),
         d_map = laqm_no2 - lag(laqm_no2),
         d_footfall = log(footfall_entries_exits) - log(lag(footfall_entries_exits)),
         d_traffic = if_else(traffic_load_300m > 0 & lag(traffic_load_300m) > 0,
                             log(traffic_load_300m) - log(lag(traffic_load_300m)), NA_real_)) |>
  ungroup() |> filter(gap == 1)
cc <- function(v, size_fun, unit) {
  ok <- !is.na(pr[[v]]); t <- cor.test(pr$d_tube[ok], pr[[v]][ok])
  tibble(input = sub("^d_", "", v), correlation = unname(t$estimate), ci_low = t$conf.int[1],
         ci_high = t$conf.int[2], n_pairs = sum(ok), n_stations = n_distinct(pr$station_code[ok]),
         median_abs_change = size_fun(pr[[v]][ok]), change_unit = unit)
}
pct_size <- function(x) 100 * median(abs(exp(x) - 1))
write_csv(bind_rows(
  tibble(input = "tube", correlation = NA, ci_low = NA, ci_high = NA, n_pairs = nrow(pr),
         n_stations = n_distinct(pr$station_code), median_abs_change = median(abs(pr$d_tube)), change_unit = "ugm3"),
  cc("d_nearby", function(x) median(abs(x)), "ugm3"), cc("d_map", function(x) median(abs(x)), "ugm3"),
  cc("d_footfall", pct_size, "percent"), cc("d_traffic", pct_size, "percent")),
  file.path(OUT, "change_correlations.csv"))

# ---- Year effects of the tube and its inputs, 284 model rows ---------------------------------
d <- model_rows("main", sy)
ye <- function(col) {
  fit <- lm(as.formula(paste(col, "~ factor(station_code) + factor(year)")), data = d)
  c(0, unname(coef(fit)[paste0("factor(year)", YEARS[-1])]))
}
bias_adj <- read_csv("data/raw/rssb/bias_adjustment_factors.csv", show_col_types = FALSE)
write_csv(tibble(year = YEARS, tube = ye("bg_no2"), nearby = ye("b_nearby"), map = ye("a_map")) |>
            left_join(select(bias_adj, year, intercept_ugm3, slope_factor), by = "year") |>
            mutate(intercept_vs_2022 = intercept_ugm3 - intercept_ugm3[year == min(YEARS)]),
          file.path(OUT, "year_effects_inputs.csv"))

# ---- Situation 1 by area ------------------------------------------------------------------
ys <- read_csv("results/stage2/year_shift/predictions.csv.gz", show_col_types = FALSE) |>
  filter(situation == 1) |> select(repeat_id, round, station_code, year, bg_no2, station_years = winner, year_shift)
me <- read_csv("results/stage2/min_error_model/predictions.csv.gz", show_col_types = FALSE) |>
  filter(situation == 1) |> select(repeat_id, round, station_code, year, min_error)
p <- inner_join(ys, me, by = c("repeat_id", "round", "station_code", "year")) |> left_join(area_of, by = "station_code")
stopifnot(nrow(p) == N_REPEAT * sum(has_other_years(d)))
write_csv(p |> tidyr::pivot_longer(c(station_years, year_shift, min_error), names_to = "method", values_to = "estimate") |>
            mutate(e = estimate - bg_no2) |> group_by(area, method) |>
            summarise(n_rows = n_distinct(paste(station_code, year)), n_stations = n_distinct(station_code),
                      bias = mean(e), mae = mean(abs(e)), .groups = "drop"),
          file.path(OUT, "situation1_by_area.csv"))
message("Wrote ", OUT, "/")
