# Gap fill (D90)

Made by `R/18_gap_fill.R`. Fills the 24 gap cases with the Stage 2 winners (D75):
situation 1 (4) with the station's other usable years (method 2), situation 2 (20) with
the average station (method 1), both fitted on all 284 model rows. "Nearby sites unless
busy" (D89) was tested and rejected. No Stage 2 output is changed.

| File | One row per | Contents |
|---|---|---|
| `gap_fill.csv` | gap case (24) | `situation`, `method`, `estimate` (µg/m³), `pi_low`/`pi_high` (empirical 95% interval, D71), `years_monitored` (any AQMN tube), `usable_years_in_model`, `only_2022` and `nearby_comparison` (nearby-sites average, shown for 2022-only stations, not the estimate), `n_instation_tubes` and `instation_no2_mean` (D31 rules 2–3), `rail_contribution` = in-station mean − estimate with `rail_low`/`rail_high`, `rail_interval_crosses_zero`, `flags`. |
| `interval_errors.csv` | winning method | Number of inner-loop errors and their 2.5% / 97.5% quantiles (error = estimate − tube) used for the intervals. |

### `year_shift_situation1.csv`, `year_effects_all_rows.csv` (D96, added after the main results)
Made by `R/21_gap_fill_year_shift.R`. A comparison for the 4 situation 1 gaps, not the
official estimate: the station's other years adjusted by the year shift (D94), with year
effects from `lm(bg_no2 ~ factor(station_code) + factor(year))` on all 284 model rows.
**No prediction interval**: the method has no inner loop.

| File | One row per | Contents |
|---|---|---|
| `year_shift_situation1.csv` | situation 1 gap (4) | `model_years`, `official_estimate` (= `gap_fill.csv`), `station_years_estimate`, `year_adjustment`, `year_shift_estimate`, `instation_no2_mean`, `rail_contribution_official`, `rail_contribution_year_shift` (point values), `interval` (none). |
| `year_effects_all_rows.csv` | year | `effect_vs_2022` and `effect_centred` (µg/m³), `n_rows`. |
