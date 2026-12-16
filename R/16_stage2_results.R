# 16_stage2_results.R
# Stage 2 scores, winner and checks (DECISIONS.md D67-D69, D71, D75, D79-D83).
#
# All methods are scored on exactly the same hidden rows. Errors are estimate minus
# tube. Predictions from the 5 repeats are pooled (each row counts once per repeat);
# 95% intervals come from 1,000 bootstrap resamples of stations (percentile), and
# differences between methods are paired: the same resampled stations (D68, D82).
#
# Input : results/stage2/ predictions.csv.gz, selections.csv, drop_one_predictions.csv.gz,
#         final_model_path.csv (R/14, R/15); check_500m/ and check_pcm/ predictions (R/14);
#         data/processed/station_year.csv, stations.csv, aqmn_tubes.csv
# Output: results/stage2/
#   scores.csv               situation x variant x rows subset x method x metric
#   differences.csv          each method minus the model, and every pair used by the winner rule
#   winner.csv               winner rule (D75) per situation, with the winner's scores
#   scores_by_repeat.csv     MAE and bias in each repeat
#   pi_coverage.csv          check iii
#   selection_frequency.csv  check ii
#   drop_one.csv             check i
#   rail_contribution.csv    check iv
#   station_errors.csv       check v, per station
#   leakage_check.csv        check v / D83: station error vs in-station NO2
# STAGE2_DRY_RUN=true: results/stage2/dry_run/, 200 bootstrap resamples.

source("R/13_stage2_functions.R")
suppressPackageStartupMessages(library(tidyr))

DRY_RUN <- tolower(Sys.getenv("STAGE2_DRY_RUN")) == "true"
DIR     <- variant_dir("main", DRY_RUN)
N_BOOT  <- if (DRY_RUN) 200 else 1000
METRICS <- c("bias", "mae", "within_5", "correlation")
SIT_LABEL <- c(`1` = "1_other_years", `2` = "2_new_station")

sy <- read_station_year()
stations <- read_csv("data/processed/stations.csv", show_col_types = FALSE)
station_group <- stations |>
  transmute(station_code, history = case_when(
    aqmn_years == "2022"                ~ "2022_only",
    aqmn_years == "2022;2023;2024;2025" ~ "long_running",
    TRUE                                ~ "other"))

read_pred <- function(dir) read_csv(file.path(dir, "predictions.csv.gz"), show_col_types = FALSE) |>
  left_join(station_group, by = "station_code") |>
  mutate(error = estimate - bg_no2)
pred <- read_pred(DIR)

# ---- Bootstrap engine ---------------------------------------------------------------------
# Per station x method sums, so every resample is a matrix product.
boot_weights <- function(stations, n_boot = N_BOOT, seed = BOOT_SEED) {
  set.seed(seed)
  W <- t(vapply(seq_len(n_boot), function(b)
    tabulate(match(sample(stations, replace = TRUE), stations), length(stations)), numeric(length(stations))))
  colnames(W) <- stations
  W
}

# p: rows with station_code, method, estimate, bg_no2. Returns point and bootstrap
# values of each metric for each method (list of matrices: rows = resample).
metric_draws <- function(p, W) {
  st <- colnames(W)
  sums <- p |> mutate(e = estimate - bg_no2) |>
    group_by(method, station_code) |>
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

score_table <- function(p, draws) bind_rows(lapply(names(draws), function(m) bind_rows(lapply(METRICS, function(k) {
  b <- ci(draws[[m]]$boot[, k])
  tibble(method = m, metric = k, estimate = unname(draws[[m]]$point[1, k]), ci_low = b[1], ci_high = b[2])
})))) |> mutate(n_rows = n_distinct(paste(p$station_code, p$year)), n_stations = n_distinct(p$station_code))

diff_table <- function(draws, pairs) bind_rows(lapply(seq_len(nrow(pairs)), function(i) {
  a <- pairs$a[i]; b <- pairs$b[i]
  bind_rows(lapply(METRICS, function(k) {
    dd <- draws[[a]]$boot[, k] - draws[[b]]$boot[, k]
    v <- ci(dd)
    tibble(comparison = paste(a, "minus", b), method = a, versus = b, metric = k,
           estimate = unname(draws[[a]]$point[1, k] - draws[[b]]$point[1, k]), ci_low = v[1], ci_high = v[2])
  }))
}))

# ---- Scores, differences, winner (D68, D75) ---------------------------------------------------
subsets <- list(all = function(p) p,
                full_year = function(p) filter(p, !bg_annualised),            # check vii
                annualised = function(p) filter(p, bg_annualised),
                `2022_only` = function(p) filter(p, history == "2022_only"),  # check vi
                long_running = function(p) filter(p, history == "long_running"),
                other_history = function(p) filter(p, history == "other"))

scores <- list(); diffs <- list(); winners <- list()
for (sit in c(1, 2)) {
  for (sub in names(subsets)) {
    p <- subsets[[sub]](filter(pred, situation == sit))
    if (n_distinct(p$station_code) < 2) next
    W <- boot_weights(sort(unique(p$station_code)))
    dr <- metric_draws(p, W)
    meths <- intersect(METHODS, names(dr))
    scores[[length(scores) + 1]] <- score_table(p, dr) |>
      mutate(situation = SIT_LABEL[as.character(sit)], variant = "main", rows = sub, .before = 1)
    pairs <- expand.grid(a = meths, b = meths, stringsAsFactors = FALSE) |> filter(a != b)
    if (sub != "all") pairs <- filter(pairs, b == "model")
    diffs[[length(diffs) + 1]] <- diff_table(dr, pairs) |>
      mutate(situation = SIT_LABEL[as.character(sit)], variant = "main", rows = sub, .before = 1)

    if (sub == "all") {
      # D75: B = lowest MAE; winner = simplest S at or before B whose MAE(B) - MAE(S)
      # interval is not entirely below zero.
      mae_all <- setNames(vapply(meths, function(m) unname(dr[[m]]$point[1, "mae"]), numeric(1)), meths)
      B <- names(which.min(mae_all))
      rule <- bind_rows(lapply(meths[seq_len(match(B, meths))], function(S) {
        v <- if (S == B) c(0, 0) else ci(dr[[B]]$boot[, "mae"] - dr[[S]]$boot[, "mae"])
        tibble(candidate = S, mae = mae_all[[S]],
               mae_B_minus_S = mae_all[[B]] - mae_all[[S]], ci_low = v[1], ci_high = v[2],
               B_clearly_better = S != B && v[2] < 0)
      }))
      W_name <- rule$candidate[which(!rule$B_clearly_better)[1]]
      ws <- score_table(p, dr) |> filter(method == W_name) |>
        select(metric, estimate, ci_low, ci_high) |>
        pivot_wider(names_from = metric, values_from = c(estimate, ci_low, ci_high), names_glue = "{metric}_{.value}")
      winners[[length(winners) + 1]] <- rule |>
        mutate(situation = SIT_LABEL[as.character(sit)], lowest_mae_method = B,
               winner = W_name, is_winner = candidate == W_name, .before = 1) |>
        cross_join(ws)
    }
  }
}

# Variants (checks viii and ix): their methods, plus the main model on the same rows
for (v in setdiff(VARIANTS, "main")) {
  vdir <- variant_dir(v, DRY_RUN)
  if (!file.exists(file.path(vdir, "predictions.csv.gz"))) { message("No results for variant ", v); next }
  pv <- read_pred(vdir)
  main_model <- pred |> filter(method == "model") |> mutate(method = "model_main")
  for (sit in c(1, 2)) {
    p <- bind_rows(filter(pv, situation == sit), filter(main_model, situation == sit))
    W <- boot_weights(sort(unique(p$station_code)))
    dr <- metric_draws(p, W)
    scores[[length(scores) + 1]] <- score_table(p, dr) |>
      mutate(situation = SIT_LABEL[as.character(sit)], variant = v, rows = "all", .before = 1)
    pairs <- tibble(a = c(setdiff(intersect(METHODS, names(dr)), "model"), "model"),
                    b = c(rep("model", length(setdiff(intersect(METHODS, names(dr)), "model"))), "model_main"))
    diffs[[length(diffs) + 1]] <- diff_table(dr, pairs) |>
      mutate(situation = SIT_LABEL[as.character(sit)], variant = v, rows = "all", .before = 1)
  }
}
write_csv(bind_rows(scores), file.path(DIR, "scores.csv"))
write_csv(bind_rows(diffs), file.path(DIR, "differences.csv"))
write_csv(bind_rows(winners), file.path(DIR, "winner.csv"))

# ---- Scores by repeat --------------------------------------------------------------------------
write_csv(pred |> group_by(situation = SIT_LABEL[as.character(situation)], repeat_id, method) |>
            summarise(n_rows = n(), bias = mean(error), mae = mean(abs(error)),
                      within_5 = mean(abs(error) <= 5), .groups = "drop"),
          file.path(DIR, "scores_by_repeat.csv"))

# ---- Check iii: prediction interval coverage (D71) --------------------------------------------------
cov_long <- bind_rows(
  pred |> transmute(situation, station_code, method, type = "empirical",
                    inside = bg_no2 >= pi_low & bg_no2 <= pi_high, width = pi_high - pi_low),
  pred |> filter(method == "model") |>
    transmute(situation, station_code, method, type = "analytic",
              inside = bg_no2 >= pi_low_analytic & bg_no2 <= pi_high_analytic,
              width = pi_high_analytic - pi_low_analytic))
pi_cov <- cov_long |> group_by(situation, method, type) |> group_modify(function(g, k) {
  st <- sort(unique(g$station_code))
  W <- boot_weights(st)
  s <- g |> group_by(station_code) |> summarise(n = n(), inside = sum(inside), .groups = "drop")
  s <- s[match(st, s$station_code), ]
  b <- (W %*% s$inside) / (W %*% s$n)
  v <- ci(b)
  tibble(n_rows = nrow(g), coverage = mean(g$inside), ci_low = v[1], ci_high = v[2],
         mean_width = mean(g$width))
}) |> ungroup() |> mutate(situation = SIT_LABEL[as.character(situation)])
write_csv(pi_cov, file.path(DIR, "pi_coverage.csv"))

# ---- Check ii: how often each candidate is picked, and at which step ------------------------------
sel <- read_csv(file.path(DIR, "selections.csv"), show_col_types = FALSE)
sel_long <- sel |> select(situation, repeat_id, round, chosen, chosen_size, step1, step2, step3) |>
  pivot_longer(c(step1, step2, step3), names_to = "step", values_to = "candidate") |>
  filter(!is.na(candidate)) |>
  mutate(step = as.integer(sub("step", "", step)),
         in_chosen = step <= chosen_size)
n_rounds <- sel |> count(situation, name = "n_rounds")
sel_freq <- bind_rows(
  sel_long |> count(situation, candidate, step, name = "n_on_path"),
  sel_long |> filter(in_chosen) |> count(situation, candidate, name = "n_in_chosen") |> mutate(step = NA)) |>
  left_join(n_rounds, by = "situation") |>
  mutate(level = if_else(is.na(step), "chosen_model", "path_step")) |>
  bind_rows(sel |> count(situation, chosen_size, name = "n") |> left_join(n_rounds, by = "situation") |>
              transmute(situation, candidate = paste0("size_", chosen_size), n_in_chosen = n,
                        n_rounds, level = "chosen_size")) |>
  mutate(situation = SIT_LABEL[as.character(situation)],
         share = coalesce(n_on_path, n_in_chosen) / n_rounds) |>
  arrange(situation, level, step, desc(share))
write_csv(sel_freq, file.path(DIR, "selection_frequency.csv"))

# ---- Check i: drop-one importance (D79) -------------------------------------------------------------
dp <- read_csv(file.path(DIR, "drop_one_predictions.csv.gz"), show_col_types = FALSE)
drop_rows <- list()
for (sit in unique(dp$situation)) {
  p <- dp |> filter(situation == sit) |> rename(method = model_set)
  W <- boot_weights(sort(unique(p$station_code)))
  dr <- metric_draws(p, W)
  sets <- setdiff(names(dr), "all")
  drop_rows[[length(drop_rows) + 1]] <- score_table(p, dr) |> filter(metric == "mae") |>
    left_join(if (length(sets)) diff_table(dr, tibble(a = sets, b = "all")) |> filter(metric == "mae") |>
                select(method, mae_rise = estimate, rise_ci_low = ci_low, rise_ci_high = ci_high)
              else tibble(method = character(), mae_rise = numeric(), rise_ci_low = numeric(), rise_ci_high = numeric()),
              by = "method") |>
    mutate(situation = SIT_LABEL[as.character(sit)], .before = 1)
}
write_csv(bind_rows(drop_rows), file.path(DIR, "drop_one.csv"))

# ---- Check iv: rail contributions (D80) -------------------------------------------------------------
tubes <- read_csv("data/processed/aqmn_tubes.csv",
  col_types = cols(flags_raw_mean = "c", flags_raw_rail = "c", station_manager = "c",
                   correction_note = "c", .default = col_guess()))
instation <- tubes |>                                       # D31 rule, as R/12
  filter(rail_contribution_status == "reported",
         !grepl("taxi|roadside|bus stop", location_description, ignore.case = TRUE),
         !(flag_lowcapture_not_annualised %in% TRUE)) |>
  select(station_code, year, tube_id, rail_contribution)
rail <- pred |>
  inner_join(instation, by = c("station_code", "year"), relationship = "many-to-many") |>
  mutate(change = -error,                                  # new rail contribution - published
         new_rc = rail_contribution + change)
rail_sum <- rail |> group_by(situation = SIT_LABEL[as.character(situation)], method) |>
  summarise(n_tube_estimates = n(), n_tubes = n_distinct(paste(tube_id, year)),
            n_station_years = n_distinct(paste(station_code, year)),
            mean_abs_change_ugm3 = mean(abs(change)), median_abs_change_ugm3 = median(abs(change)),
            p90_abs_change_ugm3 = unname(quantile(abs(change), 0.9)),
            median_abs_published_rc_ugm3 = median(abs(rail_contribution)),
            .groups = "drop")
# Shares and sign changes only where the published rail contribution is not zero
rail_share <- rail |> filter(rail_contribution != 0) |>
  group_by(situation = SIT_LABEL[as.character(situation)], method) |>
  summarise(median_change_share_of_rc = median(abs(change) / abs(rail_contribution)),
            share_sign_changes = mean(sign(new_rc) != sign(rail_contribution)), .groups = "drop")
rail_sum <- left_join(rail_sum, rail_share, by = c("situation", "method"))
write_csv(rail_sum, file.path(DIR, "rail_contribution.csv"))

# ---- Check v: where it fails, and rail leakage (D83) -------------------------------------------------
inst <- sy |> group_by(station_code) |>
  summarise(instation_no2_mean = mean(instation_no2_mean, na.rm = TRUE),
            footfall = mean(footfall_entries_exits), .groups = "drop")
st_err <- pred |> group_by(situation = SIT_LABEL[as.character(situation)], station_code, history, method) |>
  summarise(n = n(), mean_error = mean(error), mae = mean(abs(error)),
            mean_tube = mean(bg_no2), .groups = "drop") |>
  left_join(stations |> select(station_code, station_name), by = "station_code") |>
  left_join(inst, by = "station_code") |>
  group_by(situation, method) |> mutate(rank_mae = rank(-mae, ties.method = "first")) |> ungroup() |>
  arrange(situation, method, rank_mae)
write_csv(st_err, file.path(DIR, "station_errors.csv"))
leak <- st_err |> filter(!is.na(instation_no2_mean)) |> group_by(situation, method) |>
  summarise(n_stations = n(),
            pearson = cor(mean_error, instation_no2_mean),
            spearman = cor(mean_error, instation_no2_mean, method = "spearman"),
            pearson_tube = cor(mean_tube, instation_no2_mean), .groups = "drop")
write_csv(leak, file.path(DIR, "leakage_check.csv"))

message("Wrote Stage 2 results to ", DIR, "/")
