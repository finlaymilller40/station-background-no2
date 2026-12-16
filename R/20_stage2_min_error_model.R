# 20_stage2_min_error_model.R
# Sensitivity check: the lowest-error model instead of the one-SE rule (DECISIONS.md D95),
# ADDED AFTER SEEING THE MAIN STAGE 2 RESULTS. Not part of the winner rule (D75); the
# winners, all Stage 2 outputs and the gap fill (D90) are unchanged.
#
# In every outer round of the main run (both situations, all 5 repeats) the inner forward
# selection is the one R/14 ran and saved in results/stage2/selections.csv: path step1-3,
# inner MAE of the 0-3 predictor models, best_size (lowest inner MAE) and chosen_size
# (one-SE rule). Here the lowest-inner-MAE model (best_size, at most 3 predictors) is fitted
# on the outer training rows (lmer REML, scaling on training rows, as fit_predict) and
# predicts the hidden rows. The rounds are rebuilt from the R/14 seeds, so the training and
# hidden rows are exactly the main run's.
#
# Checks (the script stops otherwise):
#   - refitting the saved one-SE choice reproduces the saved `model` predictions;
#   - the winners' and the one-SE model's scores reproduce results/stage2/scores.csv.
#
# Input : data/processed/station_year.csv, results/stage2/selections.csv,
#         results/stage2/predictions.csv.gz, results/stage2/scores.csv
# Output: results/stage2/min_error_model/
#   predictions.csv.gz      repeat x situation x hidden row: min_error, model (one-SE), winner
#   scores.csv              situation x method x metric, 95% station-bootstrap interval
#   difference.csv          min_error minus winner and min_error minus model, paired bootstrap
#   selection_frequency.csv situation x predictor: outer rounds whose lowest-error model has it
#   size_frequency.csv      situation x number of predictors in the lowest-error model

source("R/13_stage2_functions.R")
suppressPackageStartupMessages(library(parallel))

N_BOOT  <- 1000
METRICS <- c("bias", "mae", "within_5", "correlation")
WINNER  <- c(`1` = "station_years", `2` = "avg_station")
CORES   <- as.integer(Sys.getenv("STAGE2_CORES", max(1, detectCores() - 2)))
OUT     <- "results/stage2/min_error_model"
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

d   <- model_rows("main", read_station_year())
sel <- read_csv("results/stage2/selections.csv", show_col_types = FALSE)
path_vars <- function(s, k) if (k == 0) character(0) else unname(unlist(s[1, paste0("step", seq_len(k))]))

# ---- Outer rounds, rebuilt exactly as R/14 ------------------------------------------------
jobs <- list()
for (r in seq_len(N_REPEAT)) {
  groups <- station_groups(d$station_code, N_OUTER, SEED + r)
  for (sit in c(2, 1)) {
    rounds <- situation_rounds(d, groups, sit)
    for (i in seq_along(rounds))
      jobs[[length(jobs) + 1]] <- list(repeat_id = r, situation = sit, round = i,
                                       year = rounds[[i]]$year, test = rounds[[i]]$test)
  }
}
stopifnot(length(jobs) == nrow(sel))

run_job <- function(j) {
  s <- sel |> filter(repeat_id == j$repeat_id, situation == j$situation, round == j$round)
  stopifnot(nrow(s) == 1, isTRUE(s$hidden_year == j$year) || (is.na(s$hidden_year) && is.na(j$year)))
  train <- d[-j$test, ]; test <- d[j$test, ]
  v_min <- path_vars(s, s$best_size)
  v_ose <- path_vars(s, s$chosen_size)
  tibble(repeat_id = j$repeat_id, situation = j$situation, round = j$round,
         hidden_year = j$year, station_code = test$station_code, year = test$year,
         bg_no2 = test$bg_no2, bg_annualised = test$bg_annualised,
         min_error_vars = if (length(v_min)) paste(v_min, collapse = "+") else "none",
         min_error = fit_predict(train, test, v_min)$pred,
         model_refit = fit_predict(train, test, v_ose)$pred)
}
preds <- bind_rows(mclapply(jobs, run_job, mc.cores = CORES, mc.preschedule = FALSE))

main <- read_csv("results/stage2/predictions.csv.gz", show_col_types = FALSE) |>
  filter(method == "model" |
         (situation == 1 & method == "station_years") | (situation == 2 & method == "avg_station")) |>
  mutate(method = if_else(method == "model", "model", "winner")) |>
  select(repeat_id, situation, round, station_code, year, method, estimate) |>
  tidyr::pivot_wider(names_from = method, values_from = estimate)
preds <- preds |> left_join(main, by = c("repeat_id", "situation", "round", "station_code", "year"))
stopifnot(nrow(preds) == N_REPEAT * (nrow(d) + sum(has_other_years(d))),
          !anyNA(preds$winner), !anyNA(preds$model), !anyNA(preds$min_error),
          max(abs(preds$model_refit - preds$model)) < 1e-6)
preds <- select(preds, -model_refit)
write_csv(preds, file.path(OUT, "predictions.csv.gz"))

# ---- How often each predictor is in the lowest-error model --------------------------------
sel_lab <- sel |> mutate(situation = c(`1` = "1_other_years", `2` = "2_new_station")[as.character(situation)])
min_vars <- lapply(seq_len(nrow(sel)), function(i) path_vars(sel[i, ], sel$best_size[i]))
write_csv(bind_rows(lapply(unique(sel_lab$situation), function(sl) {
  k <- which(sel_lab$situation == sl)
  tibble(situation = sl, predictor = CANDIDATES,
         n_rounds = vapply(CANDIDATES, function(v) sum(vapply(min_vars[k], function(x) v %in% x, logical(1))), integer(1)),
         n_outer_rounds = length(k)) |> mutate(share = n_rounds / n_outer_rounds)
})), file.path(OUT, "selection_frequency.csv"))
write_csv(sel_lab |> count(situation, size = best_size, name = "n_rounds") |>
            group_by(situation) |> mutate(share = n_rounds / sum(n_rounds)) |> ungroup(),
          file.path(OUT, "size_frequency.csv"))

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

res <- lapply(1:2, function(sit) {
  p <- filter(preds, situation == sit)
  w <- WINNER[[as.character(sit)]]
  sit_lab <- c(`1` = "1_other_years", `2` = "2_new_station")[[as.character(sit)]]
  long <- bind_rows(
    p |> transmute(station_code, year, bg_no2, method = w, estimate = winner),
    p |> transmute(station_code, year, bg_no2, method = "model", estimate = model),
    p |> transmute(station_code, year, bg_no2, method = "min_error", estimate = min_error))
  W  <- boot_weights(sort(unique(p$station_code)))
  dr <- metric_draws(long, W)
  n_rows <- n_distinct(paste(p$station_code, p$year)); n_st <- n_distinct(p$station_code)
  sc <- bind_rows(lapply(names(dr), function(m) bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr[[m]]$boot[, k])
    tibble(situation = sit_lab, method = m, metric = k, estimate = unname(dr[[m]]$point[1, k]),
           ci_low = v[1], ci_high = v[2], n_rows = n_rows, n_stations = n_st)
  }))))
  df <- bind_rows(lapply(c(w, "model"), function(b) bind_rows(lapply(METRICS, function(k) {
    v <- ci(dr$min_error$boot[, k] - dr[[b]]$boot[, k])
    tibble(situation = sit_lab, comparison = paste("min_error minus", b), metric = k,
           estimate = unname(dr$min_error$point[1, k] - dr[[b]]$point[1, k]),
           ci_low = v[1], ci_high = v[2], n_rows = n_rows, n_stations = n_st)
  }))))
  list(scores = sc, diff = df)
})
scores <- bind_rows(lapply(res, `[[`, "scores"))
write_csv(scores, file.path(OUT, "scores.csv"))
write_csv(bind_rows(lapply(res, `[[`, "diff")), file.path(OUT, "difference.csv"))

# Winners' and one-SE model's scores must equal the main run's
ref <- read_csv("results/stage2/scores.csv", show_col_types = FALSE) |>
  filter(variant == "main", rows == "all")
chk <- scores |> filter(method != "min_error") |>
  inner_join(ref, by = c("situation", "method", "metric"), suffix = c("", "_ref"))
stopifnot(nrow(chk) == 16,
          isTRUE(all.equal(chk$estimate, chk$estimate_ref)),
          isTRUE(all.equal(chk$ci_low, chk$ci_low_ref)),
          isTRUE(all.equal(chk$ci_high, chk$ci_high_ref)))
message("Wrote ", OUT, "/ (winner and one-SE model scores match results/stage2/scores.csv)")
