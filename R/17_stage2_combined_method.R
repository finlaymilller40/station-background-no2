# 17_stage2_combined_method.R
# Situation 2 only: the combined method "nearby sites unless busy" (DECISIONS.md D89),
# ADDED AFTER SEEING THE MAIN STAGE 2 RESULTS. Not part of the winner rule (D75).
#
#   combined = average station  if footfall that year > CUTOFF, or no nearby-sites value
#            = nearby sites     otherwise
# Scored from the saved situation 2 predictions of methods 1 and 3 (main run, R/14):
# no refitting. Compared with the average station on exactly the same rows.
#
# Input : results/stage2/predictions.csv.gz (R/14), data/processed/station_year.csv
# Output: results/stage2/combined_method/
#   scores.csv          rows subset x method x metric, 95% station-bootstrap interval
#   difference.csv      combined minus average station, paired, per rows subset and metric
#   cutoff_counts.csv   rows and stations each side of the cut-off
#   sensitivity.csv     overall scores at cut-offs of 10, 20 and 40 million (sensitivity only)

source("R/13_stage2_functions.R")

CUTOFF      <- 20e6                  # D89
SENS_CUTOFF <- c(10e6, 20e6, 40e6)   # sensitivity only, not for choosing the cut-off
N_BOOT      <- 1000
OUT         <- "results/stage2/combined_method"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

sy <- read_station_year()
d  <- model_rows("main", sy)
usable_years <- d |> count(station_code, name = "usable_years")

pred <- read_csv("results/stage2/predictions.csv.gz", show_col_types = FALSE) |>
  filter(situation == 2, method %in% c("avg_station", "nearby_sites")) |>
  select(repeat_id, station_code, year, bg_no2, method, estimate) |>
  tidyr::pivot_wider(names_from = method, values_from = estimate) |>
  left_join(sy |> select(station_code, year, footfall = footfall_entries_exits),
            by = c("station_code", "year")) |>
  left_join(usable_years, by = "station_code")
stopifnot(nrow(pred) == N_REPEAT * nrow(d), !anyNA(pred$avg_station), !anyNA(pred$footfall))

combine <- function(p, cutoff)
  ifelse(p$footfall > cutoff | is.na(p$nearby_sites), p$avg_station, p$nearby_sites)

long_for <- function(p, cutoff) bind_rows(
  p |> transmute(station_code, year, usable_years, bg_no2, method = "avg_station", estimate = avg_station),
  p |> transmute(station_code, year, usable_years, bg_no2, method = "combined", estimate = combine(p, cutoff)))

# ---- Station bootstrap (as R/16; paired: same resampled stations for both methods) ----
boot_weights <- function(stations) {
  set.seed(BOOT_SEED)
  W <- do.call(rbind, lapply(seq_len(N_BOOT), function(b)
    tabulate(match(sample(stations, replace = TRUE), stations), length(stations))))
  colnames(W) <- stations
  W
}
metric_draws <- function(p, W) {
  st <- colnames(W)
  sums <- p |> mutate(e = estimate - bg_no2) |> group_by(method, station_code) |>
    summarise(n = n(), s_e = sum(e), s_abs = sum(abs(e)), s_in5 = sum(abs(e) <= 5),
              s_x = sum(estimate), s_y = sum(bg_no2), s_xx = sum(estimate^2),
              s_yy = sum(bg_no2^2), s_xy = sum(estimate * bg_no2), .groups = "drop")
  lapply(split(sums, sums$method), function(s) {
    M <- as.matrix(s[match(st, s$station_code), c("n", "s_e", "s_abs", "s_in5", "s_x", "s_y", "s_xx", "s_yy", "s_xy")])
    M[is.na(M)] <- 0
    calc <- function(Wm) {
      S <- Wm %*% M
      N <- S[, "n"]
      cor <- (S[, "s_xy"] - S[, "s_x"] * S[, "s_y"] / N) /
        sqrt((S[, "s_xx"] - S[, "s_x"]^2 / N) * (S[, "s_yy"] - S[, "s_y"]^2 / N))
      cbind(bias = S[, "s_e"] / N, mae = S[, "s_abs"] / N, within_5 = S[, "s_in5"] / N,
            correlation = if (s$method[1] == "avg_station") NA_real_ else cor)   # D82
    }
    list(point = calc(matrix(1, 1, length(st))), boot = calc(W))
  })
}
ci <- function(x) if (all(is.na(x))) c(NA_real_, NA_real_) else unname(quantile(x, c(0.025, 0.975), na.rm = TRUE))
METRICS <- c("bias", "mae", "within_5", "correlation")

score_subset <- function(p, label) {
  W  <- boot_weights(sort(unique(p$station_code)))
  dr <- metric_draws(p, W)
  n_rows <- n_distinct(paste(p$station_code, p$year))
  n_st   <- n_distinct(p$station_code)
  sc <- bind_rows(lapply(names(dr), function(m) bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr[[m]]$boot[, k])
    tibble(rows = label, method = m, metric = k, estimate = unname(dr[[m]]$point[1, k]),
           ci_low = v[1], ci_high = v[2], n_rows = n_rows, n_stations = n_st)
  }))))
  df <- bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr$combined$boot[, k] - dr$avg_station$boot[, k])
    tibble(rows = label, comparison = "combined minus avg_station", metric = k,
           estimate = unname(dr$combined$point[1, k] - dr$avg_station$point[1, k]),
           ci_low = v[1], ci_high = v[2], n_rows = n_rows, n_stations = n_st)
  }))
  list(scores = sc, diff = df)
}

p20 <- long_for(pred, CUTOFF)
res <- c(list(score_subset(p20, "all")),
         lapply(sort(unique(p20$usable_years)), function(k)
           score_subset(filter(p20, usable_years == k), paste0("usable_years_", k))))
write_csv(bind_rows(lapply(res, `[[`, "scores")), file.path(OUT, "scores.csv"))
write_csv(bind_rows(lapply(res, `[[`, "diff")), file.path(OUT, "difference.csv"))

# ---- Rows and stations each side of the cut-off --------------------------------------------
rows1 <- pred |> filter(repeat_id == 1)
write_csv(rows1 |> mutate(side = if_else(footfall > CUTOFF, "above_20m_uses_avg_station", "at_or_below_20m_uses_nearby_sites")) |>
            group_by(side) |>
            summarise(n_rows = n(), n_stations = n_distinct(station_code),
                      stations = paste(sort(unique(station_code)), collapse = ";"), .groups = "drop"),
          file.path(OUT, "cutoff_counts.csv"))

# ---- Sensitivity: other cut-offs (not for choosing the cut-off) ------------------------------
write_csv(bind_rows(lapply(SENS_CUTOFF, function(cu) {
  p <- long_for(pred, cu) |> filter(method == "combined")
  e <- p$estimate - p$bg_no2
  tibble(cutoff = cu, n_rows_above = sum(rows1$footfall > cu),
         n_stations_above = n_distinct(rows1$station_code[rows1$footfall > cu]),
         bias = mean(e), mae = mean(abs(e)), within_5 = mean(abs(e) <= 5))
})), file.path(OUT, "sensitivity.csv"))
message("Wrote ", OUT, "/")
