# Stage 2 results: six ways to estimate a missing background tube

Made by `R/14_stage2_testing.R` (testing), `R/15_stage2_final_model.R` (final model and
refitting checks) and `R/16_stage2_results.R` (scores, winner, checks), using the 284 model rows
(101 stations) of `data/processed/station_year.csv`. Design: DECISIONS D55–D88. Full run
2026-12-15. Nothing has been applied to the 24 gap cases.

All NO2 values are annual means in µg/m³. Errors are **estimate minus background tube**: a
negative bias means the estimate is too low.

## Terms
- **Situation 1 (`1_other_years`):** one year hidden at a station that has other usable years,
  which stay in training. 248 rows, 65 stations.
- **Situation 2 (`2_new_station`):** all of a station's years hidden. 284 rows, 101 stations.
- **Methods**, in simplicity order (D75): `avg_station` (1, mean of training tubes),
  `station_years` (2, mean of the station's other years; situation 1 only), `nearby_sites`
  (3, `baseline_no2`), `defra_map` (4, `laqm_no2`), `adjusted_map` (5, map × training ratio),
  `model` (6, mixed-effects model with predictors chosen by forward selection and the one-SE rule).
- **Candidates** (D62): `a_map`, `b_nearby`, `c_traffic`, `d_road`, `e_bus`, `f_taxi`,
  `g_sitedist`, `h_footfall`.
- **Metrics:** `bias` (mean error), `mae` (mean absolute error), `within_5` (share with
  |error| ≤ 5), `correlation` (Pearson, estimate vs tube; not applicable for `avg_station`, D82).
- **Intervals:** 95%, 1,000 bootstrap resamples of stations, percentile; differences paired.
  The 5 repeats' predictions are pooled (each row counts once per repeat).
- **Variants:** `main`; `500m` (check viii: traffic, bus, taxi within 500 m); `pcm` (check ix:
  PCM map in place of LAQM, for methods 4, 5 and candidate a).

## Files

| File | One row per | Contents |
|---|---|---|
| `predictions.csv.gz` | repeat × situation × hidden row × method | `estimate`, empirical 95% interval `pi_low`/`pi_high` (D71), analytic interval for the model, the tube `bg_no2`, `bg_annualised`, `outer_group`, `hidden_year`, `station_in_training`. |
| `selections.csv` | repeat × situation × outer round | Forward path (`step1`–`step3`), inner MAE of the path models (`inner_mae_0`–`_3`), `best_size`, `se_best` (D72), `chosen_size`, `chosen`, `singular`, fit and convergence-warning counts, seeds. |
| `run_info.csv` | run | Settings, seeds, fits, warnings, cores, runtime, versions. |
| `scores.csv` | situation × variant × rows subset × method × metric | `estimate`, `ci_low`, `ci_high`, `n_rows`, `n_stations`. `rows`: `all`, `full_year`, `annualised` (check vii), `2022_only`, `long_running`, `other_history` (check vi, D81). Variant rows include `model_main`, the main model on the same rows. |
| `differences.csv` | situation × variant × rows × pair × metric | `method` minus `versus`. Main, all rows: every pair (used by the winner rule). Subsets: each method minus the model. Variants: each method minus the variant's model, and the variant's model minus `model_main`. |
| `winner.csv` | situation × method up to the lowest-MAE one | The winner rule (D75): `lowest_mae_method` (B), for each simpler candidate S the MAE difference B − S and its interval, `B_clearly_better`, the `winner`, and the winner's four scores with intervals. |
| `scores_by_repeat.csv` | situation × repeat × method | MAE, bias, within ±5 in each repeat (no intervals). |
| `pi_coverage.csv` | situation × method × interval type | Check iii: share of hidden rows inside their 95% interval, with interval, and mean width. |
| `selection_frequency.csv` | situation × candidate (× step) | Check ii: `chosen_size` (how often 0–3 predictors were chosen), `chosen_model` (how often each candidate is in the chosen model), `path_step` (how often it was added at step 1, 2 or 3 of the path). `share` of outer rounds. |
| `final_model_path.csv` | situation × candidate set × size | Final model (D75): forward path on all 284 rows, inner MAE, best, SE, chosen. `without_b_g`: candidates without (b) and (g) (D76). |
| `final_model_coefficients.csv` | situation × candidate set × term | Coefficients of the final models fitted to all rows, centring and scaling used, station and residual SD, `singular`. |
| `drop_one_predictions.csv.gz`, `drop_one.csv` | — | Check i (D79): outer CV MAE of the final model with fixed predictors, and the rise without each. The final models have no predictors, so there is nothing to drop. |
| `few_sites_check.csv` | row × method | D76: the 12 usable rows with fewer than 2 qualifying nearby sites, estimated from all 284 rows. |
| `riley_sample_size.csv` | R² × parameters | Check x: `pmsampsize` minimum sample sizes per criterion (1–2 overfitting, 3–4 precision of residual SD and mean) for 3 and 8 parameters, assumed R² 0.1–0.5 and the model's cross-validated R² (situation 2's is negative, so not computable). |
| `rail_contribution.csv` | situation × method | Check iv (D80): change in the published rail contributions of in-station tubes (D31) if the estimate replaced the tube, in µg/m³ (mean, median, 90th percentile), as a share of the published value (median, non-zero values only), and share of tubes whose sign changes. |
| `station_errors.csv` | situation × station × method | Check v: mean error and MAE per station, ranked, with history, mean tube, in-station NO2 and footfall. |
| `leakage_check.csv` | situation × method | Check v / D83: correlation across stations between mean error and in-station NO2; `pearson_tube` is the correlation between the tube itself and in-station NO2. |
| `check_500m/`, `check_pcm/` | | `predictions.csv.gz`, `selections.csv`, `run_info.csv` of the two variants. |

`dry_run/` (not committed) holds `STAGE2_DRY_RUN=true` output.

### `combined_method/` (D89, added after seeing the main results)
Made by `R/17_stage2_combined_method.R`. Situation 2 only: "nearby sites unless busy" uses the
average station where the station's footfall that year is above 20 million (or there is no
nearby-sites value), otherwise the nearby-sites average; scored from the saved predictions of
methods 1 and 3 on the same 284 rows. Not part of the winner rule (D75).

| File | One row per | Contents |
|---|---|---|
| `scores.csv` | rows subset × method × metric | `avg_station` and `combined`: estimate and 95% station-bootstrap interval; `rows` = `all` or `usable_years_1`–`_4` (the station's number of model rows). |
| `difference.csv` | rows subset × metric | `combined` minus `avg_station`, paired bootstrap. |
| `cutoff_counts.csv` | side of the cut-off | Rows and stations above 20 million (average station used) and at or below (nearby sites used), with station codes. No station falls on both sides. |
| `sensitivity.csv` | cut-off | Overall bias, MAE and within ±5 at 10, 20 and 40 million (sensitivity only, not for choosing the cut-off). |

Result: overall MAE 8.81 (7.64–10.00) against 5.20 for the average station (difference +3.61,
2.42 to 4.67). It is better only at stations with one usable year (4.42 against 7.32), because
most long-running stations are below 20 million and the nearby-sites average is about 9 µg/m³
too low there.

### `year_shift/` (D94, added after seeing the main results)
Made by `R/19_stage2_year_shift.R`. Method A adds a year effect to the winner:
situation 1, the station's other years + (effect of the hidden year − mean effect of those
years); situation 2, the average station + (effect of the hidden year − mean effect over the
training rows). Year effects come from `lm(bg_no2 ~ factor(station_code) + factor(year))` on
each outer round's training rows. Same outer rounds (rebuilt with the R/14 seeds), hidden
rows, repeats and bootstrap as the main run; the script stops unless the winners' scores
equal `scores.csv`. Not part of the winner rule (D75); winners and gap fill unchanged.

| File | One row per | Contents |
|---|---|---|
| `predictions.csv.gz` | repeat × situation × hidden row | `year_shift` and `winner` estimates, `bg_no2`, `round`, `hidden_year`, `bg_annualised`. |
| `scores.csv` | situation × rows subset × method × metric | Winner and `year_shift`: estimate and 95% station-bootstrap interval; `rows` = `all` or `year_2022`–`year_2025`. |
| `difference.csv` | situation × rows subset × metric | `year_shift` minus winner, paired bootstrap. |
| `year_effects.csv` | repeat × situation × round × year | Year effect relative to 2022 (µg/m³). |
| `year_effects_summary.csv` | situation × year | Mean, min and max over rounds; `mean_effect_centred` = mean effect minus the mean of the four years. |

Result: situation 1 MAE 1.88 (1.58–2.19) against 2.03, difference −0.15 (−0.29 to −0.01);
situation 2 MAE 5.21 against 5.20, difference +0.01 (−0.04 to 0.07). Year effects relative to
2022: 2023 +0.06, 2024 −1.08, 2025 −1.82 µg/m³.

### `min_error_model/` (D95, added after seeing the main results)
Made by `R/20_stage2_min_error_model.R`. Sensitivity check: in every outer round the model
with the lowest inner MAE on the saved forward path (`best_size` in `selections.csv`, at most
3 predictors) replaces the one-SE choice; it is fitted on the outer training rows and predicts
the hidden rows. Same rounds, rows, repeats and bootstrap as the main run; the script stops
unless refitting the one-SE choice reproduces the saved `model` predictions and the winners'
and one-SE model's scores equal `scores.csv`. Not part of the winner rule (D75).

| File | One row per | Contents |
|---|---|---|
| `predictions.csv.gz` | repeat × situation × hidden row | `min_error` (with `min_error_vars`), `model` (one-SE, as saved) and `winner` estimates, `bg_no2`, `round`, `hidden_year`, `bg_annualised`. |
| `scores.csv` | situation × method × metric | `min_error`, `model` and the winner: estimate and 95% station-bootstrap interval. |
| `difference.csv` | situation × comparison × metric | `min_error` minus the winner and minus `model`, paired bootstrap. |
| `selection_frequency.csv` | situation × predictor | Outer rounds whose lowest-error model includes the predictor, and share. |
| `size_frequency.csv` | situation × size | Outer rounds by number of predictors in the lowest-error model. |

Result: situation 1 MAE 1.87 (1.58–2.18) against 2.03 for the winner, difference −0.15
(−0.23 to −0.07); situation 2 MAE 5.26 against 5.20, difference +0.06 (−0.48 to 0.59).

### `year_trend/` (D97, added after seeing the main results)
Made by `R/22_stage2_year_trend.R`. Descriptive tables for the technical note; no method is
fitted or scored. Areas from the ORR region (London / outside London).

| File | One row per | Contents |
|---|---|---|
| `trend_by_area.csv` | area × year | Mean tube, map and nearby sites at stations with a usable tube in all 4 years (nearby: stations with a value in all 4 years), with station counts. |
| `trend_slopes.csv` | area | Straight-line slope of those yearly means (µg/m³ a year). |
| `change_correlations.csv` | input | Consecutive usable years at each station: correlation (95% CI) of the tube's change with the change in nearby sites, map, footfall (log) and traffic (log, roads present both years); pairs, stations, median absolute change. |
| `year_effects_inputs.csv` | year | Year effects relative to 2022 (station and year fixed effects, 284 model rows) for the tube, nearby sites and map, with the bias-adjustment intercept and slope printed in the RSSB reports (`data/raw/rssb/bias_adjustment_factors.csv`). |
| `situation1_by_area.csv` | area × method | Situation 1 rows, stations, bias and MAE for the winner, the year shift (D94) and the lowest-error model (D95), all repeats pooled. |

## Headline results (full run, 2026-12-15)

MAE in µg/m³ with 95% interval; bias; share within ±5; correlation.

| Method | Situation 1: other years (248 rows, 65 stations) | Situation 2: new station (284 rows, 101 stations) |
|---|---|---|
| 1 Average station | MAE 4.84 (3.99–5.77); bias −1.0; 63%; n/a | MAE **5.20** (4.44–6.07); bias 0.0; 58%; n/a |
| 2 Station's other years | MAE **2.03** (1.72–2.35); bias 0.0; 92%; 0.89 | — |
| 3 Nearby sites | 9.98 (8.60–11.38); −9.6; 23%; 0.15 | 9.27 (7.96–10.57); −8.4; 28%; 0.10 |
| 4 Defra map | 10.05 (8.80–11.36); −8.9; 16%; 0.35 | 9.37 (8.27–10.51); −8.2; 21%; 0.40 |
| 5 Adjusted map | 7.42 (5.93–8.96); −0.5; 42%; 0.35 | 7.14 (5.83–8.62); 0.0; 45%; 0.39 |
| 6 Model | 2.02 (1.72–2.34); −0.1; 91%; 0.89 | 5.48 (4.68–6.43); −1.4; 58%; 0.00 |

- **Winners (D75):** situation 1, **station's other years** (the model is lowest by 0.004,
  interval −0.027 to 0.024, so not clearly better); situation 2, **average station** (lowest MAE).
  The situation 2 winner has no correlation with the tube by construction: it predicts the same
  value for every new station.
- **The model chose no predictors** in 199 of 200 situation-1 rounds and 31 of 50 situation-2
  rounds, and the final models (all 284 rows) have none in either situation: adding predictors
  lowered inner MAE (e.g. situation 2: 5.08 → 4.82 with footfall), but by less than one SE.
- **Who the average fits:** in situation 2 the average station is 7.0 µg/m³ too high at the
  36 stations monitored only in 2022 (where nearby sites are unbiased, −0.1, MAE 4.41), and
  0.8 too low at the 58 long-running stations (where nearby sites are 9.2 too low).
- Checks: 500 m and PCM change the model's MAE by +0.04 and −0.08 (intervals include 0);
  empirical 95% intervals cover 93–94% of hidden rows.
