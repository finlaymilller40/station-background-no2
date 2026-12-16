# 18_gap_fill.R
# Fill the 24 gap cases with the Stage 2 winners (DECISIONS.md D90; D40, D75).
#
#   Situation 1 (station has usable years in the 284 model rows): method 2, the mean
#     of the station's usable model rows.
#   Situation 2 (station has none): method 1, the mean of all 284 model rows.
#   95% prediction interval: the empirical interval checked in Stage 2 (D71, check iii),
#     built the same way with all 284 rows as the training set: the 2.5% and 97.5%
#     quantiles of the method's errors over the inner-loop rounds of R/15 (5 station
#     groups, seed SEED, situation_rounds()), subtracted from the estimate.
#   Stations monitored only in 2022 (situation 2): the nearby-sites average (method 3)
#     shown as a flagged comparison, not as the estimate.
#   Rail contribution: mean in-station NO2 minus the estimated background, with the
#     background interval carried through (in-station mean taken as measured). In-station
#     tubes as D31 rules (2) and (3): not taxi rank, roadside or bus stop; not <25% capture.
#     D31 rule (1) (a published rail contribution) is dropped, since gap cases have none.
#
# Input : data/processed/station_year.csv, data/processed/aqmn_tubes.csv
# Output: results/gap_fill/
#   gap_fill.csv        one row per gap case
#   interval_errors.csv the quantiles used for each winning method's interval

source("R/13_stage2_functions.R")

OUT <- "results/gap_fill"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)
OUTSIDE_PATTERN <- "taxi|roadside|bus stop"   # as R/12 (D31)
FLAG_2022 <- paste("at 1-year test stations the average-station method read about 7 ug/m3",
                   "high (MAE 7.3); nearby sites was unbiased (MAE 4.4)")

sy    <- read_station_year()
tubes <- read_csv("data/processed/aqmn_tubes.csv", show_col_types = FALSE, guess_max = 1e4)
d     <- model_rows("main", sy)

# ---- Empirical intervals from all 284 rows (D71, as R/15's inner loop) ----------------------
groups <- station_groups(d$station_code, N_INNER, SEED)
q_for <- function(situation, method) {
  rounds <- situation_rounds(d, groups, situation)
  e <- unlist(lapply(rounds, function(r)
    simple_preds(d[-r$test, ], d[r$test, ], situation)[[method]] - d$bg_no2[r$test]))
  stopifnot(!anyNA(e))
  tibble(situation = situation, method = method, n_errors = length(e),
         q025 = unname(quantile(e, 0.025)), q975 = unname(quantile(e, 0.975)))
}
q <- bind_rows(q_for(1, "station_years"), q_for(2, "avg_station"))

# ---- Gap cases --------------------------------------------------------------------------
st_mean <- tapply(d$bg_no2, d$station_code, mean)
st_n    <- table(d$station_code)
monitored <- tubes |> distinct(station_code, year) |> group_by(station_code) |>
  summarise(years_monitored = paste(sort(year), collapse = ", "), .groups = "drop")

instation <- tubes |>
  filter(!is_background,
         !grepl(OUTSIDE_PATTERN, location_description, ignore.case = TRUE),
         !(flag_lowcapture_not_annualised %in% TRUE), !is.na(annual_mean_no2)) |>
  group_by(station_code, year) |>
  summarise(n_instation_tubes = n(), instation_no2_mean = mean(annual_mean_no2), .groups = "drop")

gap <- sy |>
  filter(is_gap_case) |>
  select(station_code, station_name, year, bg_status, baseline_no2, n_within_rules) |>
  left_join(monitored, by = "station_code") |>
  left_join(instation, by = c("station_code", "year")) |>
  mutate(
    n_instation_tubes = coalesce(n_instation_tubes, 0L),
    situation = if_else(station_code %in% names(st_mean), 1L, 2L),
    usable_years_in_model = as.integer(coalesce(as.vector(st_n[station_code]), 0L)),
    method = if_else(situation == 1, "station_years", "avg_station"),
    estimate = if_else(situation == 1, as.vector(st_mean[station_code]), mean(d$bg_no2))) |>
  left_join(q, by = c("situation", "method")) |>
  mutate(
    pi_low  = estimate - q975,
    pi_high = estimate - q025,
    only_2022 = situation == 2 & years_monitored == "2022",
    nearby_comparison = if_else(only_2022, baseline_no2, NA_real_),
    rail_contribution = instation_no2_mean - estimate,
    rail_low  = instation_no2_mean - pi_high,
    rail_high = instation_no2_mean - pi_low,
    rail_interval_crosses_zero = rail_low < 0 & rail_high > 0,
    flags = vapply(seq_len(n()), function(i) paste(c(
      if (only_2022[i]) FLAG_2022,
      if (situation[i] == 2 & is.na(baseline_no2[i])) "no nearby-sites value",
      if (n_instation_tubes[i] == 0) "no in-station tube with >=25% capture: no rail contribution",
      if (isTRUE(rail_interval_crosses_zero[i])) "rail contribution interval crosses zero"),
      collapse = "; "), character(1))) |>
  select(station_code, station_name, year, situation, bg_status, years_monitored,
         usable_years_in_model, method, estimate, pi_low, pi_high, only_2022,
         nearby_comparison, n_within_rules, n_instation_tubes, instation_no2_mean,
         rail_contribution, rail_low, rail_high, rail_interval_crosses_zero, flags) |>
  arrange(situation, station_code, year)

# ---- Checks -----------------------------------------------------------------------------
stopifnot(nrow(gap) == 24, sum(gap$situation == 1) == 4, sum(gap$situation == 2) == 20,
          sum(gap$only_2022) == 8, !anyNA(gap$estimate), !anyNA(gap$pi_low),
          all(gap$pi_low < gap$estimate & gap$estimate < gap$pi_high))

write_csv(gap, file.path(OUT, "gap_fill.csv"))
write_csv(q, file.path(OUT, "interval_errors.csv"))
print(as.data.frame(q))
print(as.data.frame(gap |> select(station_code, year, situation, estimate, pi_low, pi_high,
                                   nearby_comparison, n_instation_tubes, rail_contribution,
                                   rail_low, rail_high)), digits = 3)
