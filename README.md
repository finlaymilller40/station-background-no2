# Estimating missing background NO₂ at railway stations in Great Britain

An independent analysis of the RSSB Air Quality Monitoring Network, 2022–2025.

Author: Finlay Miller · This project uses publicly available data and is not affiliated with RSSB.

**[Technical note](report/technical_note.pdf)** · **[Full analysis](ANALYSIS.md)** · **[Decision log](DECISIONS.md)** · **[Results](results/)** · **[How to reproduce](#how-to-reproduce)**

Between 2022 and 2025, missing or incomplete background measurements meant that the Rail Safety and Standards Board (RSSB) did not report rail contributions to NO₂ for 24 station-years at 16 stations. A rail contribution is calculated by subtracting the background concentration outside a station from measurements inside it. This project tests whether the missing background values can be estimated reliably, using a station's own readings from other years, national monitoring sites, Defra background maps and the transport activity around each station.

Testing against known measurements showed that a station's own readings from other years gave close estimates. For stations without any usable readings, none of the methods tested improved on the network average, and the estimates were too uncertain to support a reliable rail contribution.

## Contents

- [Key findings](#key-findings)
- [Background](#background)
- [Data](#data)
- [Methodology](#methodology)
- [What the results mean for rail contributions](#what-the-results-mean-for-rail-contributions)
- [Limitations and future work](#limitations-and-future-work)
- [Full analysis and outputs](#full-analysis-and-outputs)
- [Repository structure](#repository-structure)
- [How to reproduce](#how-to-reproduce)
- [Tools](#tools)
- [Credits, licence and authorship](#credits-licence-and-authorship)

## Key findings

| Situation | Best planned method | MAE (95% CI) | Within ±5 µg/m³ | Rail contributions that would change sign |
|---|---|---|---|---|
| Station has other usable years | Mean of the station's other years | 2.03 µg/m³ (1.72–2.35) | 92% | 4% |
| Station has no usable years | Network average | 5.20 µg/m³ (4.44–6.07) | 58% | 13% |

- **A station's own history was the strongest guide.** None of the other methods in the planned comparison clearly improved on the mean of a station's other usable years.
- **The standard background estimates read low.** Nearby national monitoring sites and the Defra background map read 8.2 to 9.6 µg/m³ below the station background tubes on average.
- **Allowing for the yearly decline helped slightly.** An exploratory adjustment for the network-wide trend lowered the error from 2.03 to 1.88 µg/m³ for stations with history.
- **In practice, few gaps can be filled reliably.** Only 4 of the 24 gaps have usable history, and only one of those (Glasgow Queen Street, 2024) has an in-station tube from which a rail contribution can be calculated. The other 20 can be estimated only indicatively.

*MAE is the mean absolute error, the typical size of an estimate's error. CI is a 95% confidence interval from resampling stations. ±5 µg/m³ is a practical tolerance set in the design, not an external standard.*

<img src="report/figures/fig_map.png" alt="Map of Great Britain showing the 117 AQMN stations, with the 16 stations that have a gap filled in black." width="480">

*Figure 1. The 117 stations in the RSSB Air Quality Monitoring Network, 2022–2025. The 16 stations with at least one gap (a missing background tube, or one with under three months of data) are filled in black. Gap stations are spread across the network, from Glasgow Queen Street and Haymarket in Scotland to London Euston, London Liverpool Street and Penzance. The grey background is every bus and coach stop in NaPTAN, drawn to show the outline of Great Britain.*

![Mean absolute error with 95% confidence interval for each of the six methods, in each situation; the winner is filled.](report/figures/fig1_mae.png)

*Figure 2. Mean absolute error (MAE) of each method, with its 95% confidence interval, for a station with other usable years (situation 1) and one with none (situation 2). The filled point is each situation's best planned method. With history, the station's own other years (and the model, which in practice did the same) were far closer than any outside source; without it, nothing beat the network average.*

## Background

Each AQMN station has a background tube, placed outside the station and away from immediate emission sources as far as possible. When this tube is missing, or has under three months of data in a year, RSSB does not report a rail contribution for that station-year.

The 24 gaps fall into two situations, which need different approaches. In 4 cases the station has other years with a usable background tube (situation 1). In the other 20 it has none (situation 2).

## Data

| Source | Used for |
|---|---|
| [RSSB AQMN annual reports, 2022–2023 and 2024–2025](https://www.rssb.co.uk/sustainability/clean-air/air-quality-monitoring-for-the-rail-industry/stations-air-quality-monitoring-network) | Background and in-station tube values at 117 stations |
| [AURN](https://uk-air.defra.gov.uk/networks/network-info?view=aurn), [Scottish Air Quality](https://www.scottishairquality.scot/) and [Air Quality England](https://www.airqualityengland.co.uk/), via [openair](https://openair-project.github.io/book/) | Nearby monitoring-site averages |
| [Defra LAQM background maps](https://uk-air.defra.gov.uk/data/laqm-background-home) and [PCM](https://uk-air.defra.gov.uk/data/pcm-data) | Map values for each station's 1 km square |
| [DfT traffic counts](https://roadtraffic.dft.gov.uk/downloads) on [OS Open Roads](https://osdatahub.os.uk/downloads/open/OpenRoads) | Traffic within 300 m and distance to major roads |
| [NaPTAN](https://beta-naptan.dft.gov.uk/) and [OpenStreetMap](https://www.openstreetmap.org/) | Bus stops and taxi ranks within 300 m |
| [ORR station usage estimates](https://dataportal.orr.gov.uk/statistics/usage/estimates-of-station-usage/) | Station footfall |

## Methodology

Five baseline methods were compared:

- the network average;
- the mean of the station's other years;
- the average of nearby national monitoring sites;
- the Defra background map;
- the map scaled to the tubes.

A linear mixed-effects regression model was then built to test whether local transport characteristics (traffic, road distance, bus stops, taxi ranks and footfall), together with the map and nearby sites, explained differences between stations. It allowed up to 3 predictors, selected using training data only.

Methods were evaluated using repeated cross-validation designed to reproduce the two real-world situations:

- **With historical measurements:** individual years were withheld while the station's other observations were retained (248 station-years at 65 stations).
- **Without historical measurements:** entire stations were withheld (284 station-years at 101 stations).

Both procedures were repeated five times with different station groupings. The rule for choosing the best method was set before any results were seen: a more complex method had to be clearly more accurate than a simpler one.

Further checks were added after the main results. They looked at stations with only one usable year, the year-to-year trend, an adjustment for that trend, and the model without its cautious selection rule. They are reported separately and do not change the main results.

## What the results mean for rail contributions

For stations with history, the mean of their other years performed as well as the model, which in practice estimated only each station's own level. For stations without history, no local predictor improved accuracy enough to be retained, and no method improved on the network average.

Translating the errors into rail-contribution terms shows the practical difference. With history, using the estimate would change rail contributions by a median of 1.4 µg/m³, against a median published contribution of 12.2 µg/m³. Without history, the median change is 4.1 µg/m³ against 11.5 µg/m³, and about one rail contribution in eight would change sign.

Background tubes fell by about 0.7 µg/m³ a year across the network, and faster in London. Averaging a station's other years therefore reads slightly low for early years and high for late ones. Adjusting for the trend largely removed this year-specific bias.

At stations with only one usable year, the network average overestimated background NO₂ by about 7 µg/m³. Eight of the 20 gaps without usable history occur at stations monitored only in 2022. Their estimates are flagged because they may be subject to a similar bias.

![Situation 1 bias by withheld year, with 95% confidence intervals, for the planned method and the year-adjusted method.](report/figures/fig_year_bias.png)

*Figure 3. Bias (mean of estimate minus tube) for stations with history, by the year withheld, with 95% confidence intervals. The planned method (the station's other years, filled) reads low when an early year is withheld and high when a late one is, because background tubes fell across the network. The year-adjusted method (open) brings every year close to zero.*

Taken together, the results suggest that the value of an estimated background depends mainly on whether the station has its own measurements from other years. Where it does, a missing year can be estimated with relatively small errors. Where it does not, the external sources tested here recovered little station-specific information.

## Limitations and future work

- The dataset is small (101 stations, at most 4 years each) and from one network, with no independent data for validation.
- The stations needing estimates may differ systematically from those used for testing. Stations with one usable year behaved differently, for reasons that remain unexplained, and 8 of the gaps without history are at stations monitored only in 2022.
- A single national trend appears to under-correct London.
- Local transport inputs are single snapshots, so changes over time could not be tested.

With more data, natural next steps would be:

- testing the trend adjustment as a planned method;
- estimating regional trends;
- testing station characteristics such as station type and urban density;
- validating on independent tubes.

## Full analysis and outputs

- **Full analysis:** method choices, predictor reasoning, testing design and all results. [ANALYSIS.md](ANALYSIS.md)
- **Technical note:** a 5-page summary. [report/technical_note.pdf](report/technical_note.pdf)
- **Decision log:** every design choice, with its reasoning. [DECISIONS.md](DECISIONS.md)
- **Gap estimates:** [results/gap_fill/](results/gap_fill/)

## Repository structure

```
R/                 numbered scripts, run in order (01-12 build the dataset, 13-18 the planned analysis,
                   19-22 the further investigation added after the main results)
data/raw/          committed extracts of each source, with manifests and checksums (large downloads not in git)
data/processed/    the built tables; station_year.csv is the analysis dataset
results/stage2/    test scores, winner, checks and predictions; year_shift/, min_error_model/ and
                   year_trend/ hold the further investigation
results/gap_fill/  the 24 filled gaps with intervals and flags, and the year-shifted comparison
report/            technical note (Quarto source and PDF), figures for the note, README and ANALYSIS,
                   and the script that writes the ANALYSIS tables
ANALYSIS.md        full analysis: method choices, predictor reasoning, testing design and all results
DECISIONS.md       decision log
```

## How to reproduce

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

Figures for this README and ANALYSIS.md: `Rscript report/figures.R`. Tables 1 and 2 of ANALYSIS.md: `Rscript report/md_tables.R`. To re-render the technical note (needs [Quarto](https://quarto.org); it uses the bundled Typst engine, no LaTeX):

```bash
cd report && quarto render technical_note.qmd
```

<details>
<summary>Refresh settings and environment variables</summary>

Run from the project root. `R/03` downloads a new NaPTAN snapshot only if `NAPTAN_REFRESH=true` is set (about 700 MB, and the XML scan takes up to an hour); otherwise later steps use the snapshot committed in `data/raw/naptan/`. `R/05` downloads openair data only if `OPENAIR_REFRESH=true` (or no snapshot exists); it needs AURN, SAQN and AQE to respond. The committed snapshot (2026-12-14) was built without the Welsh network (WAQN), whose server returned errors: `OPENAIR_SKIP_SOURCES=waqn`, recorded in the manifest (DECISIONS D22). `R/06` flags rows for the 5 stations in Wales. `R/07` downloads the Defra background maps (60 files, about 310 MB, to `data/raw/defra_maps/full/`, not committed) only if `DEFRA_MAPS_REFRESH=true` or no extract exists; an interrupted download resumes, fetching only missing files. `R/07b` then checks every downloaded file is real data and stops if any fails or is missing; on a clean clone, with no full downloads, it has nothing to check and does nothing. `R/09` queries OpenStreetMap again only if `OSM_REFRESH=true` (each snapshot is fetched only if missing); `R/10` downloads DfT traffic counts and OS Open Roads (about 1 GB, to `data/raw/traffic/full/`, not committed) only if `TRAFFIC_REFRESH=true` or its extracts are missing. `R/11b` downloads ORR's station usage table (1.6 MB, to `data/raw/orr/full/`, not committed) only if `ORR_REFRESH=true` or its extract is missing. `R/14` and `R/15` use all but 2 cores (set `STAGE2_CORES` to change); `R/14` logs each finished round and runs the variants in `STAGE2_VARIANTS` (default `main,500m,pcm`). `STAGE2_DRY_RUN=true` runs a quick check of R/14-R/16 (1 repeat, main variant, 200 bootstrap resamples) into `results/stage2/dry_run/`, which is not committed. `STAGE2_OUT=dir` makes R/14 write elsewhere, for reproducibility checks. See `data/README.md` for columns and sources, and `DECISIONS.md` for choices made.

</details>

## Tools

R 4.5.1, lme4, openair, sf, ggplot2, renv, Quarto.

## Credits, licence and authorship

- **RSSB**: AQMN annual reports 2022–2023 and 2024–2025 (tube data).
- **Office of Rail and Road**: estimates of station usage (footfall); OGL v3.0.
- **Defra**: LAQM background maps and PCM modelled NO₂, © Crown copyright; OGL v3.0.
- **AURN, Scottish Air Quality and Air Quality England**: monitoring data via openair (Carslaw & Ropkins 2012); AURN and Scottish data OGL v3.0, AQE terms unconfirmed.
- **Department for Transport**: NaPTAN and road traffic counts; OGL v3.0.
- **Ordnance Survey**: OS Open Roads; contains OS data © Crown copyright and database right 2026; OGL v3.0.
- **OpenStreetMap**: taxi ranks, © OpenStreetMap contributors, ODbL 1.0 (the derived taxi-rank counts are share-alike).

Full attribution lines and licence terms are in [data/README.md](data/README.md#data-sources-and-credits).

Code: MIT ([LICENSE](LICENSE)). Data remain under their own licences (above).

Analysis designed and decided by Finlay Miller; code written with Claude Code. Every decision and its reasoning is in [DECISIONS.md](DECISIONS.md).

Contact: finlaymiller@outlook.com
