# 13_stage2_functions.R
# Shared definitions for Stage 2 (DECISIONS.md D55-D87). Sourced by R/14-R/16;
# running it alone only defines objects.
#
#   model_rows()       the 284 model rows (D37, D67) with the 8 candidates (D62)
#   simple_preds()     methods 1-5 (D56-D60) from a training set
#   fit_predict()      method 6: scale on training rows (D45), lmer REML (D61), predict,
#                      with an analytic prediction interval (D71)
#   station_groups()   random station groups (D74)
#   situation_rounds() test/train splits for situation 1 or 2 (D67, D74)
#   forward_path()     forward selection, one-SE rule (D66, D72, D73)
#   run_outer()        one outer round: select, predict all six methods, intervals (D71)

suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(lme4)
})

YEARS     <- 2022:2025
SEED      <- 20261214      # D74 (as D50)
BOOT_SEED <- 20261215      # D74 (as D51)
N_OUTER   <- 10
N_INNER   <- 5
N_REPEAT  <- 5
MAX_PRED  <- 3             # D66

# Methods in simplicity order, simplest first (D75)
METHODS <- c("avg_station", "station_years", "nearby_sites", "defra_map", "adjusted_map", "model")
METHOD_LABEL <- c(avg_station = "1 Average station", station_years = "2 Station's other years",
                  nearby_sites = "3 Nearby sites", defra_map = "4 Defra map",
                  adjusted_map = "5 Adjusted map", model = "6 Mixed-effects model")

# Model candidates (D62), in the order used for ties (D73)
CANDIDATES <- c("a_map", "b_nearby", "c_traffic", "d_road", "e_bus", "f_taxi", "g_sitedist", "h_footfall")

# Variants: main analysis, check (viii) 500 m buffers, check (ix) PCM map (D69)
VARIANTS <- c("main", "500m", "pcm")
variant_dir <- function(variant, dry_run = FALSE) {
  base <- if (dry_run) "results/stage2/dry_run" else "results/stage2"
  if (variant == "main") base else file.path(base, paste0("check_", variant))
}

# ---- Data ---------------------------------------------------------------------------
# Transforms have no fitted parameters, so they are applied here (D62); scaling is
# done inside each training set (D45). a_map and b_nearby are untransformed, so they
# double as the estimates of methods 3-5.
candidate_columns <- function(sy, variant = "main") {
  r <- if (variant == "500m") "500m" else "300m"
  sy |> mutate(
    a_map      = if (variant == "pcm") pcm_no2 else laqm_no2,
    b_nearby   = baseline_no2,
    c_traffic  = log1p(.data[[paste0("traffic_load_", r)]]),
    d_road     = log(nearest_major_road_m),
    e_bus      = log1p(.data[[paste0("n_bus_", r)]]),
    f_taxi     = log1p(.data[[paste0("n_taxi_", r)]]),
    g_sitedist = log(baseline_mean_dist_km),
    h_footfall = log(footfall_entries_exits))
}

read_station_year <- function(path = "data/processed/station_year.csv")
  read_csv(path, show_col_types = FALSE, guess_max = 1e4)

model_rows <- function(variant = "main", sy = read_station_year()) {
  m <- sy |>
    filter(bg_status == "usable", n_within_rules >= 2) |>          # D37
    candidate_columns(variant) |>
    select(station_code, year, bg_no2, bg_annualised, all_of(CANDIDATES)) |>
    arrange(station_code, year)
  stopifnot(nrow(m) == 284, n_distinct(m$station_code) == 101, !anyNA(m))
  m
}

# ---- Methods 1-5 (D56-D60) ---------------------------------------------------------------
simple_preds <- function(train, test, situation) {
  st_mean <- tapply(train$bg_no2, train$station_code, mean)
  tibble(
    avg_station   = rep(mean(train$bg_no2), nrow(test)),
    station_years = if (situation == 1) as.vector(st_mean[test$station_code]) else NA_real_,
    nearby_sites  = test$b_nearby,
    defra_map     = test$a_map,
    adjusted_map  = test$a_map * mean(train$bg_no2) / mean(train$a_map))
}

# ---- Method 6: the model (D61, D45, D71, D85) ---------------------------------------------
LMER_CTRL <- lmerControl(check.conv.singular = .makeCC("ignore", tol = 1e-4))
FIT_LOG <- new.env()                    # per process: fits and convergence warnings (D85)
reset_fit_log <- function() { FIT_LOG$fits <- 0L; FIT_LOG$warnings <- 0L }
reset_fit_log()

fit_model <- function(train, vars) {
  f <- paste("bg_no2 ~", if (length(vars)) paste(vars, collapse = " + ") else "1",
             "+ (1 | station_code)")
  FIT_LOG$fits <- FIT_LOG$fits + 1L
  withCallingHandlers(
    lmer(as.formula(f), data = train, REML = TRUE, control = LMER_CTRL),
    warning = function(w) {
      FIT_LOG$warnings <- FIT_LOG$warnings + 1L
      invokeRestart("muffleWarning")
    })
}

scale_with <- function(d, vars, centre, spread) {
  for (v in vars) d[[v]] <- (d[[v]] - centre[[v]]) / spread[[v]]
  d
}

# Predict test rows. Unseen stations get the population-level prediction (station
# effect 0); stations in training get their estimated intercept. With analytic = TRUE
# also the D71 analytic standard error of a new observation.
fit_predict <- function(train, test, vars, analytic = FALSE, return_fit = FALSE) {
  centre <- sapply(vars, function(v) mean(train[[v]]))
  spread <- sapply(vars, function(v) sd(train[[v]]))
  if (any(spread == 0)) stop("A candidate has no variation in the training rows: ",
                             paste(vars[spread == 0], collapse = ", "))
  fit <- fit_model(scale_with(train, vars, centre, spread), vars)
  test_s <- scale_with(test, vars, centre, spread)
  out <- list(pred = unname(predict(fit, newdata = test_s, allow.new.levels = TRUE)))
  if (analytic) {
    X <- cbind(`(Intercept)` = 1, as.matrix(test_s[, vars, drop = FALSE]))
    X <- X[, names(fixef(fit)), drop = FALSE]
    v_fix <- rowSums((X %*% as.matrix(vcov(fit))) * X)
    vc <- as.data.frame(VarCorr(fit))
    s2_station <- vc$vcov[vc$grp == "station_code"]
    s2_resid   <- sigma(fit)^2
    re <- ranef(fit, condVar = TRUE)$station_code
    pv <- setNames(attr(re, "postVar")[1, 1, ], rownames(re))
    v_station <- ifelse(test$station_code %in% names(pv), pv[test$station_code], s2_station)
    out$se <- unname(sqrt(v_fix + v_station + s2_resid))
  }
  if (return_fit) out$fit <- fit
  out
}

# ---- Station groups and rounds (D67, D74; as D50) ------------------------------------------
station_groups <- function(stations, n_groups, seed) {
  set.seed(seed)
  stations <- sort(unique(stations))
  setNames(sample(rep_len(seq_len(n_groups), length(stations))), stations)
}

# Rows of `d` at stations with at least one other row in `d`
has_other_years <- function(d) {
  n <- table(d$station_code)
  d$station_code %in% names(n)[n >= 2]
}

# Situation 2: hide every row of a group's stations.
# Situation 1: hide one year at a group's stations that have other years; their other
#              years stay in training.
situation_rounds <- function(d, groups, situation) {
  g <- groups[d$station_code]
  rounds <- list()
  other <- has_other_years(d)
  for (k in sort(unique(groups))) {
    if (situation == 2) {
      rounds[[length(rounds) + 1]] <- list(group = k, year = NA, test = which(g == k))
    } else {
      for (y in YEARS) {
        idx <- which(g == k & d$year == y & other)
        if (length(idx)) rounds[[length(rounds) + 1]] <- list(group = k, year = y, test = idx)
      }
    }
  }
  rounds
}

# ---- Forward selection with the one-SE rule (D66, D72, D73) -----------------------------------
# `rounds` split `d` (a training set). Returns the path, its inner MAEs, the one-SE
# choice, and the chosen model's inner errors (for D71 intervals).
forward_path <- function(d, rounds, candidates = CANDIDATES) {
  idx <- unlist(lapply(rounds, `[[`, "test"))
  y   <- d$bg_no2[idx]
  st  <- d$station_code[idx]
  cv_err <- function(vars)
    unlist(lapply(rounds, function(r) fit_predict(d[-r$test, ], d[r$test, ], vars)$pred)) - y

  cur  <- character(0)
  path <- list(cur)
  errs <- list(cv_err(cur))
  for (k in seq_len(MAX_PRED)) {
    avail <- setdiff(candidates, cur)
    if (!"b_nearby" %in% cur) avail <- setdiff(avail, "g_sitedist")   # (g) only after (b)
    if (!length(avail)) break
    e_k   <- lapply(avail, function(v) cv_err(c(cur, v)))
    mae_k <- vapply(e_k, function(e) mean(abs(e)), numeric(1))
    best  <- which.min(mae_k)                     # ties: first in candidate order
    cur   <- c(cur, avail[best])
    path[[k + 1]] <- cur
    errs[[k + 1]] <- e_k[[best]]
  }
  mae <- vapply(errs, function(e) mean(abs(e)), numeric(1))
  b   <- which.min(mae)
  st_abs <- tapply(abs(errs[[b]]), st, mean)
  se  <- sd(st_abs) / sqrt(length(st_abs))       # station-level SE (D72)
  chosen <- min(which(mae <= mae[b] + se))
  list(path = path, mae = mae, se = se, best = b, chosen = chosen,
       vars = path[[chosen]], errors = errs[[chosen]], inner_idx = idx)
}

# ---- One outer round ----------------------------------------------------------------------
run_outer <- function(d, test_idx, situation, inner_seed) {
  train <- d[-test_idx, ]
  test  <- d[test_idx, ]
  groups <- station_groups(train$station_code, N_INNER, inner_seed)
  rounds <- situation_rounds(train, groups, situation)
  fp <- forward_path(train, rounds)

  # Inner-loop errors of every method on the same inner rows, for D71 intervals
  inner_simple <- bind_rows(lapply(rounds, function(r)
    simple_preds(train[-r$test, ], train[r$test, ], situation)))
  y_inner <- train$bg_no2[fp$inner_idx]
  inner_err <- c(lapply(inner_simple, function(p) p - y_inner), list(model = fp$errors))
  q <- lapply(inner_err, function(e)
    if (all(is.na(e))) c(NA_real_, NA_real_) else unname(quantile(e, c(0.025, 0.975))))

  est <- simple_preds(train, test, situation)
  m <- fit_predict(train, test, fp$vars, analytic = TRUE, return_fit = TRUE)
  est$model <- m$pred

  preds <- bind_rows(lapply(METHODS, function(meth) tibble(
    station_code = test$station_code, year = test$year, bg_no2 = test$bg_no2,
    bg_annualised = test$bg_annualised,
    station_in_training = test$station_code %in% train$station_code,
    method = meth, estimate = est[[meth]],
    pi_low  = est[[meth]] - q[[meth]][2],
    pi_high = est[[meth]] - q[[meth]][1],
    pi_low_analytic  = if (meth == "model") m$pred - 1.96 * m$se else NA_real_,
    pi_high_analytic = if (meth == "model") m$pred + 1.96 * m$se else NA_real_)))
  if (situation == 2) preds <- filter(preds, method != "station_years")   # D57

  pad <- function(x, n) c(x, rep(NA, n - length(x)))
  added <- pad(vapply(seq_along(fp$path)[-1], function(k) tail(fp$path[[k]], 1), character(1)), MAX_PRED)
  mae <- pad(fp$mae, MAX_PRED + 1)
  selection <- tibble(
    step1 = added[1], step2 = added[2], step3 = added[3],
    inner_mae_0 = mae[1], inner_mae_1 = mae[2], inner_mae_2 = mae[3], inner_mae_3 = mae[4],
    best_size = fp$best - 1, se_best = fp$se, chosen_size = fp$chosen - 1,
    chosen = if (length(fp$vars)) paste(fp$vars, collapse = "+") else "none",
    singular = isSingular(m$fit),
    n_train = nrow(train), n_test = nrow(test))
  list(predictions = preds, selection = selection)
}
