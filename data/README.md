# Data README

Run the scripts in `R/` in numeric order from the project root, after `renv::restore()`.
Files in `data/raw/` are never edited.

## Raw inputs

| File | Source | Used by |
|---|---|---|
| `raw/rssb/AQMN-2022-2023-Annual-Report.pdf` | **Not in git** (see `raw/rssb/README.md`). RSSB Air Quality Monitoring Network annual report 2022–2023. Table 10 (Appendix D), PDF pages 53–86 | `R/01` |
| `raw/rssb/AQMN-2024-2025-Annual-Report.pdf` | **Not in git**. RSSB AQMN annual report 2024–2025. Table C1 (Appendix C), PDF pages 78–102 | `R/01` |
| `raw/rssb/bias_adjustment_factors.csv` | Committed. Bias-adjustment intercept (µg/m³) and slope factor for each year, transcribed by hand from the RSSB reports (2024–2025 report PDF pages 76–77; 2022 and 2023 also 2022–2023 report PDF page 51), with source page; slopes as printed. Columns: `year`, `intercept_ugm3`, `slope_factor` (none stated for 2022), `source_report`, `pdf_page`, `printed_page`, `note` | `R/22` |
| `raw/rssb/README.md` | Titles, dates, source and SHA-256 of the two reports, and how to place them for `R/01` | — |

| File | Source | Used by |
|---|---|---|
| `raw/naptan/NaPTAN.xml`, `raw/naptan/Stops.csv` | DfT NaPTAN API, https://naptan.api.dft.gov.uk/ (Open Government Licence v3.0). Full snapshot; **not in git** (580 MB and 100 MB) | `R/03` |
| `raw/naptan/manifest.csv` | Download time (UTC), URL, size and SHA-256 of the two files above. Snapshot of 2026-12-13 | `R/03` |
| `raw/naptan/naptan_rail_stations.csv.gz` | Extract: every NaPTAN stop with a CRS code (all are rail stations, stop type RLY), with ATCO code, CRS, TIPLOC, names, status and coordinates. CRS comes from the XML; coordinates from the CSV | `R/04` |
| `raw/naptan/naptan_stops_extract.csv.gz` | Extract: rail station entrances (RSE) and all bus, coach and taxi stop types (BCT, BCS, BCQ, BST, BCE, TXR, STR), with status and coordinates | `R/04`, `R/11` |

The openair snapshot (2026-12-14) was built **without the Welsh network (WAQN)**, whose server returned errors (DECISIONS D22); the manifest records this.

| File | Source | Used by |
|---|---|---|
| `raw/openair/openair_meta_no2.csv.gz` | openair `importMeta(all = TRUE)`, NO2 rows, networks AURN, SAQN, WAQN, AQE (WAQN may be skipped, D22): site code, name, type, coordinates, dates, ratified-to date | `R/06` |
| `raw/openair/openair_annual_no2.csv.gz` | openair `importUKAQ(data_type = "annual")`: annual mean NO2 (µg/m³) and data capture (fraction), 2022–2025 | `R/06` |
| `raw/openair/manifest.csv` | openair version, download time, networks included, `networks_skipped` (D22) | `R/05` |

| File | Source | Used by |
|---|---|---|
| `raw/defra_maps/full/laqm2021_<pollutant>_<region>_<year>.csv` | Defra LAQM background maps, base year 2021 (projections), https://uk-air.defra.gov.uk/data/laqm-background-maps?year=2021 (Crown copyright, Open Government Licence v3.0). 56 files: NO2 and NOx × 7 regions (East of England, Greater London, Midlands, Northern England, Scotland, Southern England, Wales; no Northern Ireland) × 2022–2025. 1 km squares, five header lines, then `Local_Auth_Code, x, y, geo_area, EU_zone_agglom_01` and the values: `Total_NO2_YY` for NO2; for NOx, `Total_NOx_YY` and 20 source-sector columns: nine sectors split into `_in` (emitted inside the square) and `_out` (from outside it), plus `Point_Sources` and `Rural`. Squares on council or regional boundaries appear more than once with identical values. **Not in git** (about 330 MB with the PCM files) | `R/07`, `R/07b` |
| `raw/defra_maps/full/pcm_no2_<year>.csv`, 2022–2024 | Defra PCM modelled annual mean NO2 for each actual year, 1 km squares, UK-AIR https://uk-air.defra.gov.uk/data/pcm-data. Columns `gridcode, x, y, no2<year>`; 254,905 squares. **Not in git** | `R/07`, `R/07b` |
| `raw/defra_maps/full/pcm_no2_2025.zip` | PCM modelled annual mean NO2 2025 as a shapefile, GOV.UK (published 2026-10-09). Fields `CENTER_X`, `CENTER_Y` (square centre, BNG) and `BAND_1` (NO2, µg/m³); 412,483 squares, more than the 2022–2024 files cover. Unzipped by `R/07` to `data/interim/defra_maps/pcm_no2_2025/` (outside `data/raw/`; not in git). **Not in git** | `R/07`, `R/07b` |
| `raw/defra_maps/manifest.csv` | URL, download time (UTC), size and SHA-256 of each of the 60 files above | `R/07` |
| `raw/defra_maps/defra_maps_extract.csv.gz` | Committed extract of the files above: every 1 km square in the 5 × 5 block around each station's square (D21). Long format: `map` (`laqm2021` or `pcm`), `year`, `x`, `y` (square centre, BNG metres), `variable` (`<pollutant>_<map column without year suffix>`, e.g. `no2_Total_NO2`, `nox_Rail_in`), `value` (µg/m³; NOx values are NOx as NO2). Squares with no value (sea, `MISSING`) are left out | `R/08` |

| File | Source | Used by |
|---|---|---|
| `raw/osm/taxi_query.overpassql` | The Overpass API query sent: every OpenStreetMap node, way or relation tagged `amenity=taxi` within 300 m of a station point | `R/09` |
| `raw/osm/osm_taxi_raw.tsv` | OpenStreetMap taxi ranks near stations, as served by https://overpass-api.de (tab-separated): `@type`, `@id` (OSM element), `@lat`, `@lon` (WGS84; centre point for ways and relations), `name`, `operator`, `office`, `shop`. 186 features. Committed | `R/11` |
| `raw/osm/taxi_query_500m.overpassql`, `raw/osm/osm_taxi_raw_500m.tsv`, `raw/osm/manifest_500m.csv` | The same, for a second snapshot within 500 m of a station (Stage 2 check viii, D78): 267 features, OSM data as of 2026-12-15T12:15:22Z; the manifest adds `radius_m`. Its 300 m counts equal the main snapshot's at all 117 stations. Committed | `R/11` |
| `raw/osm/manifest.csv` | Overpass endpoint, OSM data timestamp (`osm_base_utc`, 2026-12-14T15:08:51Z), download time, feature count, size and SHA-256 of the response | `R/09` |

| File | Source | Used by |
|---|---|---|
| `raw/traffic/full/dft_traffic_counts_aadf.zip` | DfT road traffic statistics, annual average daily flow (AADF) by count point, all years, https://roadtraffic.dft.gov.uk/downloads (Open Government Licence v3.0). **Not in git** (19 MB) | `R/10` |
| `raw/traffic/full/oproad_gpkg_gb.zip` | OS Open Roads, GB, GeoPackage, https://osdatahub.os.uk/downloads/open/OpenRoads. Contains OS data © Crown copyright and database right (Open Government Licence v3.0). Unzipped by `R/10` to `data/interim/traffic/` (not in git). **Not in git** (1.0 GB) | `R/10` |
| `raw/traffic/manifest.csv` | URL, download time (UTC), size and SHA-256 of the two files above | `R/10` |
| `raw/traffic/dft_aadf_extract.csv.gz` | Extract: DfT major-road (motorway and A-road) count points within 7 km of a station, 2022–2025. `count_point_id`, `year`, `road_name` (e.g. A38, M1), `road_category`, `road_type`, `easting`, `northing` (BNG m), `link_length_km`, `estimation_method` (Counted / Estimated), `all_motor_vehicles` (AADF, vehicles per day) | `R/11` |
| `raw/traffic/os_major_roads_extract.csv.gz` | Extract: OS Open Roads motorway and A-road links within 2 km of a station. `road_link_id`, `road_classification`, `road_function`, `road_classification_number` (matches DfT `road_name`), `name_1`, `length_m`, `wkt` (line geometry, BNG) | `R/11` |

| File | Source | Used by |
|---|---|---|
| `raw/orr/full/table-1415-time-series-of-passenger-entries-and-exits-and-interchanges-by-station.ods` | Office of Rail and Road, Estimates of station usage, Table 1415: time series of passenger entries, exits and interchanges by station, Great Britain, April 1997 to March 2026, initially published 19 November 2026, https://dataportal.orr.gov.uk/statistics/usage/estimates-of-station-usage/ (Open Government Licence v3.0). **Not in git** (1.6 MB) | `R/11b` |
| `raw/orr/manifest.csv` | URL, download time (UTC), size and SHA-256 of the file above; `publication` and `revisions` as stated on its cover sheet | `R/11b` |
| `raw/orr/orr_station_usage_extract.csv` | Committed extract of Table 1415a (entries and exits; interchanges not used), every GB station, financial years April 2022 to March 2026, long format: `tlc` (three-letter code; `[z]` where ORR gives none), `nlc` (National Location Code), `orr_station_name`, `region`, `local_authority`, `financial_year` (e.g. `Apr 2023 to Mar 2024`), `fy_start_year` (2023), `entries_exits` (estimated entries + exits in the year), `marker` (`[x]` not available or `[z]` not applicable where `entries_exits` is blank). ORR marks April 2022 to March 2023 as a break in series (D65) | `R/12` |

SHA-256 checksums of the report PDFs are in `raw/rssb/README.md` and `DECISIONS.md` (D1).

## Data sources and credits

| Dataset | Used for | Attribution and terms |
|---|---|---|
| RSSB Air Quality Monitoring Network annual reports 2022–2023 and 2024–2025 | Tube NO2 values, flags and background tubes (`aqmn_tubes.csv` and everything built from it) | Source of the tube data: RSSB (Rail Safety and Standards Board), *RSSB Air Quality Monitoring Network – 2022 and 2023 Annual Report* (February 2026) and *Air Quality Monitoring Network – 2024 and 2025 Annual Report* (November 2026), publicly downloadable from https://www.rssb.co.uk/sustainability/clean-air/air-quality-monitoring-for-the-rail-industry/stations-air-quality-monitoring-network. Redistribution terms **not confirmed** with RSSB, so the PDFs are not in git (`raw/rssb/README.md` gives the download links and checksums). |
| Office of Rail and Road, Estimates of station usage, Table 1415 | Station footfall | Source: Office of Rail and Road. Contains public sector information licensed under the Open Government Licence v3.0. |
| Defra LAQM background maps (2021 base) and PCM modelled NO2 | Defra map values | © Crown copyright, Defra, via uk-air.defra.gov.uk. Contains public sector information licensed under the Open Government Licence v3.0. |
| AURN (Automatic Urban and Rural Network), via openair | Nearby monitoring sites | © Crown copyright, Defra, via uk-air.defra.gov.uk, licensed under the Open Government Licence v3.0. |
| Scottish Air Quality Database (SAQN), via openair | Nearby monitoring sites | © Crown copyright, Scottish Government, via scottishairquality.scot. Contains public sector information licensed under the Open Government Licence v3.0. |
| Air Quality England (AQE), via openair | Nearby monitoring sites | Data from Air Quality England (www.airqualityengland.co.uk), on behalf of the local authorities that own it. **Terms unconfirmed:** reuse and redistribution terms have not been checked. |
| openair R package | Downloading the monitoring data above | Carslaw, D. C. and Ropkins, K. (2012). openair — an R package for air quality data analysis. *Environmental Modelling & Software* 27–28, 52–61. doi:10.1016/j.envsoft.2011.09.008. |
| NaPTAN (DfT) | Station points; bus, coach and taxi stops | Source: Department for Transport, NaPTAN. Contains public sector information licensed under the Open Government Licence v3.0. |
| DfT road traffic statistics (AADF) | Traffic flows | Source: Department for Transport, road traffic statistics. Contains public sector information licensed under the Open Government Licence v3.0. |
| OS Open Roads | Major-road geometry | Contains OS data © Crown copyright and database right 2026. Licensed under the Open Government Licence v3.0. |
| OpenStreetMap | Taxi ranks | © OpenStreetMap contributors. Available under the Open Database Licence (ODbL) 1.0, https://www.openstreetmap.org/copyright. **Share-alike:** the taxi-rank counts derived from it (`n_taxi_*` and `taxi_*` columns in `station_covariates.csv` and `station_year.csv`) are a derivative database; if they are published or shared publicly they must be offered under the ODbL 1.0, with this attribution. |

The Open Government Licence v3.0: https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/.
The Welsh network (WAQN) was not used (D22). Code in this repository is under the MIT licence (`LICENSE`); the licences above apply to the data.

## `processed/aqmn_tubes.csv`

One row per diffusion tube per year, 2022–2025, for every tube-year with a printed annual mean.
Made by `R/01_extract_aqmn_tubes.R` and checked by `R/02_validate_aqmn_tubes.R`, which writes
`processed/validation_aqmn_tubes.txt`. The 20 random rows it lists for spot-checking were checked against the PDFs
by hand on 2026-12-14: all 20 match (DECISIONS D2).

| Column | Type | Description |
|---|---|---|
| `tube_id` | text | Diffusion tube ID as printed, e.g. `KGX3`. |
| `station_code` | text | Letters of `tube_id`; expected to be the station's CRS code (checked in Step 2). |
| `station_name` | text | Station name as printed in that report. Spelling can differ between reports (e.g. "London King’s Cross" vs "London Kings Cross"); use `station_code` as the key. |
| `station_manager` | text | Station manager / facilities owner. 2024–25 report only; blank for 2022–23. |
| `location_description` | text | Location description as printed (wrapped lines joined with a space). |
| `is_background` | logical | TRUE if the description is printed in bold, the reports' marker for the station background tube (DECISIONS D3). |
| `desc_says_background` | logical | TRUE if the description contains the word "background". |
| `background_marker_disagree` | logical | TRUE where `is_background` and `desc_says_background` differ (none at present). |
| `year` | integer | Calendar year of the annual mean. |
| `annual_mean_no2` | number | Annual mean NO2, µg/m³, bias-adjusted as published, to 0.1. |
| `rail_contribution` | number | Published rail contribution, µg/m³ (tube minus station background tube), after correction of known printing errors (see `flag_corrected`). Blank where not published. |
| `rail_contribution_status` | text | Why `rail_contribution` is present or blank: `reported`; `background_tube` (this is the background tube); `no_suitable_background_flag` (2024–25 flag d); `no_background_value_at_station` (no background tube value at the station that year); `not_calculated_other` (none at present). Derived (D6). |
| `flag_annualised` | logical | Value was annualised (<75% data capture). 2022–23 flag `A`, 2024–25 flag `b`. |
| `flag_lowcapture_not_annualised` | logical | <25% data capture, not annualised (2024–25 flag `c`). NA for 2022–23: that report has no such flag (D4). The value is kept (D5). |
| `flag_no_suitable_background` | logical | "No suitable background site available" (2024–25 flag `d`). NA for 2022–23. |
| `flag_corrected` | logical | TRUE where a value was corrected for a printing error in the report (DECISIONS D7). |
| `correction_note` | text | What was corrected and why. Blank unless `flag_corrected`. |
| `rail_contribution_printed` | number | Rail contribution exactly as printed, before any correction. |
| `flags_raw_mean` | text | Flag letters attached to the annual mean, as printed. |
| `flags_raw_rail` | text | Flag letters attached to the rail contribution, as printed. |
| `source_report` | text | `AQMN 2022-2023` or `AQMN 2024-2025`. |
| `source_page` | integer | PDF page number of the row. The printed page number is 4 lower (2022–23) or 5 lower (2024–25). |

### Reading the file
Most flag and note columns are blank in most rows, so `readr::read_csv()` may guess them as logical and drop the letters, with a "parsing issues" warning. Give their types explicitly:
```r
readr::read_csv("data/processed/aqmn_tubes.csv",
  col_types = readr::cols(flags_raw_mean = "c", flags_raw_rail = "c",
                          station_manager = "c", correction_note = "c",
                          .default = readr::col_guess()))
```

### Known issues in the source tables
- **WAT1 and WAT2, 2023:** the printed rail contributions (3.8 and 18.5) are swapped. Corrected to 18.5 and 3.8 and flagged (`flag_corrected`); printed values are kept in `rail_contribution_printed`. This assumes the rail contributions, not the annual means, were swapped (see DECISIONS D7).
- **"No Data" cells:** LIV1, WAT3 and STA2 in 2025. These tube-years are dropped.
- **NOT2, 2025:** printed as 1.2 µg/m³ with flag `c` (<25% capture), far below the rest of the station (median ~45).
- **Station count, 2024–25:** the text says 73 stations, but Table C1 has 72 station codes.
- **Tube count, 2025:** the text says 418 tubes "in 2024 and 2025"; the table has 418 tubes with a value in 2024 but 419 in 2025. No single tube is extra: 2025 drops the 3 tubes printed "No Data" (LIV1, STA2, WAT3) and adds 4 new ones (LDS10, LDS11, LDS12, MCV8, all flag `b`, annualised, consistent with being installed during 2025). Table 5's 2025 count of 407 is 419 minus the 12 flag-`c` tubes, so the published statistics use all 419. Most likely the text repeats the 2024 figure for 2025.

## `processed/stations.csv`

One row per AQMN station code seen in 2022–2025 (117). Made by `R/04_station_locations.R`.
Coordinates: British National Grid (EPSG:27700) metres and WGS84 degrees.

| Column | Type | Description |
|---|---|---|
| `station_code` | text | Tube-ID prefix used by AQMN (key to `aqmn_tubes.csv`). |
| `crs` | text | National Rail CRS code. Equal to `station_code` except for the 5 corrected prefixes (DECISIONS D8). |
| `crs_differs_from_prefix` | logical | TRUE for AYL→AYS, BRT→BTN, GCN→GCR, LTN→LUT, TWK→TWI. |
| `station_name` | text | Station name from the most recent AQMN report it appears in. |
| `naptan_name` | text | NaPTAN station name (checked against `station_name`). |
| `aqmn_years` | text | Years with at least one tube value, `;`-separated. |
| `easting`, `northing` | number | Station point, BNG metres (D9). |
| `longitude`, `latitude` | number | Station point, WGS84, converted from `easting`/`northing` with sf (EPSG:27700 → 4326). |
| `point_source` | text | `naptan_entrances_mean` (mean of active NaPTAN entrances) or `naptan_station_point` (NaPTAN RLY point; 8 stations without entrances). |
| `n_entrances` | integer | Number of active NaPTAN entrances used. |
| `entrance_spread_m` | number | Distance from the point to its farthest entrance: a rough measure of station size. |
| `rly_point_coarse` | logical | TRUE if the NaPTAN station (RLY) point is rounded to 100 m. Matters only where `point_source` is `naptan_station_point` (Bolton). |
| `dist_to_naptan_station_point_m` | number | Distance from the chosen point to NaPTAN's own station point. |
| `n_naptan_station_entries` | integer | Number of NaPTAN RLY entries for the CRS (2 for LBG, RDG, STP, VIC, WFJ, WIM; D10). |
| `naptan_atco`, `tiploc` | text | NaPTAN ATCO code(s) and TIPLOC(s), `;`-separated. |
| `entrance_atco` | text | ATCO codes of the entrances used, `;`-separated. |

## `processed/standin_sites.csv`

One row per AQMN station-year and candidate stand-in monitoring site, nearest first. Made by `R/06_standin_sites.R`
using the site-selection criteria of Defra's annualisation guidance (DECISIONS D12–D15): background site types only, ≥85% data capture,
within 80 km, nearest 4. Where fewer than 2 sites meet the rules, the nearest sites between 80 and 150 km
(same type and capture rules) are added, up to 4 in total, with `within_rules = FALSE` (D14).

| Column | Type | Description |
|---|---|---|
| `station_code`, `year` | text, integer | AQMN station-year (keys to `aqmn_tubes.csv` / `stations.csv`). |
| `rank` | integer | 1 = nearest. |
| `within_rules` | logical | TRUE if within 80 km; FALSE for sites added because fewer than 2 qualified. |
| `in_wales` | logical | Station is in Wales: most local NaPTAN stops within 500 m are in a Welsh administrative area (ATCO codes 5xx). Cardiff Central, Holyhead, Newport, Rhymney, Swansea. |
| `waqn_unavailable` | logical | TRUE for Welsh stations when the snapshot was built without WAQN (D22): Welsh-network sites could not be considered, so sites may be fewer or farther away than they should be. |
| `network` | text | `aurn`, `saqn`, `waqn` or `aqe`. A site listed in two networks appears once (priority AURN > SAQN/WAQN > AQE). |
| `site_code`, `site_name` | text | openair site code and name. |
| `site_type` | text | Urban Background, Suburban Background or Rural Background. |
| `distance_km` | number | Straight-line distance from the station point, British National Grid. |
| `no2_annual_mean` | number | Annual mean NO2 at the site that year, µg/m³. |
| `no2_capture` | number | Data capture that year, fraction (≥ 0.85). |
| `ratified`, `ratified_to` | logical, date | Whether the site's data were ratified to the end of the year, and the site's ratified-to date. |
| `site_easting`, `site_northing` | number | Site location, BNG metres. |

## `processed/defra_background.csv`

One row per AQMN station-year (320 rows, 117 stations, 2022–2025): Defra modelled background values for the
station's location. Made by `R/08_defra_background.R` from `raw/defra_maps/defra_maps_extract.csv.gz`
(DECISIONS D17–D20). All concentrations are annual means in µg/m³; NOx values are "NOx as NO2".
"Own square" is the 1 km grid square containing the station point in `stations.csv`. "3 × 3" values are the
mean over the block of 9 squares centred on it, using only squares with a value in every year (2022–2025) of
that map, so each year averages the same squares (D20). LAQM values are 2021-based projections for the year;
PCM values are modelled for that actual year.

| Column | Type | Description |
|---|---|---|
| `station_code`, `year` | text, integer | AQMN station-year (keys to `aqmn_tubes.csv` / `stations.csv`). |
| `grid_x`, `grid_y` | number | Centre of the station's own 1 km square, British National Grid metres. |
| `laqm_no2` | number | LAQM total background NO2, own square. Main background value (D17). |
| `laqm_no2_3x3` | number | Mean of `laqm_no2` over the 3 × 3 block. |
| `pcm_no2` | number | PCM total NO2 for that year, own square. |
| `pcm_no2_3x3` | number | Mean of `pcm_no2` over the 3 × 3 block. |
| `n_squares_3x3_laqm`, `n_squares_3x3_pcm` | integer | Number of squares in the 3 × 3 means (9, or fewer at the coast; 8 for Dundee). The same in every year for a station. |
| `laqm_nox` | number | LAQM total background NOx, own square. |
| `laqm_nox_rail_in` | number | LAQM NOx from rail emitted inside the own square (`Rail_in`). Includes the station's own rail emissions (D19). |
| `laqm_nox_road_in` | number | LAQM NOx from roads emitted inside the own square: sum of `Motorway_in`, `Trunk_A_Rd_in`, `Primary_A_Rd_in` and `Minor_Rd+Cold_Start_in`. |
| `rail_in_share_of_nox` | number | `laqm_nox_rail_in / laqm_nox`, fraction. |

No column has missing values. The station-years are those in `aqmn_tubes.csv`, so 2022 has 105 and later
years 71–72.

## `processed/station_covariates.csv`

One row per AQMN station-year (320 rows, 117 stations): local covariates around the station point (D9), made by
`R/11_station_covariates.R` (DECISIONS D23–D28, D78). Distances are straight-line on the British National Grid; radii
100 m and 300 m, plus 500 m for a Stage 2 check. Bus, taxi and road-length values come from single snapshots (NaPTAN 2026-12-13, OpenStreetMap
2026-12-14, OS Open Roads 2026-12-14), so they are the same in every year for a station; traffic flows are for
that year. No column has missing values.

| Column | Type | Description |
|---|---|---|
| `station_code`, `year` | text, integer | AQMN station-year (keys to `aqmn_tubes.csv` / `stations.csv`). |
| `n_bus_100m`, `n_bus_300m` | integer | Active NaPTAN bus/coach stops (BCT on-street stops; BCS, BCQ bus/coach station bays) within 100 m / 300 m (D24). |
| `n_taxi_100m`, `n_taxi_300m` | integer | OpenStreetMap taxi ranks (`amenity=taxi`, not also tagged office or shop) within 100 m / 300 m (D28). |
| `taxi_100m`, `taxi_300m` | logical | Whether there is at least one such taxi rank within 100 m / 300 m. FALSE may mean unmapped (e.g. Liverpool Street); see D28. |
| `traffic_load_100m`, `traffic_load_300m` | number | Traffic load on motorways and A roads inside the buffer: sum over road links of that year's AADF (all motor vehicles) × link length inside the buffer, vehicle-km per day (D25, D26). 0 where no major road is inside the buffer. |
| `major_road_m_100m`, `major_road_m_300m` | number | Length of motorway and A road inside the buffer, metres (roads DfT never counts are left out, D26). |
| `nearest_major_road` | text | Road number of the nearest motorway or A-road link (e.g. A38). |
| `nearest_major_road_m` | number | Distance from the station point to that link, metres (D27). |
| `nearest_major_road_aadf` | number | That link's AADF in the year, all motor vehicles, vehicles per day (matched as in D26). |
| `n_bus_500m`, `n_taxi_500m`, `traffic_load_500m`, `major_road_m_500m` | integer, integer, number, number | The same measures within 500 m, for Stage 2 check (viii) only (D78). Taxi ranks within 500 m come from the 2026-12-15 OSM snapshot (`raw/osm/osm_taxi_raw_500m.tsv`). |

## `processed/station_year.csv`

One row per AQMN station-year (320 rows, 117 stations), made by `R/12_assemble_station_year.R` (DECISIONS
D29–D32, D65). It brings together the background tube, in-station tubes, stand-in sites, Defra map values, local
covariates and station footfall (96 columns). The only estimate stored is the nearby-sites average (`baseline_no2`,
Stage 2 method 3); all other estimates are Stage 2. Columns `grid_x` to `major_road_m_500m` are copied
unchanged from `defra_background.csv` and `station_covariates.csv`: see those sections. The footfall columns come
from `raw/orr/orr_station_usage_extract.csv`; all 320 station-years match (no blanks).

| Column | Type | Description |
|---|---|---|
| `station_code`, `year` | text, integer | AQMN station-year. |
| `station_name`, `crs`, `easting`, `northing`, `point_source` | text, text, number, number, text | From `stations.csv`: name, real CRS code, station point (British National Grid, m) and how it was found. |
| `in_wales`, `waqn_unavailable` | logical | From `standin_sites.csv` (D22): station in Wales; Welsh network missing from the stand-in sites. |
| `bg_tube_id` | text | The station-year's background tube (bold in the report). Blank where there is none (21 station-years). No station-year has more than one. |
| `bg_location` | text | Its location description, as printed. |
| `bg_no2` | number | Its annual mean NO2, µg/m³ (annualised where flagged). |
| `bg_annualised` | logical | Background tube annualised (<75% capture; 2022–23 flag `A`, 2024–25 flag `b`). |
| `bg_low_capture` | logical | Background tube <25% capture, not annualised (flag `c`). Blank for 2022–23 (no such flag) and where there is no background tube. |
| `flag_d` | logical | Any tube at the station-year carries flag `d` ("no suitable background site available"). Blank for 2022–23, whose report has no such flag. |
| `has_bg_tube` | logical | A background tube is present. |
| `bg_status` | text | `usable` (present, not <25% capture; annualised tubes included), `low_capture` (present but <25% capture), `absent_flag_d` (none, flag `d`), `absent_other` (none, no flag `d`, incl. all of 2022–23) (D29). |
| `is_gap_case` | logical | `bg_status` is not `usable`: the real gap cases Stage 2 fills (D29). |
| `n_instation_tubes` | integer | In-station tubes used for the next two columns (D31): published rail contribution, location not a taxi rank, roadside or bus stop, and not <25% capture. 0 where none qualify. |
| `instation_no2_mean`, `instation_no2_max` | number | Mean and maximum annual mean NO2 of those tubes, µg/m³. Blank where `n_instation_tubes` is 0. |
| `n_standin_sites` | integer | Stand-in sites listed for the station-year (1–4; D14, D15). |
| `n_within_rules` | integer | Of those, how many meet the rules (background type, ≥85% capture, within 80 km). |
| `mean_dist_2_km`, `mean_dist_3_km`, `mean_dist_4_km` | number | Mean distance to the nearest 2 / 3 / 4 stand-in sites within the rules, km (D30). Blank where fewer than that many sites are within the rules. |
| `baseline_no2` | number | Nearby-sites average (D34, D41; Stage 2 method 3 and model candidate b, D58, D62): the plain mean of the annual mean NO2 of all qualifying stand-in sites (within the rules, 2–4 sites), µg/m³. Blank where fewer than 2 qualify (15 station-years). |
| `baseline_mean_dist_km` | number | Mean distance from the station point to those same sites, km (Stage 2 model candidate g, D62). Blank where fewer than 2 qualify. |
| `s1_*` … `s4_*` | | Stand-in sites by rank (1 = nearest), one group of 9 columns per rank (D15). Blank where the station-year has fewer sites. |
| `s{k}_network` | text | `aurn`, `saqn` or `aqe`. |
| `s{k}_site_code`, `s{k}_site_name`, `s{k}_site_type` | text | Site code, name and type (Urban Background, Suburban Background, Rural Background). |
| `s{k}_distance_km` | number | Distance from the station point, km. |
| `s{k}_no2` | number | Site's annual mean NO2 that year, µg/m³. |
| `s{k}_capture` | number | Its data capture that year, fraction. |
| `s{k}_within_rules` | logical | Meets the rules (FALSE: a flagged site 80–150 km away, D15). |
| `s{k}_ratified` | logical | Data ratified for that year. |
| `grid_x` … `rail_in_share_of_nox` | | From `defra_background.csv`. |
| `n_bus_100m` … `major_road_m_500m` | | From `station_covariates.csv`. |
| `footfall_entries_exits` | number | ORR estimated entries + exits at the station (not interchanges) in the financial year starting in April of `year` (D65). Matched on `crs`. |
| `footfall_financial_year` | text | That ORR year, e.g. `Apr 2023 to Mar 2024` for `year` 2023. |
| `footfall_break_in_series` | logical | TRUE for `year` 2022: ORR's April 2022 to March 2023 figures use the method before the April 2023 change (split tickets, London Terminals allocation), marked as a break in series. |

**Missing values.** Only these columns have blanks, all for the reasons given above: `bg_tube_id`, `bg_location`,
`bg_no2`, `bg_annualised` (21, no background tube); `bg_low_capture` (185: 2022–23 and no tube); `flag_d` (176,
2022–23); `instation_no2_mean`, `instation_no2_max` (23); `mean_dist_2_km` (15), `mean_dist_3_km` (21),
`mean_dist_4_km` (34); `baseline_no2`, `baseline_mean_dist_km` (15); and the `s2_*`–`s4_*` columns where a station-year has fewer stand-in sites (29 with fewer
than 4). The 23 station-years without in-station values are the 21 with no background tube (no rail contribution
is published) and London Euston 2024 and Nottingham 2025, where every tube, background included, is <25% capture.
