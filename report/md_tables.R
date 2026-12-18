# md_tables.R
# Writes ANALYSIS.md Tables 1 and 2 (all six methods, both situations) from
# results/stage2/scores.csv, formatted as in the technical note (DECISIONS.md D98).
# The tables go between the "tables:start" and "tables:end" comment lines of ANALYSIS.md;
# nothing else in the file changes. Run from the project root: Rscript report/md_tables.R

suppressPackageStartupMessages({
  library(dplyr); library(readr); library(tidyr)
})

LAB <- c(avg_station = "Network average", station_years = "Station's other years",
         nearby_sites = "Nearby sites", defra_map = "Defra background map",
         adjusted_map = "Adjusted map", model = "Mixed-effects model")
f1  <- function(x) formatC(ifelse(abs(x) < 0.05, 0, x), format = "f", digits = 1)
f2  <- function(x) formatC(ifelse(abs(x) < 0.005, 0, x), format = "f", digits = 2)
mn  <- function(x) sub("^-", "−", x)
pct <- function(x) paste0(round(100 * x), "%")

scores <- read_csv("results/stage2/scores.csv", show_col_types = FALSE)
winner <- read_csv("results/stage2/winner.csv", show_col_types = FALSE) |> filter(is_winner)

md_table <- function(sit) {
  w <- winner$winner[winner$situation == sit]
  t <- scores |> filter(situation == sit, variant == "main", rows == "all") |>
    select(method, metric, estimate, ci_low, ci_high) |>
    pivot_wider(names_from = metric, values_from = c(estimate, ci_low, ci_high)) |>
    mutate(ord = match(method, names(LAB))) |> arrange(ord) |>
    transmute(Method = paste0(LAB[method], ifelse(method == w, " (winner)", "")),
              Bias = mn(f1(estimate_bias)),
              MAE = paste0(f2(estimate_mae), " (", f2(ci_low_mae), " to ", f2(ci_high_mae), ")"),
              W5 = pct(estimate_within_5),
              Cor = ifelse(is.na(estimate_correlation), "–", mn(f2(estimate_correlation))))
  c("| Method | Bias | MAE (95% CI) | Within ±5 µg/m³ | Correlation |",
    "|---|---:|---:|---:|---:|",
    sprintf("| %s | %s | %s | %s | %s |", t$Method, t$Bias, t$MAE, t$W5, t$Cor))
}
n_of <- function(sit, what) scores |> filter(situation == sit, variant == "main", rows == "all",
                                             method == "avg_station", metric == "mae") |> pull(!!what)

block <- c(
  "",
  sprintf("*Table 1. Situation 1: one year withheld at stations with other usable years (%d station-years at %d stations). µg/m³; a negative bias means the estimate is too low. CI: 95%% confidence interval from 1,000 resamples of stations.*",
          n_of("1_other_years", "n_rows"), n_of("1_other_years", "n_stations")),
  "", md_table("1_other_years"), "",
  sprintf("*Table 2. Situation 2: all years withheld, as for a new station (%d station-years at %d stations). µg/m³. Correlation is not defined for the network average, which gives one value for every station. The station's other years cannot be used here.*",
          n_of("2_new_station", "n_rows"), n_of("2_new_station", "n_stations")),
  "", md_table("2_new_station"), "")

f <- "ANALYSIS.md"
x <- readLines(f, encoding = "UTF-8")
a <- grep("^<!-- tables:start", x); b <- grep("^<!-- tables:end", x)
stopifnot(length(a) == 1, length(b) == 1, b > a)
writeLines(c(x[seq_len(a)], block, x[b:length(x)]), f, useBytes = TRUE)
