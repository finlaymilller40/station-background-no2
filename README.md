# Estimating station background NO₂ when the background tube is missing

How well a missing station background NO₂ diffusion tube in RSSB's Air Quality Monitoring Network (AQMN) can be estimated, and by which method.

Independent analysis of public RSSB data; not affiliated with RSSB.

## Summary

The rail contribution at an in-station tube is that tube minus the station background tube. If the background tube is missing, or has under three months of data, that year has no rail contribution. This applies to 24 station-years in 2022–2025.

**Planned analysis.** Six methods were tested on 284 station-years at 101 stations, by hiding real background tubes. Where a station has other usable years, their mean came within 2.0 µg/m³ on average. Where it has none, no method beat the mean of all stations (5.2 µg/m³). Nearby monitoring sites and Defra's background map read 8.2 to 9.6 µg/m³ below the tubes on average.

**Further investigation (added after the main results).** The background tubes fell across the network by about 0.7 µg/m³ a year. Adjusting the station's other years for this lowered the error to 1.9 µg/m³. It gave no gain for stations with no usable years.

## Key findings

| Situation | Method | MAE, µg/m³ (95% range) | Within ±5 µg/m³ |
|---|---|---|---|
| 1: station has other usable years (248 station-years, 65 stations) | Station's other years (planned winner) | 2.0 (1.7–2.4) | 92% |
| 1: same rows | Station's other years, year-adjusted (added after the main results) | 1.9 (1.6–2.2) | 93% |
| 2: station has no usable years (284 station-years, 101 stations) | Average station (planned winner) | 5.2 (4.4–6.1) | 58% |

MAE is the mean absolute error. Ranges are 95% station-bootstrap intervals.

![Mean absolute error with 95% range for each of the six planned methods, in each situation. The winner in each situation is filled.](report/figures/fig1_mae.png)

## What the analysis suggests

1. Where a station has other usable years, their mean appears to be a close stand-in for a missing year. Adjusting it for the network-wide year effect appears to reduce the error a little further.
2. The background tubes share a year-to-year movement across the network. None of the inputs tested explains it at single stations.
3. For a station with no usable years, none of the sources tested improved on the network mean. The nearby sites and the map sit well below the tubes, which suggests the tubes measure a more locally influenced level.
4. For such stations the 95% interval (width 26.0 µg/m³) is wider than a typical rail contribution, so their implied rail contributions are indicative only.

## Limitations

- The dataset is small (101 stations, at most 4 years each) and from one network; every score comes from cross-validation within it.
- Stations with a single usable year behave differently, and this is unexplained.
- A single nationwide year shift under-corrects London, where the tubes fell faster.
- Taxi, bus and road inputs are fixed snapshots, so local changes around a station cannot be detected.
- The largest year-to-year misses remain unexplained.

## Documents

- [Technical note (PDF, 5 pages)](report/technical_note.pdf)
- [Decision log](DECISIONS.md)

## How it was done

Six methods were compared, from simplest to most complex: the average of all stations, the station's own other years, the average of nearby monitoring sites, the Defra background map, the map scaled to the tubes, and a mixed-effects model choosing up to 3 of 8 local predictors (traffic, bus stops, taxi ranks, footfall and others). Each was tested by hiding whole groups of stations (10 groups, repeated 5 times), building the method on the rest and scoring it on the hidden tubes, with the model's predictors chosen inside the training data only. The rule for picking a winner (the simplest method not clearly worse than the best) was fixed before the results were seen. After the main results, a year shift and the lowest-error model (instead of the one-SE rule) were added as checks, on the same hidden rows; they do not change the winners.

## Repository map

```
R/                 numbered scripts, run in order (01-12 build the dataset, 13-18 the planned analysis,
                   19-22 the further investigation added after the main results)
data/raw/          committed extracts of each source, with manifests and checksums (large downloads not in git)
data/processed/    the built tables; station_year.csv is the analysis dataset
results/stage2/    test scores, winner, checks and predictions; year_shift/, min_error_model/ and
                   year_trend/ hold the further investigation
results/gap_fill/  the 24 filled gaps with intervals and flags, and the year-shifted comparison
report/            technical note (Quarto source and PDF) and the README figure
DECISIONS.md       decision log
```

## Reproduce

Requirements: R 4.5.1 (the version in `renv.lock`), and the system libraries GDAL, GEOS and PROJ (for `sf`) and poppler (for `pdftools`). On macOS and Windows the CRAN binaries include them; on Linux install them first (e.g. `libgdal-dev libgeos-dev libproj-dev libpoppler-cpp-dev`). `R/01` needs the two RSSB report PDFs, which are not in git: `data/raw/rssb/README.md` gives the download links and checksums. Every later step runs from the committed extracts.

Run from the project root:

```r
renv::restore()
source("R/01_extract_aqmn_tubes.R")   # -> data/processed/aqmn_tubes.csv (needs the RSSB PDFs, not in git: data/raw/rssb/README.md)
source("R/02_validate_aqmn_tubes.R")  # -> data/processed/validation_aqmn_tubes.txt
source("R/03_download_naptan.R")      # no-op: uses the committed NaPTAN snapshot extracts
source("R/04_station_locations.R")    # -> data/processed/stations.csv
source("R/05_download_openair.R")     # no-op: uses the committed openair snapshot (built without WAQN, D22)
source("R/06_standin_sites.R")        # -> data/processed/standin_sites.csv
source("R/07_download_defra_maps.R")  # no-op: uses the committed Defra map extract
source("R/07b_check_defra_maps.R")    # checks the full map downloads (only after R/07 downloads)
source("R/08_defra_background.R")     # -> data/processed/defra_background.csv
source("R/09_download_osm_taxi.R")    # no-op: uses the committed OSM taxi-rank snapshots (300 m, 500 m)
source("R/10_download_traffic.R")     # no-op: uses the committed DfT and OS road extracts
source("R/11_station_covariates.R")   # -> data/processed/station_covariates.csv
source("R/11b_download_station_usage.R") # no-op: uses the committed ORR station usage extract
source("R/12_assemble_station_year.R") # -> data/processed/station_year.csv (one row per station-year)
# R/13_stage2_functions.R holds the Stage 2 functions; R/14-R/22 load it themselves
source("R/14_stage2_testing.R")       # Stage 2 testing, 3 variants; about 15 min on 8 cores
source("R/15_stage2_final_model.R")   # -> results/stage2/ final model, drop-one, few-sites and Riley checks
source("R/16_stage2_results.R")       # -> results/stage2/ scores, winner and checks
source("R/17_stage2_combined_method.R") # -> results/stage2/combined_method/ (D89, added after the main results)
source("R/18_gap_fill.R")               # -> results/gap_fill/ (D90: the 24 gap cases filled)
source("R/19_stage2_year_shift.R")      # -> results/stage2/year_shift/ (D94, added after the main results)
source("R/20_stage2_min_error_model.R") # -> results/stage2/min_error_model/ (D95, added after the main results)
source("R/21_gap_fill_year_shift.R")    # -> results/gap_fill/year_shift_situation1.csv (D96, added after the main results)
source("R/22_stage2_year_trend.R")      # -> results/stage2/year_trend/ (D97, added after the main results)
```

Figure 1 for this README: `Rscript report/figures.R`. To re-render the technical note (needs [Quarto](https://quarto.org); it uses the bundled Typst engine, no LaTeX):

```bash
cd report && quarto render technical_note.qmd
```

<details>
<summary>Refresh settings and environment variables</summary>

Run from the project root. `R/03` downloads a new NaPTAN snapshot only if `NAPTAN_REFRESH=true` is set (about 700 MB, and the XML scan takes up to an hour); otherwise later steps use the snapshot committed in `data/raw/naptan/`. `R/05` downloads openair data only if `OPENAIR_REFRESH=true` (or no snapshot exists); it needs AURN, SAQN and AQE to respond. The committed snapshot (2026-12-14) was built without the Welsh network (WAQN), whose server returned errors: `OPENAIR_SKIP_SOURCES=waqn`, recorded in the manifest (DECISIONS D22). `R/06` flags rows for the 5 stations in Wales. `R/07` downloads the Defra background maps (60 files, about 310 MB, to `data/raw/defra_maps/full/`, not committed) only if `DEFRA_MAPS_REFRESH=true` or no extract exists; an interrupted download resumes, fetching only missing files. `R/07b` then checks every downloaded file is real data and stops if any fails or is missing; on a clean clone, with no full downloads, it has nothing to check and does nothing. `R/09` queries OpenStreetMap again only if `OSM_REFRESH=true` (each snapshot is fetched only if missing); `R/10` downloads DfT traffic counts and OS Open Roads (about 1 GB, to `data/raw/traffic/full/`, not committed) only if `TRAFFIC_REFRESH=true` or its extracts are missing. `R/11b` downloads ORR's station usage table (1.6 MB, to `data/raw/orr/full/`, not committed) only if `ORR_REFRESH=true` or its extract is missing. `R/14` and `R/15` use all but 2 cores (set `STAGE2_CORES` to change); `R/14` logs each finished round and runs the variants in `STAGE2_VARIANTS` (default `main,500m,pcm`). `STAGE2_DRY_RUN=true` runs a quick check of R/14-R/16 (1 repeat, main variant, 200 bootstrap resamples) into `results/stage2/dry_run/`, which is not committed. `STAGE2_OUT=dir` makes R/14 write elsewhere, for reproducibility checks. See `data/README.md` for columns and sources, and `DECISIONS.md` for choices made.

</details>

## Data sources and credits

- **RSSB**: AQMN annual reports 2022–2023 and 2024–2025 (tube data).
- **Office of Rail and Road**: estimates of station usage (footfall); OGL v3.0.
- **Defra**: LAQM background maps and PCM modelled NO₂, © Crown copyright; OGL v3.0.
- **AURN, Scottish Air Quality and Air Quality England**: monitoring data via openair (Carslaw & Ropkins 2012); AURN and Scottish data OGL v3.0, AQE terms unconfirmed.
- **Department for Transport**: NaPTAN and road traffic counts; OGL v3.0.
- **Ordnance Survey**: OS Open Roads; contains OS data © Crown copyright and database right 2026; OGL v3.0.
- **OpenStreetMap**: taxi ranks, © OpenStreetMap contributors, ODbL 1.0 (the derived taxi-rank counts are share-alike).

Full attribution lines and licence terms are in [data/README.md](data/README.md#data-sources-and-credits).

## Licence and authorship

Code: MIT ([LICENSE](LICENSE)). Data remain under their own licences (above).

Analysis designed and decided by Finlay Miller; code written with Claude Code. Every decision and its reasoning is in [DECISIONS.md](DECISIONS.md).
