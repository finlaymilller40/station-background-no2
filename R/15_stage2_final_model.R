# 15_stage2_final_model.R
# Stage 2 final model and the checks that need refitting (DECISIONS.md D75, D76, D79, D69 x).
#
#   Final model (D75): for each situation, forward selection with the one-SE rule on all
#     284 rows (inner loop of 5 station groups, seed SEED), then fitted to all rows.
#     Also the final model chosen without (b) and (g), for rows with too few nearby
#     sites (D76).
#   Drop-one importance (D79, check i): the final model's predictors fixed; outer
#     cross-validated MAE on the same outer splits as R/14 (all repeats), with all
#     predictors and with each one left out in turn.
#   Few nearby sites (D76): the 12 usable rows with fewer than 2 qualifying sites,
#     estimated by methods 1, 2, 4, 5 and the final model from all 284 rows.
#   Riley minimum sample size (check x) via pmsampsize, for 3 and 8 parameters.
#
# Input : data/processed/station_year.csv; results/stage2/predictions.csv.gz (R/14, for
#         the cross-validated R-squared used in check x)
# Output: results/stage2/  final_model_path.csv, final_model_coefficients.csv,
#         drop_one_predictions.csv.gz, few_sites_check.csv, riley_sample_size.csv
# STAGE2_DRY_RUN=true: 1 repeat, results/stage2/dry_run/.

source("R/13_stage2_functions.R")
suppressPackageStartupMessages({
  library(parallel)
  library(tidyr)
})

DRY_RUN <- tolower(Sys.getenv("STAGE2_DRY_RUN")) == "true"
REPEATS <- if (DRY_RUN) 1 else N_REPEAT
CORES   <- as.integer(Sys.getenv("STAGE2_CORES", max(1, detectCores() - 2)))
OUT     <- variant_dir("main", DRY_RUN)
dir.create(OUT, recursive = TRUE, showWarnings = FALSE)

sy <- read_station_year()
d  <- model_rows("main", sy)
NO_NEARBY <- setdiff(CANDIDATES, c("b_nearby", "g_sitedist"))

# ---- Final model per situation (D75), and without nearby sites (D76) -------------------------
final <- list()
path_rows <- list()
coef_rows <- list()
for (sit in c(1, 2)) {
  groups <- station_groups(d$station_code, N_INNER, SEED)
  rounds <- situation_rounds(d, groups, sit)
  for (set in c("all_candidates", "without_b_g")) {
    fp <- forward_path(d, rounds, if (set == "all_candidates") CANDIDATES else NO_NEARBY)
    final[[paste(sit, set)]] <- fp$vars
    path_rows[[length(path_rows) + 1]] <- tibble(
      situation = sit, candidates = set, size = seq_along(fp$mae) - 1,
      predictors = vapply(fp$path, function(v) if (length(v)) paste(v, collapse = "+") else "none", ""),
      inner_mae = fp$mae, best = size == fp$best - 1, se_best = fp$se,
      chosen = size == fp$chosen - 1)
    m <- fit_predict(d, d[1, ], fp$vars, return_fit = TRUE)$fit
    cf <- summary(m)$coefficients
    vc <- as.data.frame(VarCorr(m))
    coef_rows[[length(coef_rows) + 1]] <- bind_rows(
      tibble(term = rownames(cf), estimate = cf[, "Estimate"], std_error = cf[, "Std. Error"],
             centre = c(NA, vapply(fp$vars, function(v) mean(d[[v]]), numeric(1))),
             scale  = c(NA, vapply(fp$vars, function(v) sd(d[[v]]), numeric(1)))),
      tibble(term = c("sd_station_intercept", "sd_residual"),
             estimate = c(vc$sdcor[vc$grp == "station_code"], sigma(m)))) |>
      mutate(situation = sit, candidates = set, singular = isSingular(m), .before = 1)
  }
}
write_csv(bind_rows(path_rows), file.path(OUT, "final_model_path.csv"))
write_csv(bind_rows(coef_rows), file.path(OUT, "final_model_coefficients.csv"))
message("Final models: ", paste(names(final), sapply(final, function(v)
  if (length(v)) paste(v, collapse = "+") else "none"), sep = " = ", collapse = "; "))

# ---- Drop-one importance (D79) ----------------------------------------------------------------
jobs <- list()
for (r in seq_len(REPEATS)) {
  groups <- station_groups(d$station_code, N_OUTER, SEED + r)
  for (sit in c(2, 1)) {
    vars <- final[[paste(sit, "all_candidates")]]
    sets <- list(all = vars)          # a model with no predictors has nothing to drop
    for (v in vars) sets[[paste0("without_", v)]] <- setdiff(vars, v)
    rounds <- situation_rounds(d, groups, sit)
    for (i in seq_along(rounds))
      jobs[[length(jobs) + 1]] <- list(repeat_id = r, situation = sit, round = i,
                                       test = rounds[[i]]$test, sets = sets)
  }
}
drop_pred <- bind_rows(mclapply(jobs, function(j) {
  train <- d[-j$test, ]
  test  <- d[j$test, ]
  bind_rows(lapply(names(j$sets), function(s) tibble(
    repeat_id = j$repeat_id, situation = j$situation, round = j$round,
    station_code = test$station_code, year = test$year, bg_no2 = test$bg_no2,
    model_set = s, estimate = fit_predict(train, test, j$sets[[s]])$pred)))
}, mc.cores = CORES))
write_csv(drop_pred, file.path(OUT, "drop_one_predictions.csv.gz"))

# ---- Rows with fewer than 2 qualifying nearby sites (D76) -------------------------------------------
few <- sy |>
  filter(bg_status == "usable", n_within_rules < 2) |>
  candidate_columns("main") |>
  select(station_code, year, bg_no2, bg_annualised, all_of(CANDIDATES))
stopifnot(nrow(few) == 12)
few_out <- bind_rows(lapply(seq_len(nrow(few)), function(i) {
  row <- few[i, ]
  sit <- if (row$station_code %in% d$station_code) 1 else 2
  est <- simple_preds(d, row, sit)
  vars <- final[[paste(sit, "all_candidates")]]
  set  <- "all_candidates"
  if (any(c("b_nearby", "g_sitedist") %in% vars)) {
    vars <- final[[paste(sit, "without_b_g")]]
    set  <- "without_b_g"
  }
  est$model <- fit_predict(d, row, vars)$pred
  tibble(station_code = row$station_code, year = row$year, bg_no2 = row$bg_no2,
         situation = sit, model_candidates = set,
         model_predictors = if (length(vars)) paste(vars, collapse = "+") else "none",
         method = names(est), estimate = unlist(est)) |>
    filter(!(method == "nearby_sites"), !is.na(estimate))
})) |> mutate(error = estimate - bg_no2)
write_csv(few_out, file.path(OUT, "few_sites_check.csv"))

# ---- Riley minimum sample size (check x) ------------------------------------------------------------
# Continuous outcome: anticipated R-squared, number of candidate parameters, mean and SD
# of the outcome. R-squared: a grid of values, plus the model's cross-validated
# R-squared in each situation where positive (1 - SSE / SST on the hidden rows).
pr <- read_csv(file.path(OUT, "predictions.csv.gz"), show_col_types = FALSE) |> filter(method == "model")
cv_r2 <- pr |> group_by(situation) |>
  summarise(r2 = 1 - sum((estimate - bg_no2)^2) / sum((bg_no2 - mean(bg_no2))^2), .groups = "drop")
r2_set <- bind_rows(tibble(r2_source = "assumed", r2 = c(0.1, 0.2, 0.3, 0.5)),
                    cv_r2 |> transmute(r2_source = paste0("cv_situation_", situation), r2))
riley <- bind_rows(lapply(seq_len(nrow(r2_set)), function(i) bind_rows(lapply(c(3, 8), function(p) {
  r2 <- r2_set$r2[i]
  base <- tibble(r2_source = r2_set$r2_source[i], r2 = r2, parameters = p,
                 outcome_mean = mean(d$bg_no2), outcome_sd = sd(d$bg_no2),
                 n_rows = nrow(d), n_stations = n_distinct(d$station_code))
  if (r2 <= 0.01) return(mutate(base, min_sample_size = NA_real_, note = "R-squared too small to compute"))
  x <- suppressMessages(pmsampsize::pmsampsize(type = "c", rsquared = r2, parameters = p,
                                               intercept = mean(d$bg_no2), sd = sd(d$bg_no2)))
  rt <- x$results_table
  # Criteria 1-2 guard against overfitting (shrinkage, optimism); 3-4 against an
  # imprecise residual SD and mean (pmsampsize, continuous outcomes)
  mutate(base, n_criterion_1 = rt[1, "Samp_size"], n_criterion_2 = rt[2, "Samp_size"],
         n_criterion_3 = rt[3, "Samp_size"], n_criterion_4 = rt[4, "Samp_size"],
         min_sample_size = x$sample_size, shrinkage = x$final_shrinkage, note = "")
}))))
write_csv(riley, file.path(OUT, "riley_sample_size.csv"))
message("Wrote final model, drop-one, few-sites and Riley outputs to ", OUT, "/")
