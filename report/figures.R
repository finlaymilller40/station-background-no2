# figures.R
# Figure 1 of the technical note (MAE with 95% range per method, both situations).
# The note sources this file and calls fig1_plot(); run it directly from the project
# root (Rscript report/figures.R) to save the same figure as report/figures/fig1_mae.png
# for the README.

suppressPackageStartupMessages({
  library(dplyr); library(readr); library(ggplot2)
})

FIG_LAB <- c(avg_station = "1 Average station", station_years = "2 Station's other years",
             nearby_sites = "3 Nearby sites", defra_map = "4 Defra map",
             adjusted_map = "5 Adjusted map", model = "6 Mixed-effects model")

# scores: results/stage2/scores.csv; winner: results/stage2/winner.csv
fig1_plot <- function(scores, winner, base_size = 9) {
  win <- winner |> filter(is_winner) |> select(situation, winner)
  d <- scores |> filter(variant == "main", rows == "all", metric == "mae") |>
    left_join(win, by = "situation") |>
    mutate(Method = factor(FIG_LAB[method], levels = rev(FIG_LAB)), is_win = method == winner,
           sit = ifelse(situation == "1_other_years", "Situation 1: station has other years",
                                                      "Situation 2: station has no usable years"))
  ggplot(d, aes(estimate, Method)) +
    geom_errorbarh(aes(xmin = ci_low, xmax = ci_high), height = 0.25, colour = "grey45") +
    geom_point(aes(fill = is_win), shape = 21, size = 2.2 * base_size / 9, colour = "grey15") +
    scale_fill_manual(values = c(`TRUE` = "grey15", `FALSE` = "white"), guide = "none") +
    facet_wrap(~sit) + expand_limits(x = 0) +
    labs(x = "Mean absolute error (µg/m³)", y = NULL) +
    theme_minimal(base_size = base_size) +
    theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
          strip.text = element_text(hjust = 0, face = "bold"),
          plot.background = element_rect(fill = "white", colour = NA))
}

if (sys.nframe() == 0) {
  rd <- function(f) read_csv(f, show_col_types = FALSE)
  p <- fig1_plot(rd("results/stage2/scores.csv"), rd("results/stage2/winner.csv"), base_size = 11)
  dir.create("report/figures", showWarnings = FALSE)
  ggsave("report/figures/fig1_mae.png", p, width = 9, height = 3, dpi = 200, bg = "white")
}
