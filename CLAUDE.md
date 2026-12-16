# Project: Estimating station background NO2 when the background tube is missing

## Purpose
RSSB's Air Quality Monitoring Network (AQMN) places a "background" diffusion tube just
outside each monitored station. The "rail contribution" at each in-station location is
that tube minus the station's background tube. Some stations have no usable background
tube (e.g. flag d, London Liverpool Street, Sunderland), and some station-years have a
failed or low-capture one.

Question: when a station's background tube is missing or unusable, how accurately can
it be estimated from independent sources, and when does each estimate work or fail?

Context: RSSB annualises a tube with at least 3 months of data in a year, and leaves a
year with less than 3 months unestimated. This study asks how best to fill those empty
years (and stations with no background tube at all).

## Working rules
- R only, with renv. Scripts in R/, numbered in run order. Raw inputs in data/raw/
  (never edited); outputs in data/processed/.
- Before any methodological or design choice, give me the options and trade-offs and
  wait for my decision. Log every decision in DECISIONS.md.
- Everything reproducible from a clean clone. Large downloads stay out of git with
  checksums in a manifest; small committed extracts are what later scripts read.
- Never call quit() in scripts. Keep README.md (run order) and data/README.md
  (every file and column) up to date with each step.
- Explain results to me in plain language.

## Stage 1: build the dataset

Step 1 - AQMN tube tables (DONE). data/processed/aqmn_tubes.csv: one row per tube per
year 2022-2025, from both annual reports, with harmonised flags, is_background (from
bold), and rail_contribution_status. Validation results are in
data/processed/validation_aqmn_tubes.txt. The 20 spot-check rows were checked
against the PDFs by hand (2026-12-14): all 20 match (D2).

Step 2 - Station locations (DONE). data/processed/stations.csv: 117 stations from
NaPTAN (frozen snapshot), 5 tube prefixes corrected to real CRS codes, station point =
mean of NaPTAN entrances (station point for the 8 without entrances).

Step 3 - Stand-in monitoring sites (DONE, WITHOUT WAQN). R/05 and R/06 select,
per station-year, up to the nearest 4 qualifying background sites (urban background,
suburban, rural) with >=85% data capture within 80 km, from AURN, SAQN, WAQN and AQE.
Where fewer than 2 qualify, flagged sites 80-150 km away are added, up to 4 in total
(D14, D15). A minimum of 2 is not guaranteed. Built 2026-12-14 without the Welsh
network (WAQN), whose data returned server errors (D22, superseding D13 for WAQN only):
recorded in the manifest, and rows for the 5 Welsh stations have waqn_unavailable = TRUE.
If WAQN comes back, rebuild with OPENAIR_REFRESH=true.

Step 4 - Defra background maps (DONE). data/processed/defra_background.csv: LAQM
2021-based (main) and PCM year-specific NO2 for each station's 1 km square and 3x3
mean (all-year squares only), plus NOx sector values incl. rail and road in-square.

Step 5 - Local covariates (DONE). Around each station point, at 100 m and 300 m
(standard land use regression buffer sizes; D23), plus 500 m for Stage 2 check viii (D78):
- Bus/coach stops: active NaPTAN BCT, BCS, BCQ (D24).
- Taxi ranks: OpenStreetMap amenity=taxi, excluding office/shop-tagged features,
  as counts and present/absent (D28; NaPTAN taxi ranks were unusable).
- Road traffic: traffic load (DfT AADF x OS Open Roads length) on major roads,
  with nearest major road flow and distance as a cross-check (D25-D27).
Output: data/processed/station_covariates.csv (one row per station-year).

Step 6 - Assemble (DONE). data/processed/station_year.csv: one row per station-year
(320) with the background tube value, flags and bg_status (usable / low_capture /
absent_flag_d / absent_other), is_gap_case (24), in-station NO2 count/mean/max
(D31), stand-in sites ranks 1-4 with mean distances to the nearest 2/3/4 within the
rules, the nearby-sites average (baseline_no2, baseline_mean_dist_km; D41), Defra
values, covariates (D29-D32) and station footfall (D65): ORR Estimates of station
usage, entries + exits, calendar year Y matched to ORR year April Y to March Y+1;
all 117 stations matched (R/11b, data/raw/orr/).

## Stage 2: analysis (design agreed 2026-12-15; D55-D87)
Status: built (R/13-R/16) and run in full; results in results/stage2/ (see its
README). Applied to the 24 gap cases (D40, D90): DONE, R/18, results/gap_fill/.
Earlier design (D33-D54, superseded): results removed 2026-12-16; in git history (commit 74fc1fc and earlier).
Added after seeing the results (D89, situation 2 only, outside the winner rule):
"nearby sites unless busy" (R/17, results/stage2/combined_method/).
Also added after the results (D94, both situations, outside the winner rule): a year-shift
adjustment (R/19, results/stage2/year_shift/); D95, the lowest-error model instead of the
one-SE rule (R/20, results/stage2/min_error_model/); D96, year-shifted comparison for the 4
situation 1 gaps (R/21, results/gap_fill/); D97, descriptive year-trend tables (R/22,
results/stage2/year_trend/).

Question (D55, D70): when a station's background tube is missing, or has less than
3 months of data in a year (so RSSB cannot annualise it), the year is left empty. How well can that year
be estimated, and by which method? Two situations, tested equally:
(1) the station has other usable years; (2) a new station with none.

Methods (D56-D61). Each makes its own estimate; all are scored on exactly the same
hidden rows.
1. Average station: mean bg_no2 of the training rows. The baseline a model must beat
   (climatology; Rasp et al. 2020, WeatherBench).
2. Station's other years: mean of that station's other usable years in training.
   Situation 1 only. Persistence (Rasp et al. 2020); NO2 spatial contrasts are
   stable over years (Cesaroni et al. 2012).
3. Nearby sites: baseline_no2 as is (TG22 para 7.65; site rules from TG22 Box 7-9).
4. Defra map: laqm_no2 as is (TG22 paras 7.65, 7.73).
5. Adjusted map: laqm_no2 x (mean bg_no2 / mean laqm_no2), ratio from training rows
   only (Marner 2016, Air Quality Consultants; TG22 para 7.73).
6. Mixed-effects model: lme4::lmer, REML, bg_no2 ~ selected predictors +
   (1 | station_code); intercept and station random intercept always in. Land use
   regression structure (ESCAPE: Beelen 2013, Wang 2014); random effect per location
   (Kerckhoffs et al. 2022). Unseen stations predicted at population level.

Model candidates (D62, D63), all at 300 m where buffered:
  (a) laqm_no2; (b) baseline_no2; (c) traffic_load_300m, log(x+1);
  (d) nearest_major_road_m, log; (e) n_bus_300m, log(x+1); (f) n_taxi_300m,
  log(x+1); (g) baseline_mean_dist_km, log, only once (b) is in the model;
  (h) footfall_entries_exits, log.
Not candidates: 100 m versions, nearest_major_road_aadf, taxi yes/no; land use,
population density, car parks, weather, tube position (reasons in D64).

Details settled 2026-12-15 (D70-D87): empirical prediction intervals from inner-loop
errors, analytic ones for the model alongside (D71); station-level SE in the one-SE
rule (D72); seeds as D50 (D74); final model = the same selection on all 284 rows; winner
rule fixed in advance on the simplicity order 1-6 above, correlation always reported
with the winner (D75); rows with <2 nearby sites scored separately (D76); 500 m data
from a second OSM snapshot (D78); rail-contribution check in ug/m3 and as a share
(D80); rail-leakage check folded into check (v) (D83); TG22 = v2.0, May 2025 (D84).

Selection (D66): forward step-by-step, at most 3 predictors (Riley et al. sample
size with ~101 stations). Path of best models with 0-3 predictors by inner
cross-validated MAE; choose the smallest within one standard error of the best
(one-SE rule; Hastie, Tibshirani & Friedman). Separately for each situation.
Transforms fixed; centring and scaling fitted on training rows only.

Testing (D67): nested cross-validation grouped by station: 10 outer station groups,
5 inner, 5 repeats, recorded seeds. Situation 1 hides one year at stations with
other years (248 rows, 65 stations); situation 2 hides whole stations (284 rows,
101 stations). Rows: usable background tubes, full-year and annualised; excluding
flag c, the 24 gap cases and rows with fewer than 2 qualifying sites (D37).

Scores (D68): bias, MAE, share within +/-5 ug/m3, correlation, each with a
1,000-sample station-level bootstrap 95% interval, plus intervals on each method's
difference from the model.

Checks (D69): (i) drop-one importance on the selected model; (ii) how often each
candidate is picked and at which step; (iii) 95% prediction interval coverage;
(iv) what the background error means for published rail contributions; (v) biggest
errors by station; (vi) 2022-only vs long-running stations; (vii) annualised vs
full-year rows; (viii) 500 m traffic, bus and taxi instead of 300 m; (ix) PCM map
instead of LAQM; (x) Riley minimum sample size with pmsampsize.

Final step (D40): apply the winner to the 24 gap cases (4 situation 1, 20 situation
2), with uncertainty ranges carried through to the rail contribution.

Output: a short plain-English technical note with a few clear figures.
