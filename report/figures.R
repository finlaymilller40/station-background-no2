# figures.R
# Figures shared by the technical note, README.md and ANALYSIS.md (DECISIONS.md D93, D98).
#   fig1_plot()     MAE with 95% CI per method, both situations (note Figure 1, README
#                   Figure 2, ANALYSIS Figure 1)
#   fig_year_plot() situation 1 bias by withheld year, planned winner and year shift (README
#                   Figure 3, ANALYSIS Figure 3; the note draws its Figure 2 inline, same data)
#   fig_map_plot()  the 117 AQMN stations, the 16 gap stations highlighted (README Figure 1)
#   fig_obs_plot()  estimated against observed for the two winners (ANALYSIS Figure 2)
# The note sources this file and calls fig1_plot(). Run it directly
# from the project root (Rscript report/figures.R) to save the PNGs in report/figures/
# that README.md and ANALYSIS.md show.

suppressPackageStartupMessages({
  library(dplyr); library(readr); library(ggplot2)
})

FIG_LAB <- c(avg_station = "1 Average station", station_years = "2 Station's other years",
             nearby_sites = "3 Nearby sites", defra_map = "4 Defra map",
             adjusted_map = "5 Adjusted map", model = "6 Mixed-effects model")
SIT_LAB <- c(`1_other_years` = "Situation 1: station has other years",
             `2_new_station` = "Situation 2: station has no usable years")

fig_theme <- function(base_size)
  theme_minimal(base_size = base_size) +
  theme(panel.grid.minor = element_blank(),
        strip.text = element_text(hjust = 0, face = "bold"),
        plot.background = element_rect(fill = "white", colour = NA))

# scores: results/stage2/scores.csv; winner: results/stage2/winner.csv
fig1_plot <- function(scores, winner, base_size = 9) {
  win <- winner |> filter(is_winner) |> select(situation, winner)
  d <- scores |> filter(variant == "main", rows == "all", metric == "mae") |>
    left_join(win, by = "situation") |>
    mutate(Method = factor(FIG_LAB[method], levels = rev(FIG_LAB)), is_win = method == winner,
           sit = SIT_LAB[situation])
  ggplot(d, aes(estimate, Method)) +
    geom_errorbarh(aes(xmin = ci_low, xmax = ci_high), height = 0.25, colour = "grey45") +
    geom_point(aes(fill = is_win), shape = 21, size = 2.2 * base_size / 9, colour = "grey15") +
    scale_fill_manual(values = c(`TRUE` = "grey15", `FALSE` = "white"), guide = "none") +
    facet_wrap(~sit) + expand_limits(x = 0) +
    labs(x = "Mean absolute error (µg/m³)", y = NULL) +
    fig_theme(base_size) + theme(panel.grid.major.y = element_blank())
}

# ys_sc: results/stage2/year_shift/scores.csv
fig_year_plot <- function(ys_sc, base_size = 9) {
  fy <- ys_sc |> filter(situation == "1_other_years", grepl("^year_", rows), metric == "bias") |>
    mutate(year = as.integer(sub("year_", "", rows)),
           Method = ifelse(method == "year_shift", "Year shift", "Station's other years (winner)"))
  ggplot(fy, aes(factor(year), estimate, shape = Method)) +
    geom_hline(yintercept = 0, colour = "grey60") +
    geom_errorbar(aes(ymin = ci_low, ymax = ci_high), width = 0.15, colour = "grey45",
                  position = position_dodge(width = 0.4)) +
    geom_point(size = 2 * base_size / 9, fill = "white", position = position_dodge(width = 0.4)) +
    scale_shape_manual(values = c(16, 21)) +
    labs(x = "Withheld year", y = "Bias (µg/m³)", shape = NULL) +
    fig_theme(base_size) + theme(legend.position = "right")
}

# stations: data/processed/stations.csv; sy: data/processed/station_year.csv;
# stops: data/raw/naptan/naptan_stops_extract.csv.gz (drawn faintly as the outline of Great
# Britain, so no boundary file is needed)
fig_map_plot <- function(stations, sy, stops, base_size = 9) {
  gap_st <- unique(sy$station_code[sy$is_gap_case])
  d <- stations |> mutate(Station = ifelse(station_code %in% gap_st,
                                           paste0("Gap station (", length(gap_st), ")"),
                                           paste0("Other AQMN station (", sum(!station_code %in% gap_st), ")"))) |>
    arrange(desc(Station))                       # gap stations drawn on top
  ggplot() +
    geom_point(data = stops, aes(easting, northing), size = 0.15, colour = "grey80", stroke = 0) +
    geom_point(data = d, aes(easting, northing, fill = Station, size = Station),
               shape = 21, colour = "grey15") +
    scale_fill_manual(values = c("grey15", "white")) +
    scale_size_manual(values = c(2.4, 1.6) * base_size / 9) +
    coord_equal() +
    labs(x = NULL, y = NULL, fill = NULL, size = NULL) +
    fig_theme(base_size) +
    theme(axis.text = element_blank(), panel.grid = element_blank(),
          legend.position = c(0.02, 0.98), legend.justification = c(0, 1))
}

# pred: results/stage2/predictions.csv.gz; winner: results/stage2/winner.csv.
# Each hidden station-year is estimated once per repeat; the plot shows the mean of the 5.
fig_obs_plot <- function(pred, winner, base_size = 9) {
  win <- winner |> filter(is_winner) |> select(situation, winner)
  d <- pred |> mutate(situation = ifelse(situation == 1, "1_other_years", "2_new_station")) |>
    inner_join(win, by = c("situation", "method" = "winner")) |>
    group_by(situation, method, station_code, year, bg_no2) |>
    summarise(estimate = mean(estimate), .groups = "drop") |>
    mutate(sit = paste0(SIT_LAB[situation], "\n", sub("^[0-9] ", "", FIG_LAB[method]), " (winner)"))
  lim <- range(c(d$bg_no2, d$estimate))
  ggplot(d, aes(bg_no2, estimate)) +
    geom_abline(slope = 1, intercept = 0, colour = "grey55", linetype = "dashed") +
    geom_point(shape = 21, fill = "white", colour = "grey15", size = 1.4 * base_size / 9) +
    facet_wrap(~sit) + coord_equal(xlim = lim, ylim = lim) +
    labs(x = "Observed background tube (µg/m³)", y = "Estimate (µg/m³)") +
    fig_theme(base_size)
}

if (sys.nframe() == 0) {
  rd <- function(f) read_csv(f, show_col_types = FALSE, guess_max = 1e4)
  scores <- rd("results/stage2/scores.csv"); winner <- rd("results/stage2/winner.csv")
  dir.create("report/figures", showWarnings = FALSE)
  sv <- function(p, f, w, h) ggsave(file.path("report/figures", f), p, width = w, height = h,
                                    dpi = 200, bg = "white")
  sv(fig1_plot(scores, winner, base_size = 11), "fig1_mae.png", 9, 3)
  sv(fig_year_plot(rd("results/stage2/year_shift/scores.csv"), base_size = 11), "fig_year_bias.png", 9, 3)
  stops <- rd("data/raw/naptan/naptan_stops_extract.csv.gz") |> select(easting, northing)
  sv(fig_map_plot(rd("data/processed/stations.csv"), rd("data/processed/station_year.csv"),
                  stops, base_size = 11), "fig_map.png", 6, 8)
  sv(fig_obs_plot(rd("results/stage2/predictions.csv.gz"), winner, base_size = 11),
     "fig_observed_estimated.png", 9, 4.8)
}
