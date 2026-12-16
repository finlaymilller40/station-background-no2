# 14_stage2_testing.R
# Stage 2 nested, station-grouped testing of six methods (DECISIONS.md D55-D87).
#
# For each variant (main; check viii: 500 m buffers; check ix: PCM map), each of 5
# repeats (random station groupings) and each situation:
#   Situation 2 (new station): 10 outer station groups; each group's stations hidden in turn.
#   Situation 1 (station with other years): 10 outer station groups x 4 years; one year
#     hidden at that group's stations that have other years, which stay in training.
# In every outer round, forward selection with the one-SE rule chooses the model's
# predictors in an inner loop of 5 station groups on the training rows only, copying
# the situation (D66, D72-D74). All six methods then predict the hidden rows (D56-D61),
# each with an empirical 95% prediction interval from its inner-loop errors, and the
# model also with an analytic one (D71).
#
# Input : data/processed/station_year.csv
# Output, per variant (results/stage2/, results/stage2/check_500m/, check_pcm/):
#   predictions.csv.gz  one row per repeat x situation x hidden row x method
#   selections.csv      one row per outer round: forward path, inner MAEs, choice
#   run_info.csv        seeds, settings, cores, runtime, versions, fits, warnings
#
# Environment:
#   STAGE2_DRY_RUN=true    1 repeat, main variant only, output to results/stage2/dry_run/
#   STAGE2_VARIANTS=a,b    variants to run (default: main,500m,pcm)
#   STAGE2_CORES=n         worker processes (default: cores - 2)
#   STAGE2_OUT=dir         write to dir/<variant layout> instead (reproducibility check)

source("R/13_stage2_functions.R")
suppressPackageStartupMessages(library(parallel))

DRY_RUN  <- tolower(Sys.getenv("STAGE2_DRY_RUN")) == "true"
REPEATS  <- if (DRY_RUN) 1 else N_REPEAT
RUN_VARS <- strsplit(Sys.getenv("STAGE2_VARIANTS", if (DRY_RUN) "main" else paste(VARIANTS, collapse = ",")), ",")[[1]]
stopifnot(all(RUN_VARS %in% VARIANTS))
CORES    <- as.integer(Sys.getenv("STAGE2_CORES", max(1, detectCores() - 2)))
OUT_ROOT <- Sys.getenv("STAGE2_OUT")

sy <- read_station_year()

for (variant in RUN_VARS) {
  out <- variant_dir(variant, DRY_RUN)
  if (nzchar(OUT_ROOT)) out <- file.path(OUT_ROOT, sub("^results/stage2/?", "", out))
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  d <- model_rows(variant, sy)

  # Seeds (D74): outer grouping for repeat r uses SEED + r; the inner grouping of an
  # outer round uses SEED + 1000 r + 100 x situation + round number. Fixed before any
  # work is shared out, so results do not depend on the number of cores.
  jobs <- list()
  for (r in seq_len(REPEATS)) {
    groups <- station_groups(d$station_code, N_OUTER, SEED + r)
    for (sit in c(2, 1)) {
      rounds <- situation_rounds(d, groups, sit)
      for (i in seq_along(rounds))
        jobs[[length(jobs) + 1]] <- c(rounds[[i]],
          list(repeat_id = r, situation = sit, round = i,
               outer_seed = SEED + r, inner_seed = SEED + 1000 * r + 100 * sit + i))
    }
  }
  for (i in seq_along(jobs)) jobs[[i]]$job <- i
  message(sprintf("Variant %s%s: %d repeats, %d outer rounds, %d cores", variant,
                  if (DRY_RUN) " (dry run)" else "", REPEATS, length(jobs), CORES))

  run_job <- function(j) {
    reset_fit_log()
    res <- run_outer(d, j$test, j$situation, j$inner_seed)
    key <- tibble(repeat_id = j$repeat_id, situation = j$situation, round = j$round,
                  outer_group = j$group, hidden_year = j$year)
    message(sprintf("%s  %s: repeat %d, situation %d, round %d done (job %d of %d)",
                    format(Sys.time(), "%H:%M:%S"), variant, j$repeat_id, j$situation,
                    j$round, j$job, length(jobs)))
    list(predictions = bind_cols(key, res$predictions),
         selection = bind_cols(key, tibble(outer_seed = j$outer_seed, inner_seed = j$inner_seed),
                               res$selection,
                               tibble(n_fits = FIT_LOG$fits, n_conv_warnings = FIT_LOG$warnings)))
  }

  t0 <- Sys.time()
  res <- mclapply(jobs, run_job, mc.cores = CORES, mc.preschedule = FALSE)
  failed <- vapply(res, inherits, logical(1), "try-error")
  if (any(failed)) stop("Outer rounds failed (D85): ", paste(which(failed), collapse = ", "),
                        "\nFirst error: ", res[[which(failed)[1]]])
  elapsed <- as.numeric(difftime(Sys.time(), t0, units = "mins"))

  predictions <- bind_rows(lapply(res, `[[`, "predictions"))
  selections  <- bind_rows(lapply(res, `[[`, "selection"))

  # Every situation-2 row is hidden once per repeat and method; every situation-1 row
  # with other years likewise; methods share exactly the same rows (D67).
  chk <- predictions |> count(repeat_id, situation, station_code, year, method)
  per_method <- predictions |> count(repeat_id, situation, method)
  stopifnot(all(chk$n == 1),
            all(per_method$n[per_method$situation == 2] == nrow(d)),
            all(per_method$n[per_method$situation == 1] == sum(has_other_years(d))),
            all(predictions$station_in_training[predictions$situation == 1]),
            !any(predictions$station_in_training[predictions$situation == 2]),
            !anyNA(predictions$estimate), !anyNA(predictions$pi_low))

  write_csv(predictions, file.path(out, "predictions.csv.gz"))
  write_csv(selections,  file.path(out, "selections.csv"))
  write_csv(tibble(
    variant = variant, dry_run = DRY_RUN, master_seed = SEED, n_repeats = REPEATS,
    n_outer_groups = N_OUTER, n_inner_groups = N_INNER, max_predictors = MAX_PRED,
    n_outer_rounds = length(jobs), n_model_rows = nrow(d),
    n_stations = n_distinct(d$station_code), n_fits = sum(selections$n_fits),
    n_conv_warnings = sum(selections$n_conv_warnings), n_singular_outer = sum(selections$singular),
    cores = CORES, minutes = round(elapsed, 1), r_version = as.character(getRversion()),
    lme4_version = as.character(packageVersion("lme4"))),
    file.path(out, "run_info.csv"))
  message(sprintf("Variant %s done in %.1f minutes (%d fits). Wrote %s/",
                  variant, elapsed, sum(selections$n_fits), out))
}
