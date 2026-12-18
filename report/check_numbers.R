# check_numbers.R
# Checks every number in README.md and ANALYSIS.md against the results files
# (DECISIONS.md D98). Each check recomputes a value, formats it as the documents do, puts
# it into a short phrase and looks for that phrase in the document. Prints one line per
# check and a list of any that fail; stops if any fail. Run from the project root:
#   Rscript report/check_numbers.R
# ANALYSIS.md Tables 1 and 2 are checked by rebuilding them with report/md_tables.R's code.

suppressPackageStartupMessages({
  library(dplyr); library(readr); library(tidyr)
})
rd <- function(f) read_csv(f, show_col_types = FALSE, guess_max = 1e4)
f1  <- function(x) formatC(ifelse(abs(x) < 0.05, 0, x), format = "f", digits = 1)
f2  <- function(x) formatC(ifelse(abs(x) < 0.005, 0, x), format = "f", digits = 2)
f3  <- function(x) formatC(x, format = "f", digits = 3)
pct <- function(x) paste0(round(100 * x), "%")
mn  <- function(x) sub("^-", "−", x)

sy      <- rd("data/processed/station_year.csv")
stations <- rd("data/processed/stations.csv")
cov     <- rd("data/processed/station_covariates.csv")
scores  <- rd("results/stage2/scores.csv")
diffs   <- rd("results/stage2/differences.csv")
run     <- rd("results/stage2/run_info.csv") |> filter(variant == "main")
cover   <- rd("results/stage2/pi_coverage.csv")
rail    <- rd("results/stage2/rail_contribution.csv")
selfreq <- rd("results/stage2/selection_frequency.csv")
pred    <- rd("results/stage2/predictions.csv.gz")
cm_sc   <- rd("results/stage2/combined_method/scores.csv")
cm_sens <- rd("results/stage2/combined_method/sensitivity.csv")
cm_cut  <- rd("results/stage2/combined_method/cutoff_counts.csv")
ys_sc   <- rd("results/stage2/year_shift/scores.csv")
ys_df   <- rd("results/stage2/year_shift/difference.csv")
me_sc   <- rd("results/stage2/min_error_model/scores.csv")
me_df   <- rd("results/stage2/min_error_model/difference.csv")
me_fr   <- rd("results/stage2/min_error_model/selection_frequency.csv")
tr_area <- rd("results/stage2/year_trend/trend_by_area.csv")
tr_sl   <- rd("results/stage2/year_trend/trend_slopes.csv")
tr_cc   <- rd("results/stage2/year_trend/change_correlations.csv")
tr_ye   <- rd("results/stage2/year_trend/year_effects_inputs.csv")
tr_s1   <- rd("results/stage2/year_trend/situation1_by_area.csv")
gap     <- rd("results/gap_fill/gap_fill.csv")
gap_ys  <- rd("results/gap_fill/year_shift_situation1.csv")
n_boot  <- as.integer(sub(".*else ([0-9]+).*", "\\1",
  grep("^N_BOOT", readLines("R/16_stage2_results.R"), value = TRUE)))

S1 <- "1_other_years"; S2 <- "2_new_station"
sc <- function(sit, meth, met, what = "estimate")
  scores |> filter(situation == sit, variant == "main", rows == "all", method == meth,
                   metric == met) |> pull(!!what)
rl <- function(sit, meth, col) rail |> filter(situation == sit, method == meth) |> pull(!!col)
yss <- function(sit, meth, met, rows = "all", what = "estimate")
  ys_sc |> filter(situation == sit, rows == !!rows, method == meth, metric == met) |> pull(!!what)
ysd <- function(sit, what) ys_df |> filter(situation == sit, rows == "all", metric == "mae") |> pull(!!what)
mes <- function(sit, met) me_sc |> filter(situation == sit, method == "min_error", metric == met) |> pull(estimate)
med <- function(sit, vs, what) me_df |> filter(situation == sit, comparison == paste("min_error minus", vs),
                                               metric == "mae") |> pull(!!what)

model_rows <- sy |> filter(bg_status == "usable", n_within_rules >= 2)
uy <- count(model_rows, station_code, name = "usable_years")
g1 <- filter(gap, situation == 1); g2 <- filter(gap, situation == 2); nb <- filter(gap, only_2022)
ext_bias <- scores |> filter(variant == "main", rows == "all", metric == "bias",
                             method %in% c("nearby_sites", "defra_map")) |> pull(estimate)
cor_of <- function(meth) scores |> filter(variant == "main", rows == "all", metric == "correlation",
                                          method == meth) |> pull(estimate)
mae_of <- function(meth) scores |> filter(variant == "main", rows == "all", metric == "mae",
                                          method == meth) |> pull(estimate)
bias_all <- scores |> filter(variant == "main", rows == "all", metric == "bias", method == "adjusted_map") |> pull(estimate)

# Situation 2 errors by number of usable years (section 7.1)
p2 <- pred |> filter(situation == 2, method %in% c("avg_station", "nearby_sites")) |>
  left_join(uy, by = "station_code") |> mutate(e = estimate - bg_no2)
oy <- p2 |> group_by(method, one = usable_years == 1) |>
  summarise(bias = mean(e), mae = mean(abs(e)), n_st = n_distinct(station_code), .groups = "drop")
o <- function(meth, one, col) oy |> filter(method == meth, one == !!one) |> pull(!!col)

# Adjusted-map scaling factor: adjusted map / map on each hidden row, averaged over rounds
ratio <- pred |> filter(method %in% c("adjusted_map", "defra_map")) |>
  select(repeat_id, situation, round, station_code, year, method, estimate) |>
  pivot_wider(names_from = method, values_from = estimate) |>
  group_by(situation, repeat_id, round) |> summarise(r = mean(adjusted_map / defra_map), .groups = "drop") |>
  group_by(situation) |> summarise(r = mean(r))

all4 <- filter(tr_area, area == "All")
sl <- function(a, col = "tube") -tr_sl[[col]][tr_sl$area == a]
ccr <- filter(tr_cc, input != "tube")
ye <- function(y, col) tr_ye[[col]][tr_ye$year == y]
d_s1_model <- diffs |> filter(situation == S1, variant == "main", rows == "all", metric == "mae",
                              method == "model", versus == "station_years")
size0 <- filter(selfreq, situation == S1, candidate == "size_0")
lon <- function(meth, col) tr_s1[[col]][tr_s1$area == "London" & tr_s1$method == meth]
no100 <- cov |> group_by(station_code) |> summarise(none = all(major_road_m_100m == 0))
gaprow <- function(code) {
  g <- filter(gap, station_code == code); y <- filter(gap_ys, station_code == code)
  paste0(g$year, " | ", f1(g$estimate), " (", f1(g$pi_low), " to ", f1(g$pi_high), ") | ",
         f1(y$year_shift_estimate), " | ",
         ifelse(is.na(g$rail_contribution), "–",
                paste0(f1(g$rail_contribution), " / ", f1(y$rail_contribution_year_shift))), " |")
}
rng_rc <- function(code) { r <- gap$rail_contribution[gap$station_code == code]; paste0(f1(min(r)), " to ", f1(max(r))) }
sens_all_worse <- all(cm_sens$mae > sc(S2, "avg_station", "mae"))
cut_m <- as.numeric(sub("^above_([0-9]+)m_.*", "\\1", cm_cut$side[grepl("^above", cm_cut$side)]))
pi_w <- c(unique(g2$pi_low), unique(g2$pi_high))

DOCS <- list(README = paste(readLines("README.md", encoding = "UTF-8"), collapse = "\n"),
             ANALYSIS = paste(readLines("ANALYSIS.md", encoding = "UTF-8"), collapse = "\n"))
res <- list()
chk <- function(doc, template, ...) {
  v <- list(...); s <- template
  for (x in v) s <- sub("{}", x, s, fixed = TRUE)
  ok <- grepl(s, DOCS[[doc]], fixed = TRUE)
  res[[length(res) + 1]] <<- tibble(doc = doc, expected = s, ok = ok)
}
cond <- function(doc, label, value) {   # a claim that is checked as a condition, not a phrase
  res[[length(res) + 1]] <<- tibble(doc = doc, expected = paste("[condition]", label), ok = isTRUE(value))
}

# ---- Shared numbers (both documents) ---------------------------------------------------------
for (d in c("README", "ANALYSIS")) {
  chk(d, "{} station-years at {} stations", sc(S1, "avg_station", "mae", "n_rows") , sc(S1, "avg_station", "mae", "n_stations"))
  chk(d, "{} station-years at {} stations", sc(S2, "avg_station", "mae", "n_rows"), sc(S2, "avg_station", "mae", "n_stations"))
  chk(d, "8.2 to 9.6 µg/m³ below", f1(-max(ext_bias)), f1(-min(ext_bias)))
  chk(d, "101 stations, at most {} years each", max(uy$usable_years))
}

# ---- README ----------------------------------------------------------------------------------
R <- "README"
chk(R, "for {} station-years at {} stations", nrow(gap), n_distinct(gap$station_code))
chk(R, "| {} µg/m³ ({}–{}) | {} | {} |", f2(sc(S1, "station_years", "mae")), f2(sc(S1, "station_years", "mae", "ci_low")),
    f2(sc(S1, "station_years", "mae", "ci_high")), pct(sc(S1, "station_years", "within_5")), pct(rl(S1, "station_years", "share_sign_changes")))
chk(R, "| {} µg/m³ ({}–{}) | {} | {} |", f2(sc(S2, "avg_station", "mae")), f2(sc(S2, "avg_station", "mae", "ci_low")),
    f2(sc(S2, "avg_station", "mae", "ci_high")), pct(sc(S2, "avg_station", "within_5")), pct(rl(S2, "avg_station", "share_sign_changes")))
chk(R, "lowered the error from {} to {} µg/m³", f2(sc(S1, "station_years", "mae")), f2(yss(S1, "year_shift", "mae")))
chk(R, "Only {} of the {} gaps have usable history", nrow(g1), nrow(gap))
cond(R, "only one situation 1 gap (GLQ 2024) has a rail contribution",
     sum(!is.na(g1$rail_contribution)) == 1 && g1$station_code[!is.na(g1$rail_contribution)] == "GLQ" && g1$year[!is.na(g1$rail_contribution)] == 2024)
chk(R, "The other {} can be estimated", nrow(g2))
chk(R, "In {} cases the station has other years", nrow(g1))
chk(R, "In the other {} it has none", nrow(g2))
chk(R, "tube values at {} stations", nrow(stations))
chk(R, "up to {} predictors", run$max_predictors)
chk(R, "Figure 1. The {} stations", nrow(stations))
chk(R, "The {} stations with at least one gap", n_distinct(gap$station_code))
cond(R, "figure 1 names gap stations GLQ, HYM, EUS, LST, PNZ", all(c("GLQ", "HYM", "EUS", "LST", "PNZ") %in% gap$station_code))
cond(R, "repeated five times", run$n_repeats == 5)
chk(R, "a median of {} µg/m³, against a median published contribution of {} µg/m³",
    f1(rl(S1, "station_years", "median_abs_change_ugm3")), f1(rl(S1, "station_years", "median_abs_published_rc_ugm3")))
chk(R, "the median change is {} µg/m³ against {} µg/m³", f1(rl(S2, "avg_station", "median_abs_change_ugm3")),
    f1(rl(S2, "avg_station", "median_abs_published_rc_ugm3")))
cond(R, "one rail contribution in eight changes sign (situation 2)", round(1 / rl(S2, "avg_station", "share_sign_changes")) == 8)
chk(R, "fell by about {} µg/m³ a year across the network", f1(sl("All")))
cond(R, "faster in London", sl("London") > sl("All"))
chk(R, "overestimated background NO₂ by about {} µg/m³", round(o("avg_station", TRUE, "bias")))
chk(R, "Eight of the {} gaps without usable history", nrow(g2))
cond(R, "eight 2022-only gaps", nrow(nb) == 8 && all(nb$situation == 2))
chk(R, "and {} of the gaps without history are at stations monitored only in 2022", nrow(nb))
cond(R, "with history: no other method clearly better (no MAE difference CI below 0 vs winner)",
     all(diffs |> filter(situation == S1, variant == "main", rows == "all", metric == "mae", versus == "station_years") |> pull(ci_high) >= 0))

# ---- ANALYSIS --------------------------------------------------------------------------------
A <- "ANALYSIS"
chk(A, "with {} stations, they would", n_distinct(model_rows$station_code))
no100m <- filter(no100, station_code %in% model_rows$station_code)
chk(A, "because {} of the {} stations in the analysis have no major road within 100 m", sum(no100m$none), nrow(no100m))
chk(A, "The {} stations were divided into {} groups", n_distinct(model_rows$station_code), run$n_outer_groups)
s1_rounds <- run$n_outer_groups * 4 * run$n_repeats
cond(A, "situation 1 rounds = 200 in selections", nrow(filter(rd("results/stage2/selections.csv"), situation == 1)) == s1_rounds)
chk(A, "situation 1 has {} rounds ({} groups × 4 years × {} repeats)", s1_rounds, run$n_outer_groups, run$n_repeats)
chk(A, "The {} stations with only one usable year", sum(uy$usable_years == 1))
cond(A, "one-year stations absent from situation 1",
     !any(unique(pred$station_code[pred$situation == 1]) %in% uy$station_code[uy$usable_years == 1]))
chk(A, "This gives {} rounds ({} groups × {} repeats)", run$n_outer_groups * run$n_repeats, run$n_outer_groups, run$n_repeats)
chk(A, "repeated {} times with different groupings", run$n_repeats)
chk(A, "percentile intervals from {} resamples", format(n_boot, big.mark = ","))
cond(A, "±5 is roughly a fifth of a typical background level", round(mean(model_rows$bg_no2) / 5) == 5)
chk(A, "came within {} µg/m³ of the real value on average, with {} of estimates", f2(sc(S1, "station_years", "mae")),
    pct(sc(S1, "station_years", "within_5")))
chk(A, "(a difference of {} µg/m³)", f3(abs(d_s1_model$estimate)))
chk(A, "no predictors in {} of {} rounds", size0$n_in_chosen, size0$n_rounds)
chk(A, "network average (MAE {} µg/m³)", f2(sc(S2, "avg_station", "mae")))
chk(A, "The model scored {} µg/m³", f2(sc(S2, "model", "mae")))
chk(A, "correlation with the tube values ({})", f2(sc(S2, "model", "correlation")))
chk(A, "At the {} stations with all four years, the map averaged about {} µg/m³, against about {} µg/m³",
    unique(all4$n_stations), f1(mean(all4$map)), f1(mean(all4$tube)))
chk(A, "multiplied the map by {}", f2(mean(ratio$r)))
cond(A, "1.57 in both situations", all(f2(ratio$r) == "1.57"))
chk(A, "about {} below the tubes on average", pct(1 - 1 / mean(ratio$r)))
cond(A, "adjusted map bias close to zero (|bias| < 0.6)", all(abs(bias_all) < 0.6))
chk(A, "(MAE {} to {} µg/m³)", f1(min(mae_of("adjusted_map"))), f1(max(mae_of("adjusted_map"))))
chk(A, "(correlation {} to {}, against {} to {} for nearby sites)", f2(min(cor_of("defra_map"))), f2(max(cor_of("defra_map"))),
    f2(min(cor_of("nearby_sites"))), f2(max(cor_of("nearby_sites"))))
chk(A, "| Median change in rail contribution | {} µg/m³ | {} µg/m³ |",
    f1(rl(S1, "station_years", "median_abs_change_ugm3")), f1(rl(S2, "avg_station", "median_abs_change_ugm3")))
chk(A, "| Median published rail contribution | {} µg/m³ | {} µg/m³ |",
    f1(rl(S1, "station_years", "median_abs_published_rc_ugm3")), f1(rl(S2, "avg_station", "median_abs_published_rc_ugm3")))
chk(A, "| Rail contributions that would change sign | {} | {} |",
    pct(rl(S1, "station_years", "share_sign_changes")), pct(rl(S2, "avg_station", "share_sign_changes")))
cond(A, "situation 2 change about a third of a rail contribution",
     round(3 * rl(S2, "avg_station", "median_abs_change_ugm3") / rl(S2, "avg_station", "median_abs_published_rc_ugm3")) == 1)
cov_w <- c(cover$coverage[cover$situation == S1 & cover$method == "station_years" & cover$type == "empirical"],
           cover$coverage[cover$situation == S2 & cover$method == "avg_station" & cover$type == "empirical"])
cond(A, "both winners' coverage rounds to 94%", all(pct(cov_w) == "94%"))
chk(A, "| MAE at the {} stations with one usable year |", o("avg_station", TRUE, "n_st"))
chk(A, "| Network average | {} µg/m³ (bias +{}) |", f1(o("avg_station", TRUE, "mae")), f1(o("avg_station", TRUE, "bias")))
chk(A, "| Nearby sites | {} µg/m³ (bias {}) |", f1(o("nearby_sites", TRUE, "mae")), mn(f1(o("nearby_sites", TRUE, "bias"))))
chk(A, "an MAE about {} lower", pct(round(1 - o("nearby_sites", TRUE, "mae") / o("avg_station", TRUE, "mae"), 1)))
cond(A, "reverse at longer-monitored stations", o("nearby_sites", FALSE, "mae") > o("avg_station", FALSE, "mae"))
chk(A, "{} of the {} gaps without history are at stations monitored only in 2022", nrow(nb), nrow(g2))
chk(A, "(annual footfall above {} million)", cut_m)
chk(A, "worse overall (MAE {} against {} µg/m³)", f1(cm_sc$estimate[cm_sc$rows == "all" & cm_sc$method == "combined" & cm_sc$metric == "mae"]),
    f1(sc(S2, "avg_station", "mae")))
cond(A, "worse at every cut-off tried", sens_all_worse)
chk(A, "read about {} µg/m³ low when 2022", f1(-yss(S1, "station_years", "bias", "year_2022")))
chk(A, "and {} µg/m³ high when 2025", f1(yss(S1, "station_years", "bias", "year_2025")))
chk(A, "at the {} stations with all four years, the tubes fell by about {} µg/m³ a year, the nearby sites by {} and the map by {}",
    tr_sl$n_stations[tr_sl$area == "All"], f1(sl("All")), f1(sl("All", "nearby")), f1(sl("All", "map")))
chk(A, "At the {} London stations with all four years, the tubes fell by {} µg/m³ a year, against {} elsewhere",
    tr_sl$n_stations[tr_sl$area == "London"], f1(sl("London")), f1(sl("Outside London")))
chk(A, "(a median of {} µg/m³ either way)", f1(tr_cc$median_abs_change[tr_cc$input == "tube"]))
chk(A, "ranged from {} to {}", mn(f2(min(ccr$correlation))), f2(max(ccr$correlation)))
chk(A, "fall from 2023 to 2024 ({} µg/m³)", f2(ye(2023, "tube") - ye(2024, "tube")))
chk(A, "intercept printed in the reports ({} µg/m³)", f2(ye(2023, "intercept_ugm3") - ye(2024, "intercept_ugm3")))
cond(A, "pattern does not hold 2024 to 2025",
     abs((ye(2024, "tube") - ye(2025, "tube")) - (ye(2024, "intercept_ugm3") - ye(2025, "intercept_ugm3"))) > 0.5)
chk(A, "MAE fell from {} to {} µg/m³ (95% CI of the difference {} to {})", f2(sc(S1, "station_years", "mae")),
    f2(yss(S1, "year_shift", "mae")), mn(f2(ysd(S1, "ci_low"))), mn(f2(ysd(S1, "ci_high"))))
cond(A, "year shift situation 2: no improvement (CI includes 0)", ysd(S2, "ci_low") < 0 && ysd(S2, "ci_high") > 0)
cond(A, "min-error situation 1: map in every round, road and traffic in most",
     me_fr$share[me_fr$situation == S1 & me_fr$predictor == "a_map"] == 1 &&
     all(me_fr$share[me_fr$situation == S1 & me_fr$predictor %in% c("d_road", "c_traffic")] > 0.5))
chk(A, "(95% CI of the difference {} to {})", mn(f2(med(S1, "station_years", "ci_low"))), mn(f2(med(S1, "station_years", "ci_high"))))
chk(A, "(MAE {} against {} µg/m³, on only {} cases)", f2(lon("min_error", "mae")), f2(lon("year_shift", "mae")), lon("min_error", "n_rows"))
cond(A, "min-error situation 2: footfall and bus stops most often chosen",
     all(c("h_footfall", "e_bus") %in% head(arrange(filter(me_fr, situation == S2), desc(share))$predictor, 2)))
chk(A, "(MAE {} against {} µg/m³)", f2(mes(S2, "mae")), f2(sc(S2, "avg_station", "mae")))
cond(A, "min-error situation 2 no improvement (CI includes 0)", med(S2, "avg_station", "ci_low") < 0 && med(S2, "avg_station", "ci_high") > 0)
chk(A, "reduced MAE by approximately {} µg/m³", f2(-med(S1, "station_years", "estimate")))
chk(A, "For the {} situation 1 gaps", nrow(g1))
for (code in g1$station_code) chk(A, paste0("| ", g1$station_name[g1$station_code == code], " | {}"), gaprow(code))
chk(A, "The {} situation 2 gaps receive the network-average estimate of {} µg/m³ (95% PI {} to {})",
    nrow(g2), f1(unique(g2$estimate)), f1(pi_w[1]), f1(pi_w[2]))
chk(A, "For {} of them, the 95% interval", sum(g2$rail_interval_crosses_zero, na.rm = TRUE))
chk(A, "The {} gaps at stations monitored only in 2022", nrow(nb))
chk(A, "read about {} µg/m³ high at stations", round(o("avg_station", TRUE, "bias")))
chk(A, "nearby-sites values ({} to {} µg/m³)", f1(min(nb$nearby_comparison)), f1(max(nb$nearby_comparison)))
chk(A, "and {} of their {} implied rail contributions are negative", sum(nb$rail_contribution < 0, na.rm = TRUE), nrow(nb))
chk(A, "Penzance ({} µg/m³)", rng_rc("PNZ"))
chk(A, "Sunderland ({} µg/m³)", rng_rc("SUN"))
cond(A, "Penzance and Sunderland have a gap rail contribution in every gap year",
     all(!is.na(gap$rail_contribution[gap$station_code %in% c("PNZ", "SUN")])))
chk(A, "8 of the 20 gaps without history are at stations monitored only in 2022")
cond(A, "8 of 20 (limitations)", nrow(nb) == 8 && nrow(g2) == 20)

# Tables 1 and 2: rebuild with md_tables.R's code (without writing) and compare
tmp <- new.env()
code <- readLines("report/md_tables.R")
code <- code[seq_len(grep("^f <- \"ANALYSIS.md\"", code) - 1)]
eval(parse(text = code), envir = tmp)
for (l in tmp$block[nzchar(tmp$block)]) {
  res[[length(res) + 1]] <- tibble(doc = A, expected = paste("[table line]", substr(l, 1, 60)),
                                   ok = grepl(l, DOCS[[A]], fixed = TRUE))
}

out <- bind_rows(res)
for (i in seq_len(nrow(out))) cat(sprintf("%-4s %-8s %s\n", ifelse(out$ok[i], "ok", "FAIL"), out$doc[i], out$expected[i]))
cat(sprintf("\n%d checks, %d failed\n", nrow(out), sum(!out$ok)))
if (any(!out$ok)) stop("number check failed: see FAIL lines above")
