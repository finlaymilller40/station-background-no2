# 19_stage2_year_shift.R
# Method A, a year-shift adjustment (DECISIONS.md D94), ADDED AFTER SEEING THE MAIN
# STAGE 2 RESULTS (it follows from the 2022-2025 trend check). Not part of the winner
# rule (D75); the winners and the gap fill (D90) are unchanged.
#
#   Situation 1: station's other years + (year effect of hidden year
#                                         - mean year effect of those other years)
#   Situation 2: average station + (year effect of hidden year
#                                   - mean year effect over the training rows)
#
# Year effects come from the training rows of each outer round only: OLS
#   bg_no2 ~ factor(station_code) + factor(year)
# so each station is compared with itself across years and the mix of stations
# reporting in a year does not distort them. In situation 2 the average station is the
# mean of the training rows, a mix of years, so the hidden year's effect is taken
# relative to the row-weighted mean effect of those rows (D94).
#
# Same outer rounds as R/14 (same seeds and station groups, all 5 repeats), so the
# hidden rows are exactly those of the main run. Scored with the same station bootstrap
# as R/16 (1,000 resamples, BOOT_SEED), paired against the current winner.
#
# Input : data/processed/station_year.csv, results/stage2/predictions.csv.gz (winners),
#         results/stage2/scores.csv (check that the winner's scores are reproduced)
# Output: results/stage2/year_shift/
#   predictions.csv.gz  repeat x situation x hidden row: year_shift and winner estimates
#   scores.csv          situation x rows subset (all, year_2022..2025) x method x metric
#   difference.csv      year_shift minus winner, paired bootstrap, per situation x subset
#   year_effects.csv    year effects per outer round (relative to 2022)
#   year_effects_summary.csv  mean, min and max over rounds, per situation and year

source("R/13_stage2_functions.R")

N_BOOT  <- 1000
METRICS <- c("bias", "mae", "within_5", "correlation")
WINNER  <- c(`1` = "station_years", `2` = "avg_station")
OUT     <- "results/stage2/year_shift"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

d <- model_rows("main", read_station_year())

# Year effects (relative to 2022) from one training set
year_effects <- function(train) {
  fit <- lm(bg_no2 ~ factor(station_code) + factor(year), data = train)
  cf  <- coef(fit)
  eff <- setNames(c(0, cf[paste0("factor(year)", YEARS[-1])]), YEARS)
  if (anyNA(eff)) stop("A year effect could not be estimated")
  eff
}

year_shift_preds <- function(train, test, situation, eff) {
  e <- function(y) unname(eff[as.character(y)])
  if (situation == 1) {
    vapply(seq_len(nrow(test)), function(i) {
      oth <- train[train$station_code == test$station_code[i], ]
      mean(oth$bg_no2) + e(test$year[i]) - mean(e(oth$year))
    }, numeric(1))
  } else {
    mean(train$bg_no2) + e(test$year) - mean(e(train$year))
  }
}

# ---- Outer rounds, rebuilt exactly as R/14 ------------------------------------------------
preds <- list(); effs <- list()
for (r in seq_len(N_REPEAT)) {
  groups <- station_groups(d$station_code, N_OUTER, SEED + r)
  for (sit in c(2, 1)) {
    rounds <- situation_rounds(d, groups, sit)
    for (i in seq_along(rounds)) {
      test  <- d[rounds[[i]]$test, ]
      train <- d[-rounds[[i]]$test, ]
      eff <- year_effects(train)
      preds[[length(preds) + 1]] <- tibble(
        repeat_id = r, situation = sit, round = i, hidden_year = rounds[[i]]$year,
        station_code = test$station_code, year = test$year, bg_no2 = test$bg_no2,
        bg_annualised = test$bg_annualised,
        year_shift = year_shift_preds(train, test, sit, eff))
      effs[[length(effs) + 1]] <- tibble(repeat_id = r, situation = sit, round = i,
                                         year = YEARS, effect_vs_2022 = unname(eff))
    }
  }
}
preds <- bind_rows(preds)
effs  <- bind_rows(effs)

# Attach the winner's saved estimate for the same repeat and row
main <- read_csv("results/stage2/predictions.csv.gz", show_col_types = FALSE) |>
  filter((situation == 1 & method == "station_years") | (situation == 2 & method == "avg_station")) |>
  select(repeat_id, situation, round, station_code, year, winner = estimate)
preds <- preds |> left_join(main, by = c("repeat_id", "situation", "round", "station_code", "year"))
stopifnot(nrow(preds) == N_REPEAT * (nrow(d) + sum(has_other_years(d))),
          !anyNA(preds$winner), !anyNA(preds$year_shift),
          nrow(count(preds, repeat_id, situation, station_code, year) |> filter(n > 1)) == 0)
write_csv(preds, file.path(OUT, "predictions.csv.gz"))
write_csv(effs, file.path(OUT, "year_effects.csv"))
write_csv(effs |> group_by(situation, year) |>
            summarise(mean_effect_vs_2022 = mean(effect_vs_2022), min = min(effect_vs_2022),
                      max = max(effect_vs_2022), n_rounds = n(), .groups = "drop") |>
            group_by(situation) |>
            mutate(mean_effect_centred = mean_effect_vs_2022 - mean(mean_effect_vs_2022)) |>
            ungroup(),
          file.path(OUT, "year_effects_summary.csv"))

# ---- Station bootstrap, as R/16 -------------------------------------------------------------
boot_weights <- function(stations, n_boot = N_BOOT, seed = BOOT_SEED) {
  set.seed(seed)
  W <- t(vapply(seq_len(n_boot), function(b)
    tabulate(match(sample(stations, replace = TRUE), stations), length(stations)), numeric(length(stations))))
  colnames(W) <- stations
  W
}
metric_draws <- function(p, W) {
  st <- colnames(W)
  sums <- p |> mutate(e = estimate - bg_no2) |> group_by(method, station_code) |>
    summarise(n = n(), s_e = sum(e), s_abs = sum(abs(e)), s_in5 = sum(abs(e) <= 5),
              s_x = sum(estimate), s_y = sum(bg_no2), s_xx = sum(estimate^2),
              s_yy = sum(bg_no2^2), s_xy = sum(estimate * bg_no2), .groups = "drop")
  out <- list()
  for (m in unique(sums$method)) {
    s <- sums |> filter(method == m)
    M <- as.matrix(s[match(st, s$station_code), c("n", "s_e", "s_abs", "s_in5", "s_x", "s_y",
                                                  "s_xx", "s_yy", "s_xy")])
    M[is.na(M)] <- 0
    calc <- function(Wm) {
      S <- Wm %*% M
      N <- S[, "n"]
      cor <- (S[, "s_xy"] - S[, "s_x"] * S[, "s_y"] / N) /
        sqrt((S[, "s_xx"] - S[, "s_x"]^2 / N) * (S[, "s_yy"] - S[, "s_y"]^2 / N))
      cbind(bias = S[, "s_e"] / N, mae = S[, "s_abs"] / N, within_5 = S[, "s_in5"] / N,
            correlation = if (m == "avg_station") NA_real_ else cor)   # D82
    }
    out[[m]] <- list(point = calc(matrix(1, 1, length(st))), boot = calc(W))
  }
  out
}
ci <- function(x) if (all(is.na(x))) c(NA_real_, NA_real_) else unname(quantile(x, c(0.025, 0.975), na.rm = TRUE))

score_subset <- function(p, sit, label) {
  long <- bind_rows(
    p |> transmute(station_code, year, bg_no2, method = WINNER[[as.character(sit)]], estimate = winner),
    p |> transmute(station_code, year, bg_no2, method = "year_shift", estimate = year_shift))
  W  <- boot_weights(sort(unique(p$station_code)))
  dr <- metric_draws(long, W)
  n_rows <- n_distinct(paste(p$station_code, p$year)); n_st <- n_distinct(p$station_code)
  sit_lab <- c(`1` = "1_other_years", `2` = "2_new_station")[[as.character(sit)]]
  w <- WINNER[[as.character(sit)]]
  sc <- bind_rows(lapply(names(dr), function(m) bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr[[m]]$boot[, k])
    tibble(situation = sit_lab, rows = label, method = m, metric = k,
           estimate = unname(dr[[m]]$point[1, k]), ci_low = v[1], ci_high = v[2],
           n_rows = n_rows, n_stations = n_st)
  }))))
  df <- bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr$year_shift$boot[, k] - dr[[w]]$boot[, k])
    tibble(situation = sit_lab, rows = label, comparison = paste("year_shift minus", w), metric = k,
           estimate = unname(dr$year_shift$point[1, k] - dr[[w]]$point[1, k]),
           ci_low = v[1], ci_high = v[2], n_rows = n_rows, n_stations = n_st)
  }))
  list(scores = sc, diff = df)
}

res <- list()
for (sit in 1:2) {
  p <- filter(preds, situation == sit)
  res[[length(res) + 1]] <- score_subset(p, sit, "all")
  for (y in YEARS) res[[length(res) + 1]] <- score_subset(filter(p, year == y), sit, paste0("year_", y))
}
scores <- bind_rows(lapply(res, `[[`, "scores"))
write_csv(scores, file.path(OUT, "scores.csv"))
write_csv(bind_rows(lapply(res, `[[`, "diff")), file.path(OUT, "difference.csv"))

# The winners' overall scores must equal the main run's (same rows, same bootstrap)
ref <- read_csv("results/stage2/scores.csv", show_col_types = FALSE) |>
  filter(variant == "main", rows == "all",
         (situation == "1_other_years" & method == "station_years") |
         (situation == "2_new_station" & method == "avg_station"))
chk <- scores |> filter(rows == "all", method != "year_shift") |>
  inner_join(ref, by = c("situation", "method", "metric"), suffix = c("", "_ref"))
stopifnot(nrow(chk) == 8,
          isTRUE(all.equal(chk$estimate, chk$estimate_ref)),
          isTRUE(all.equal(chk$ci_low, chk$ci_low_ref)),
          isTRUE(all.equal(chk$ci_high, chk$ci_high_ref)))
message("Wrote ", OUT, "/ (winner scores match results/stage2/scores.csv)")
