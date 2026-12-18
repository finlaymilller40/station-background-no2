# Decisions log

One entry per choice: what was decided, the options considered, and why.

## D1. Project location and environment (2026-12-13)
- **Decision:** A standalone project at `~/Documents/rssb-aqmn-background/`, with its own git repo and an renv library.
- **Why:** The folder where work started held an unrelated Python project. Keeping them apart stops their data, logs and READMEs from mixing.
- **Moved (2026-12-14):** the project now lives at `~/Documents/Projects/rssb-aqmn-background/`. All scripts use paths relative to the project root; renv, git and scripts 01–04 were checked from the new location and reproduce their committed outputs unchanged.
- **Raw inputs:** the two AQMN annual reports were copied unchanged from Downloads into `data/raw/`. SHA-256:
  - `AQMN-2022-2023-Annual-Report.pdf`: `5504c5aaea0c4c8dd5ec4ff6d977a0baef4938aba7ddcd4a55aadf205af35f07`
  - `AQMN-2024-2025-Annual-Report.pdf`: `ab464ce3c517325881aed5e717e8f19047d4dc85606b66d257aeb66129ad9ca8`

## D2. Table extraction method (Step 1)
- **Options:** (a) word positions and fonts via `pdftools::pdf_data`; (b) regex over `pdf_text`; (c) tabulapdf (Java); (d) manual transcription.
- **Decision:** (a).
- **Why:** Flag letters clash with location names ("45.2c" vs "Platform 3c"). Cells wrap over several lines. Background tubes are marked only by bold text. In `pdf_data`, flags are a smaller font (~7pt against 11pt body) and bold shows in the font name. (b) and (c) can't see font size or weight; (d) is slow and error-prone.
- **Manual spot-check (2026-12-14):** the 20 random rows in section 4 of `validation_aqmn_tubes.txt` (seed 20261213; 14 from the 2022–23 report, 6 from 2024–25) were checked against the PDFs by the project owner: all 20 match (tube, location, year, annual mean, rail contribution, flags and bold background marker).

## D3. Defining `is_background`
- **Options:** (a) description contains "background"; (b) description set in bold (the reports' stated marker); (c) store both and flag disagreement.
- **Decision:** (c). `is_background` comes from bold. `desc_says_background` holds the text test and `background_marker_disagree` flags rows where the two differ.
- **Why:** Both reports say "Background diffusion tubes are highlighted in bold", and bold marks the tube used to compute rail contribution. Some borderline descriptions exist: "Background / Roadside" (EDB1), "Roadside / Background" (GLC5), "Platform 1 - exposed (background)" (WAT6).

## D4. Coding flags across reports
- **Decision:** Map each report's letters to shared logical columns: `flag_annualised` (2022-23 `A`, 2024-25 `b`), `flag_lowcapture_not_annualised` (2024-25 `c`), `flag_no_suitable_background` (2024-25 `d`). Also keep the raw letters (`flags_raw_mean`, `flags_raw_rail`) and `source_report`.
- **Detail:** The 2022-23 report has no "<25% capture" flag, so `flag_lowcapture_not_annualised` is `NA` (unknown) for 2022-23, not `FALSE`; the same applies to `flag_no_suitable_background`. The 2024-25 flag `a` ("presented to one decimal place") is a table-level note, not a row flag, so it is ignored.

## D5. Tubes with <25% data capture (2024-25 flag `c`)
- **Decision:** Keep the printed value and set `flag_lowcapture_not_annualised = TRUE`. Whether to use these values is left to the analysis stage.
- **Why:** The report still prints these values and computes rail contributions from some of them (e.g. GLQ5's 2024 background tube).

## D6. Which rows to keep; why rail contribution is blank
- **Decision:** One row per tube-year with a printed annual mean. Tube-years shown as "–" are dropped. A derived `rail_contribution_status` says why rail contribution is or isn't present: `reported`, `background_tube`, `no_suitable_background_flag`, `no_background_value_at_station`, `not_calculated_other` (e.g. taxi-rank exclusions).

## D7. Correcting printing errors in the reports
- **Finding:** In the 2022-23 report (Table 10, PDF p.72), the 2023 rail contributions for WAT1 (3.8) and WAT2 (18.5) are swapped. Recomputed from the printed tube values and background tube WAT6 (17.9), they are 18.5 and 3.8. All other 1,360 published rail contributions match within rounding.
- **Options:** (a) keep as printed and document; (b) correct and flag.
- **Decision:** (b). `rail_contribution` holds the corrected value, `rail_contribution_printed` keeps the printed one, and `flag_corrected` / `correction_note` mark the row.
- **How:** Corrections are listed in a table in `R/01_extract_aqmn_tubes.R`, each with the printed value it expects. The script stops if the printed value differs, so a correction can never be applied silently to different input.
- **Uncertainty:** Swapping the two annual means (36.4 and 21.7) instead would fit the arithmetic just as well. The rail contributions were judged the more likely error: WAT1 (enclosed) reads well above WAT2 (exposed) in 2022 and 2024, and the 2023 means as printed follow that pattern. But WAT1 is below WAT2 in 2025, and WAT1 reads exactly 36.4 in both 2022 and 2023, so this is not certain. Neither tube is a background tube, so station background values are unaffected either way. Could be confirmed with RSSB.

## D8. Tube-ID prefixes that are not the station's CRS code (Step 2)
- **Finding:** 5 of 117 prefixes aren't the station's CRS code: AYL (Aylesbury; NaPTAN AYL = Aylesford), BRT (Brighton; BRT = Barlaston), LTN (Luton; LTN = Luton Airport Parkway), GCN (Gloucester; no such code), TWK (Twickenham; no such code).
- **Options:** (a) hand-made prefix-to-CRS lookup, checked by name; (b) match every station by name.
- **Decision:** (a). The lookup is AYL→AYS, BRT→BTN, LTN→LUT, GCN→GCR, TWK→TWI. `station_code` stays the AQMN prefix, `crs` holds the CRS code, and `crs_differs_from_prefix` flags the 5. Every match is checked by name; the script stops on an unexpected name difference.
- **Why:** Name matching alone trips on wording ("Preston (Lancs)" vs "Preston"), and prefix matching alone silently puts 3 stations in the wrong town.

## D9. The point that represents a station
- **Options:** (a) NaPTAN station point (stop type RLY); 32 of the AQMN stations' points are rounded to 100 m. (b) Mean of the station's NaPTAN entrance points (RSE), falling back to (a) where a station has none. (c) OpenStreetMap station outlines.
- **Decision:** (b). Columns record the point's source, the number of entrances, and whether the station point is rounded.
- **Why:** Up to ~70 m of rounding error is large relative to the 100 m and 300 m buffers used for local covariates in Step 5 (D23). Entrances are precise (none rounded) and cover 109 of 117 stations. (c) would suit large termini but is not an official source.

## D10. Stations with two NaPTAN station entries
- **Finding:** London Bridge, Reading, St Pancras, Victoria, Watford Junction and Wimbledon each have two RLY entries (different TIPLOCs), 1–50 m apart.
- **Decision:** Use all entries: entrances from both are pooled, and where the station point is the fallback it's the mean of the two points.

## D11. Freezing the NaPTAN version
- **Finding:** NaPTAN is updated daily and the API serves only the current version.
- **Options:** (a) commit the full files (580 MB XML, 100 MB CSV; too big for git); (b) save the full files outside git and commit a small extract.
- **Decision:** (b). `R/03_download_naptan.R` saves the full XML and CSV to `data/raw/naptan/` (ignored by git), records the download time and SHA-256 in `data/raw/naptan/manifest.csv`, and writes compressed extracts that are committed. Later scripts read only the extracts. If the extracts exist, R/03 does nothing unless `NAPTAN_REFRESH=true` is set, so a clean clone rebuilds from the same snapshot.
- **Extract contents:** rail stations with CRS codes (from the XML, the only format with CRS), rail entrances, and every bus-, coach- and taxi-related stop type with its status, so Step 5 can decide which to count.

## Fix to Step 2 output (2026-12-14)
- `stations.csv` had no longitude/latitude for 5 stations (CAR, CBG, ELY, NRW, PBO): ~300 NaPTAN entrances lack longitude/latitude, so averaging them gave NA. `R/04` now derives longitude/latitude from the BNG easting/northing with sf. The other 112 stations moved by at most 2.6 m; no other column changed.

## D12. Monitoring networks for stand-in sites (Step 3)
- **Options:** (a) AURN only; (b) AURN + devolved national networks (SAQN, WAQN); (c) (b) + Air Quality England (AQE); (d) (c) + openair "local" (locally managed English sites).
- **Decision:** (c): AURN, SAQN, WAQN and AQE. Where the same physical site (within 100 m) is listed in more than one network, keep one copy in priority AURN > SAQN/WAQN > AQE.
- **Why:** Trial counts (background types, ≥85% capture, ≤80 km): station-years with <2 sites were 18 with AURN only and 15 with AURN+SAQN+AQE. Adding "local" rescued none and comes with openair's own warning about lower QC. Northern Ireland has no AQMN stations; London Air (KCL/Imperial) was unreachable and is not needed.

## D13. If a required network is unavailable (superseded for WAQN by D22)
- **Finding:** On 2026-12-13/14 the Welsh network's openair files returned HTTP 500 (the Welsh website itself was up).
- **Decision:** Retry; the snapshot script stops with a clear message rather than building without a network. Affects Welsh stations (e.g. Cardiff, Newport, Swansea, Holyhead), which AURN also covers.

## D14. Station-years with fewer than 2 qualifying sites
- **Finding:** 15 station-years (6 stations) in the trial: Holyhead (all years), Inverness and Penzance (2023–25), Carlisle (2022) with none; Aberdeen (2023–25) and Plymouth (2025) with one.
- **Options:** (a) keep only qualifying sites and flag; (b) widen the radius until 2 qualify; (c) keep the qualifying sites plus a separate, flagged set of the nearest sites outside the rules.
- **Decision:** (c). Where fewer than 2 sites qualify, add the nearest background sites with ≥85% capture between 80 and 150 km, up to 4 sites in total, with `within_rules = FALSE`.
- **Why:** Keeps the dataset faithful to the site rules without discarding usable information; the analysis can choose. Step 4's Defra map value covers every station regardless.

## D15. Number of sites kept and site classification
- **Decision:** Keep the nearest 4 qualifying sites per station-year, ranked by distance, in a long table (one row per station-year-site), later spread into columns in `station_year.csv`. Background types are Urban Background, Suburban Background and Rural Background ("Suburban/Urban Industrial" excluded). Site-years whose site has no metadata (no site type) are excluded.

## D16. Freezing the openair data
- **Decision:** `R/05_download_openair.R` saves site metadata and annual NO2 statistics (2022–2025) to `data/raw/openair/` (committed, with download time in a manifest) and does nothing on later runs unless `OPENAIR_REFRESH=true`. Each site-year records whether it was ratified (site `ratified_to` on or after 31 December of that year).

## D17. Which Defra background map (Step 4)
- **Options:** (a) LAQM background maps, 2021-based projections; (b) PCM maps modelled for each actual year; (c) both.
- **Decision:** (c). `laqm_no2` (main) from the 2021-based LAQM maps; `pcm_no2` from the year-specific PCM maps (2022–2024 from UK-AIR, 2025 from GOV.UK, published 2026-10-09).
- **Why:** LAQM maps are the standard background for local assessments and come with source-sector splits. PCM is calibrated to each actual year's monitoring, though Defra notes its method changes year to year. In the trial the two correlated at 0.93–0.99 across station squares; PCM was 0.0–1.2 µg/m³ higher on average. The 2018-based LAQM maps are superseded and not used.

## D18. Scotland
- **Decision:** Use the UK maps for all stations, including the 9 Scottish ones, not the Scotland-specific maps from the Scottish Air Quality website.
- **Why:** One consistent source for every station.

## D19. In-square rail and road emissions
- **Options:** (a) total NO2 only; (b) also the LAQM NOx sector values for the square; (c) NO2 with in-square rail removed via Defra's Excel sector-removal tool.
- **Decision:** (b). Add total NOx and the in-square rail and road NOx contributions (µg/m³, NOx as NO2) from the LAQM NOx maps.
- **Why:** The square containing a station includes the station's own rail emissions. (b) lets the analysis adjust without a non-reproducible Excel step.

## D20. Which grid squares
- **Decision:** The 1 km square containing the station point (main), plus the mean of the 3 × 3 block of squares centred on it.
- **Why:** Stations near a square's edge, and large termini, can straddle squares.
- **3 × 3 mean:** uses only squares with a value in every year (2022–2025) of that map. The 2025 PCM map covers coastal squares the 2022–2024 PCM files leave out, so without this a station's 2025 mean could average over more squares than other years. In practice it changes one station-year: Dundee 2025 PCM, 9 → 8 squares, 8.652 → 8.916 µg/m³.

## D21. Freezing the map data
- **Decision:** `R/07_download_defra_maps.R` keeps the full downloads in `data/raw/defra_maps/full/` (ignored by git), records URLs, download time and SHA-256 in `data/raw/defra_maps/manifest.csv`, and commits an extract: every square in the 5 × 5 block around each station's square. It does nothing on later runs unless `DEFRA_MAPS_REFRESH=true`, and stops if a station's block is missing from the extract. Downloads go to a `.part` file renamed only when complete, so an interrupted run resumes by fetching only missing files; an attempt is abandoned if under 1 kB/s arrives for 120 s, and HTTP errors count as failures. `R/07b_check_defra_maps.R` checks every full download is real data (expected header, columns, square centres, value ranges, consistent squares and sizes across years) before the extract is trusted. The 2025 PCM shapefile zip is unzipped to `data/interim/defra_maps/pcm_no2_2025/` (ignored by git), not into `data/raw/`, so `data/raw/` holds only files as downloaded.

## D22. Building without the Welsh network (supersedes D13 for WAQN only)
- **Finding:** On 2026-12-14 the WAQN openair data file still returned HTTP 500 (the Welsh website itself loads).
- **Decision:** If WAQN is still unavailable once Step 5 is finished, build the openair snapshot without it: run `R/05` with `OPENAIR_SKIP_SOURCES=waqn`. The skipped networks are recorded in the snapshot's manifest (`networks_skipped`), and the Welsh stations are flagged in the stand-in site output. D13 still applies to AURN, SAQN and AQE: if any of those is unavailable, `R/05` stops.
- **Why:** Waiting indefinitely blocks Steps 3 and 6. AURN covers Wales too, so Welsh stations still get stand-in sites, though possibly fewer or farther away; the flag lets the analysis treat them separately.
- **Applied (2026-12-14):** WAQN still returned HTTP 500 after Step 5, so the committed snapshot was built with AURN, SAQN and AQE (`networks_skipped = waqn` in `data/raw/openair/manifest.csv`). `R/06` adds `in_wales` (most local NaPTAN stops within 500 m have a Welsh ATCO administrative-area code, 5xx) and `waqn_unavailable` to `standin_sites.csv`. The 5 Welsh stations are Cardiff Central, Holyhead, Newport, Rhymney and Swansea. Cardiff, Newport and Rhymney still have 4 sites within 80 km (nearest 0.7–23 km); Swansea's nearest is 55 km (Narberth); Holyhead has none within 80 km (nearest 107 km, Wirral Tranmere). Station-years with fewer than 2 qualifying sites: 15, the same 6 stations as the D14 trial.

## D23. Buffer radii for local covariates (Step 5)
- **Decision:** Count local covariates within 100 m and 300 m of the station point (D9).
- **Why:** These are standard land use regression buffer sizes (Beelen et al. 2013; Wang et al. 2014; Shoari et al. for bus stops). Two radii let the analysis compare very local and neighbourhood effects. Straight-line distance on the British National Grid.

## D24. Which bus, coach and taxi stops to count (Step 5; taxi part superseded by D28)
- **Options:** NaPTAN types in the extract are BCT (on-street bus/coach stop), BCS and BCQ (bus/coach station bays), BST (bus/coach station access area), BCE (bus/coach station entrance), TXR (taxi rank) and STR (shared taxi rank), each active, inactive or pending.
- **Decision:** Active stops only, counted in two groups: bus/coach (BCT, BCS, BCQ) and taxi (TXR, STR).
- **Why:** These are the places where vehicles stop and idle. BST and BCE are pedestrian access points, not stopping places. Bus and taxi emissions differ, so they are counted separately. Inactive stops are left out: NaPTAN status reflects the snapshot (2026-12-13), not 2022–2025, so neither choice is exact, and active stops are the better description of current service.

## D25. Road traffic covariate (Step 5)
- **Options:** (A) traffic on the nearest major road and distance to it; (B) busiest count point within the radius; (C) sum of count-point flows within the radius; (D) traffic load: flow × road length inside the buffer, which needs road geometry.
- **Decision:** (D) on major roads (motorways and A roads) within 100 m and 300 m, as the main traffic measure, with (A) as a cross-check. All motor vehicles, DfT annual average daily flow (AADF) matched to each station-year. Units: vehicle-km per day.
- **Why:** Matches the ESCAPE land use regression models (Wang et al. 2014 kept traffic load in a small buffer plus traffic on the nearest road). (B) is mostly zero at 100 m because count points are sparse; (C) depends on how DfT splits roads into count points.
- **Sources:** DfT road traffic statistics AADF by count point (file last updated 2026-06-03; includes 2022–2025, checked by `R/10`), and OS Open Roads (GB, downloaded 2026-12-14) for road geometry. `R/10_download_traffic.R` keeps the full downloads out of git with checksums in `data/raw/traffic/manifest.csv` (the OS zip's MD5 also matched OS's published value) and commits two extracts: DfT major-road count points within 7 km of a station (2022–2025), and OS motorway and A-road links within 2 km of a station, geometry as WKT.
- **Limitation:** OS Open Roads is a single current snapshot, so road geometry is the same for every year; only the flows vary by year. Minor roads are not included: DfT counts only a sample of them, mostly estimated.

## D26. Matching DfT flows to road links (Step 5)
- **Decision:** Each OS road link takes the AADF of the nearest DfT count point with the same road number (OS `road_classification_number` = DfT `road_name`, e.g. A38, M1, A1(M)) in that year, if within 5 km of the link. A link inside a buffer without a match stops the script.
- **Road numbers DfT never counts:** links on an A-road number with no DfT count point in any year are not on DfT's major road network, so they are left out of traffic load and road length, and listed when `R/11` runs. One case: the A5044 (Elliot Street / Great Charlotte Street), 186 m within 300 m of Liverpool Lime Street.
- **Result:** match distances for links inside buffers: median 133 m, maximum 4.2 km. Counted and estimated AADF values are used alike (DfT estimates major-road flows in years a point is not counted).

## D27. Nearest major road (Step 5 cross-check)
- **Decision:** Distance from the station point to the nearest OS motorway or A-road link, and that link's AADF in the year (matched as in D26). All 117 stations have one within 2 km (the extract's reach): maximum 1.9 km.

## D28. Taxi ranks from OpenStreetMap (Step 5; supersedes the taxi part of D24)
- **Finding:** NaPTAN's taxi ranks are too incomplete to use. Of the 14 stations with an AQMN tube at a taxi rank, none has a NaPTAN taxi rank within 300 m. OpenStreetMap (`amenity=taxi`) has one within 100 m for 9 and within 300 m for 13; the miss is London Liverpool Street (nearest OSM rank 1.4 km).
- **Decision:** Taxi ranks come from OpenStreetMap: every node, way or relation tagged `amenity=taxi` within 300 m of a station, excluding features also tagged `office` or `shop` (private-hire offices). Stored as counts and as present/absent within 100 m and 300 m, since counts are only 0–2 within 100 m. Bus/coach stops stay with NaPTAN (D24).
- **Frozen snapshot:** `R/09_download_osm_taxi.R` saves the Overpass query, the response as served, and a manifest with the OSM data timestamp (2026-12-14T15:08:51Z), download time and SHA-256, all committed in `data/raw/osm/`. Data © OpenStreetMap contributors, ODbL.
- **Exclusion result:** the office/shop rule removed 1 of 186 features (Tamworth Taxi's & Private Hire). About 13 of the 67 remaining named features look like private-hire firms not tagged as offices (e.g. Veezu, Metro Taxis, GT Taxis, Station Cars Surbiton Ltd); some may be firm-run station ranks. They are kept. Taxi presence rests only on these features for 1 station at 100 m (Peterborough) and 3 at 300 m (Cross Gates, Newton Abbot, Stansted Airport).
- **Interpretation:** "No rank found" may mean the rank is not mapped in OSM (e.g. Liverpool Street), not that there is none. At large stations, a rank more than 100 m from the station point can still be at the station: misses at 100 m there (Birmingham New Street, Waterloo, Paddington, Brighton: ranks 109–176 m away) reflect where the station point (mean of entrances, D9) falls, not missing data.

## D29. Usable background tube and gap cases (Step 6)
- **Options:** count a background tube as usable (a) whenever present, (b) when present and not <25% capture, (c) only when also not annualised.
- **Decision:** (b). Annualised tubes (63 station-years) are usable but flagged (`bg_annualised`). `bg_status`: `usable`, `low_capture` (present, <25% capture: EUS1 2024, GLQ5 2024, NOT1 2025), `absent_flag_d` (no background tube, flag `d`), `absent_other` (no background tube, no flag `d`; flag `d` did not exist in 2022–23). `is_gap_case` = status not `usable`: 24 station-years (3 low capture, 4 absent with flag `d`, 17 absent otherwise).
- **Flag `d` with a tube present:** Swansea 2024 and 2025 carry flag `d` but have a background tube; their status is `usable`, with `flag_d` kept alongside.
- **Why:** RSSB annualises a tube with at least 3 months of data (25–75% capture) and publishes that value; with less than 3 months it leaves the year unestimated, so those years are the gaps this study fills.

## D30. Stand-in estimates left to Stage 2 (Step 6)
- **Options:** precompute the mean of 2, 3 and 4 stand-in sites in `station_year.csv`, or leave all estimates to Stage 2.
- **Decision:** Leave estimates to Stage 2. Step 6 keeps the site values by rank (D15) and adds the mean distance to the nearest 2, 3 and 4 sites within the rules (blank where fewer are within the rules), an error factor in Stage 2.
- **Why:** keeps the dataset free of analysis choices (which sites count, how to treat flagged far sites).

## D31. In-station NO2 summary (Step 6, for the Stage 2 rail-leakage check)
- **Decision:** Per station-year, the count, mean and maximum annual mean NO2 of tubes that (1) have a published rail contribution (so not the background tube, and not at stations with no background value), (2) are not at a taxi rank, roadside or bus stop (location description matching `taxi`, `roadside` or `bus stop`), and (3) are not <25% capture (flag `c`).
- **Why (2):** the reports say rail contribution is not calculated at external taxi ranks, but the tables print one at every taxi-rank tube (e.g. BHM8 2022: 75.0, rail contribution 49.8), so rule (1) alone does not exclude them. The reports group taxi-rank and roadside tubes as "other" locations dominated by road traffic. Excluding descriptions that mention taxi, roadside or bus stop removes them; the rest are platforms, concourses, footbridges and similar in-station locations.
- **Result:** 23 station-years have no qualifying tube: the 21 with no background tube, plus London Euston 2024 and Nottingham 2025, where every tube is <25% capture.

## D32. Assembly checks (Step 6)
- **Decision:** `R/12_assemble_station_year.R` stops if any join changes the row count, a station-year appears twice, a station-year has more than one background tube, or any station-year lacks a station name, stand-in sites, Defra value or covariates.

## D33. Stage 2 design: one baseline against one model (supersedes the three-estimate plan)
- **Status:** superseded by D55 (2026-12-15): six methods instead of one baseline against one model.
- **Decision:** Compare one baseline (D34) with one linear mixed-effects model (D35). The station-history ratio, the Defra map tested alone (later added as a scored method, D54), a distance-weighted average and a nearest-2 check are shelved for possible later work.
- **Why:** one clear comparison answers the question with less risk of picking a winner by chance among many methods.

## D34. Baseline estimate
- **Status:** superseded by D58 as the study's single baseline (2026-12-15). The definition of `baseline_no2` given here still stands; it is now method 3, "nearby sites".
- **Decision:** Unweighted mean of the qualifying stand-in sites for the station-year: those within the rules (background type, ≥85% capture, within 80 km), 2–4 sites. Flagged top-up sites beyond 80 km (D15) never count. With fewer than 2 qualifying sites there is no estimate (no baseline, no model), and those rows are reported separately.
- **Why:** the simple average of nearby sites is the most obvious way to fill a gap and a clear reference point for the model. It is not a standard method: RSSB annualises tubes with at least 3 months of data and leaves years with less unestimated; this study asks how best to fill those empty years. The site rules (D12–D15) borrow the site-selection criteria of Defra's annualisation guidance, but the average itself is not Defra's or RSSB's method.
- **Check against Step 3:** this is the same count as the "15 station-years with fewer than 2 sites" (`n_within_rules < 2` in `station_year.csv`): Aberdeen 2023–25, Carlisle 2022, Holyhead 2022–25, Inverness 2023–25, Plymouth 2025 (12 with a usable tube) and Penzance 2023–25 (3 gap cases). In every station-year, qualifying sites rank ahead of flagged ones.

## D35. The model
- **Status:** superseded by D61 and D62 (2026-12-15): the baseline is no longer always in the model, and the candidate list has changed.
- **Decision:** Linear mixed-effects model. Outcome: the background tube's annual mean as published. Always included: the baseline (fixed effect) and a random intercept per station. Candidate add-ons: (a) Defra LAQM NO2 for the station's 1 km square and year; (b) traffic load within 100 m or 300 m; (c) bus/coach stops within 100 m or 300 m; (d) OSM taxi ranks within 100 m or 300 m; (e) distance to the nearest major road; (f) mean distance to the stand-in sites used in the baseline. At most 4 add-ons, never both radii of one type.
- **Why:** the random intercept handles repeated years of the same station; the cap of 4 keeps the model within what about 100 stations can support.

## D36. Testing every allowed combination
- **Status:** superseded by D66 (2026-12-15): forward selection with at most 3 predictors replaces the search over 172 combinations.
- **Decision:** Test every allowed combination of add-ons, including none: 172 combinations (1 with none, 9 with one, 33 with two, 63 with three, 66 with four). Without the cap of 4 there would be 216.
- **Why:** a full search with the choice itself tested out of sample (D38) avoids picking add-ons by judgement.

## D37. Rows used for fitting and testing
- **Status:** still in force (restated in D67).
- **Decision:** Station-years with a usable background tube, full-year and annualised (D29), excluding flag-`c` tubes, the 24 gap cases and rows with fewer than 2 qualifying sites: 284 rows, 101 stations (222 full-year, 62 annualised).
- **Why:** annualised tubes are RSSB's published values for years with at least 3 months of data; dropping them would lose 8 stations entirely (D39 checks their effect).

## D38. Testing scheme
- **Status:** superseded by D67 (2026-12-15).
- **Decision:** Nested cross-validation grouped by station, so the step that chooses the add-on combination is itself tested out of sample. Two scenarios: (1) a station with other years available: one year is hidden, the station's other years stay in training; (2) a new station: all its years are left out. Metrics: bias (mean error), mean absolute error and share within ±5 µg/m³, with confidence intervals from a bootstrap that resamples stations. Baseline and model are scored on exactly the same rows. Fold numbers and runtime to be agreed.
- **Why:** grouping by station stops a station's other years leaking into its test; the two scenarios match the two kinds of real gap.

## D39. Robustness checks
- **Status:** superseded by D69 (2026-12-15).
- **Decision:** (i) report scores separately for full-year and annualised rows; (ii) refit the chosen model on full-year rows only and compare coefficients; (iii) report how often each add-on is selected across testing rounds; (iv) later, swap PCM and the 3 × 3 block in for the LAQM map value.
- **Why:** shows whether annualised values or the choice of map drive the result, and how stable the selection is.

## D40. Applying the winner
- **Status:** still in force.
- **Decision:** Apply the winning method to the 24 gap cases, carrying uncertainty ranges through to the rail contribution.
- **Why:** the purpose of the project is to fill these real gaps.

## D41. Baseline columns added to Step 6
- **Decision:** `station_year.csv` gains `baseline_no2` (plain mean NO2 of all qualifying stand-in sites, D34) and `baseline_mean_dist_km` (mean distance to those sites, add-on f). Both blank with fewer than 2 qualifying sites (15 station-years). Supersedes D30 for the baseline only.
- **Why:** they are inputs every Stage 2 fit needs; the existing `mean_dist_2/3/4_km` columns fix the number of sites, while the baseline uses however many qualify.

## D42. Modelling package and fitting method (Stage 2)
- **Status:** still in force (D61).
- **Decision:** `lme4::lmer`, fitted by REML.
- **Why:** lme4 is the standard, fast package for linear mixed models; REML is the standard for final fits, and the winner is picked by out-of-sample error, not likelihood.

## D43. Transforming skewed covariates (Stage 2)
- **Status:** superseded by D62 (2026-12-15).
- **Decision:** log-transform the skewed add-ons: `log(x + 1)` for traffic load and bus/coach counts, `log(x)` for distance to the nearest major road and mean distance to the stand-in sites. No extra yes/no term for zeros (traffic load within 100 m is 0 for 157 of the 284 modelling rows).
- **Why:** stops a few stations with huge traffic dominating; a zero indicator would use up one of the four add-on slots.

## D44. Taxi-rank form (Stage 2)
- **Status:** superseded by D62 (2026-12-15): taxi present/absent is no longer a candidate.
- **Decision:** present/absent within 100 m (`taxi_100m`), count within 300 m (`n_taxi_300m`, log(x + 1) as in D43).
- **Why:** counts within 100 m are only 0–2, while within 300 m they range 0–11.

## D45. Scaling (Stage 2)
- **Status:** still in force (restated in D66).
- **Decision:** centre and scale every add-on using the training rows of each test round only.
- **Why:** comparable coefficients and stable fits without test data leaking into training.

## D46. Score for choosing the winning combination (Stage 2)
- **Status:** superseded by D66 (2026-12-15); mean absolute error stays the inner-loop score.
- **Decision:** mean absolute error in the inner loop.
- **Why:** it is the headline score, in µg/m³, and less driven by a few large errors than squared error.

## D47. Add-on (e) (Stage 2)
- **Status:** superseded by D62 (2026-12-15): nearest-road traffic is removed from the candidates.
- **Decision:** distance to the nearest major road only; that road's traffic (`nearest_major_road_aadf`) is kept in reserve.
- **Why:** keeps (e) a single option, so the 172 combinations (D36) stand.

## D48. Rail-leakage check (Stage 2)
- **Status:** folded into check (v) by D83 (2026-12-15).
- **Decision:** keep the in-station NO2 check (D31 columns) as a later check, outside the main comparison.
- **Why:** the columns exist and it may explain errors, but it is not part of the baseline-versus-model question.

## D49. First look without a model (Stage 2)
- **Status:** superseded by D69 (2026-12-15): the nearby-sites average and the Defra map are now scored methods (D58, D59).
- **Decision:** `R/13_stage2_first_look.R` compares `baseline_no2` and `laqm_no2` with the tube on the 284 model rows (bias, MAE, share within ±5 µg/m³, correlation), for all, full-year and annualised rows. Output: `results/stage2/first_look.csv`.
- **Why:** shows what the simplest estimates achieve before any model is fitted.

## D50. Testing implementation (Stage 2)
- **Status:** superseded by D67 (2026-12-15). Its fold numbers, seed scheme and round structure are carried into D67; the code (R/14-R/16) implements the earlier design.
- **Decision:** `R/14_stage2_functions.R` (shared definitions), `R/15_stage2_testing.R` (testing), `R/16_stage2_results.R` (scores and checks). 10 outer station groups, 5 inner station groups, 5 repeats. Seeds: master 20261214; the outer grouping for repeat r uses 20261214 + r; the inner grouping of an outer round uses 20261214 + 1000r + 100 × scenario + round number. Seeds are fixed before work is shared across cores, so results do not depend on the number of cores. Scenario 1 has one outer round per station group and year (hiding that year at the group's stations with other years); its inner loop does the same within the training rows. Unseen stations are predicted at the population level (station intercept 0); stations in training use their own estimated intercept. The baseline enters unscaled; add-ons are centred and scaled on each training set (D45). Ties in inner-loop MAE go to the combination with fewer add-ons. Singular fits are allowed and recorded.
- **Why:** follows D38 exactly; the seed scheme makes any single round re-runnable on its own.
- **Runtime:** about 7.5 ms per fit on an Apple M4 whatever the combination; about 730,000 fits. The full run (2026-12-14) took 30.5 minutes on 8 cores.
- **Reproducibility check:** two outer rounds (repeat 3 scenario 2 round 7; repeat 4 scenario 1 round 22) re-run on their own gave the same chosen combination, identical inner-loop MAE and predictions identical to within 4 × 10⁻¹⁵.

## D51. Confidence intervals (Stage 2)
- **Status:** superseded by D68 (2026-12-15).
- **Decision:** 1,000 bootstrap resamples of stations (seed 20261215), percentile 95% intervals, for each estimate and for the differences model_none − baseline and model_selected − model_none. Predictions from the 5 repeats are pooled, so each hidden row counts once per repeat.
- **Why:** stations, not station-years, are the independent units (D38); the differences are the main findings.

## D52. Check (ii) scaling
- **Status:** superseded by D69 (2026-12-15).
- **Decision:** The most-often-selected combination in each scenario is fitted to all 284 rows and to the 222 full-year rows, with add-ons scaled using the all-row mean and SD in both fits.
- **Why:** the same scaling makes the two sets of coefficients directly comparable.

## D53. Results recorded, nothing applied yet (Stage 2)
- **Status:** the results it describes come from the superseded design (D33-D54) and are kept for the record until the new design is run.
- **Decision:** Results tables are saved in `results/stage2/` with a README describing each file. The winner is not yet applied to the 24 gap cases (D40 is the next step), and no method is declared the winner until the user has reviewed the results.
- **Why:** the choice between the no-add-ons model and the selected model depends on how the results are read (see the results README).

## D54. Correlation and the Defra map as a fourth scored method (Stage 2)
- **Status:** superseded by D59 and D68 (2026-12-15).
- **Decision:** `R/16` also reports the Pearson correlation between each estimate and the tube, with the same station-level bootstrap intervals, and scores the Defra LAQM map value (`laqm_no2`, used as is) as a fourth method on exactly the same hidden rows as the other three, from the saved predictions (no refitting). The two comparisons in `differences.csv` are unchanged, with correlation added as a metric.
- **Why:** correlation shows whether an estimate ranks stations correctly even when its level is off; the map is the obvious independent alternative to the average of nearby sites.

## Stage 2 design (2026-12-15; D55-D69)
Agreed by the project owner on 2026-12-15. It replaces the first Stage 2 design (D33-D54); entries
above marked "superseded" are kept as a record. Short citations are given as agreed; the full
reference list is to be compiled and checked before the technical note (D84).

## D55. The question and the two situations (supersedes D33)
- **Status:** wording of the question revised by D70 (missing, or less than 3 months).
- **Question:** when a station's background tube has less than 3 months of data in a year, RSSB cannot annualise it and leaves the year empty. How well can that year be estimated, and by which method?
- **Two situations, tested equally:** (1) the station has other usable years; (2) a new station with none.
- **Why two:** they need different information. In (1) the station's own record is available, so the station's persistent difference from its surroundings can be learned; in (2) it cannot, and only external information is available. Of the 24 gap cases (D29), 4 are situation 1 (London Euston 2024, Glasgow Queen Street 2024, Liverpool Lime Street 2025, Nottingham 2025) and 20 are situation 2, so a method that only works in (1) would fill few real gaps.
- **Why six methods:** each is a plausible way to fill the gap, from the simplest reference to a fitted model, so the result shows how much each extra source of information is worth. All are scored on exactly the same hidden rows (D67, D68).

## D56. Method 1: average station
- **Decision:** the estimate is the mean `bg_no2` of the training rows.
- **Why:** it uses no information about the station at all, so it is the reference any method must beat to show it adds anything. This is the climatology baseline used in forecast verification (Rasp et al. 2020, WeatherBench).

## D57. Method 2: station's other years
- **Decision:** the estimate is the mean `bg_no2` of the same station's other usable years in the training rows. Situation 1 only.
- **Why:** this is the persistence baseline (Rasp et al. 2020). The mechanism: a station's background tube sits in a fixed place, and the spatial pattern of NO2 (which places are higher than others) is stable over years (Cesaroni et al. 2012), so a station's own past is a strong guide. It ignores year-to-year changes common to all sites.

## D58. Method 3: nearby sites (supersedes D34's role as the single baseline)
- **Decision:** `baseline_no2` as it is (definition in D34 and D41: plain mean of the qualifying stand-in sites, 2-4 sites within the rules).
- **Why:** using suitable nearby monitoring is the first option in Defra's Local Air Quality Management Technical Guidance TG22 (para 7.65); the site rules (background type, data capture, distance) follow TG22 Box 7-9 (D12-D15). It carries the same year's regional level and weather, but not the station's local sources.

## D59. Method 4: Defra map (supersedes the map part of D54)
- **Decision:** `laqm_no2` as it is (LAQM 2021-based map, the station's 1 km square and year; D17, D20).
- **Why:** TG22 paras 7.65 and 7.73 give the Defra background maps as the standard source of background concentrations where monitoring is not available. The map covers every station, but is a 1 km average modelled from emissions and projected from 2021, so it can miss local sources.

## D60. Method 5: adjusted map
- **Decision:** `laqm_no2` × a factor learned from the training rows only: mean `bg_no2` / mean `laqm_no2`.
- **Why:** in the first look (D49) both the map and the nearby-sites average were on average about 8 µg/m³ below the tubes (bias −8.2 and −8.4 on the 284 rows), while the map ranked stations better (correlation 0.40 against 0.11). Scaling the maps by their average under-prediction against local measurements follows Air Quality Consultants (Marner 2016), and TG22 para 7.73 allows the maps to be compared with local measurements. One ratio fitted on training rows only keeps it a fair out-of-sample test.

## D61. Method 6: mixed-effects model (supersedes D35; D42 stands)
- **Decision:** `lme4::lmer`, fitted by REML (D42): `bg_no2 ~ selected predictors + (1 | station_code)`. Always included: the intercept and the station random intercept. Predictors are chosen from the candidates in D62 by D66; zero predictors is allowed.
- **Why:** this is a land use regression structure (ESCAPE: Beelen et al. 2013; Wang et al. 2014) with a random effect per location for repeated measurements at the same place (Kerckhoffs et al. 2022). The random intercept lets situation 1 use the station's own record; for an unseen station (situation 2) the prediction is at population level (intercept 0), as in D50.
- **Change from D35:** the nearby-sites average is no longer forced into the model; it is a candidate like the others (D62 b).

## D62. Model candidates and their forms (supersedes D35's list, D43, D44, D47)
- **Decision:** 8 candidates:
  - (a) `laqm_no2`, Defra map, untransformed;
  - (b) `baseline_no2`, nearby-sites average, untransformed;
  - (c) `traffic_load_300m`, log(x + 1);
  - (d) `nearest_major_road_m`, log(x);
  - (e) `n_bus_300m`, log(x + 1);
  - (f) `n_taxi_300m`, log(x + 1);
  - (g) `baseline_mean_dist_km`, log(x), only available once (b) has been selected;
  - (h) station footfall, `footfall_entries_exits` (D65), log(x).
- **Removed from the menu:** all 100 m versions, `nearest_major_road_aadf`, and taxi present/absent.
- **Why each:**
  - (a), (b): the two independent estimates of the regional background (D58, D59); in the model their coefficients can correct their level and scale.
  - (c), (d): road traffic is the main local NO2 source in UK towns; traffic load and distance to the nearest major road are the two traffic terms kept in ESCAPE models (Wang et al. 2014; D25, D27). Concentrations fall off within a few hundred metres of a road (Karner et al. 2010; HEI 2010).
  - (e): buses idling and pulling away at stops are a local source near stations (Shoari et al.; RSSB's AQMN report).
  - (f): taxi ranks at stations are a local source (RSSB's AQMN report; the reports group taxi-rank tubes with roadside ones as road-dominated, D31).
  - (g): the nearby-sites average is less reliable when its sites are far away; distance only means something as a correction to (b), so it may enter only after (b).
  - (h): busier stations generate more taxis, drop-offs and buses. This is reasoned from mechanism; no published study was found that uses station footfall for NO2.
  - Logs: stop a few very busy places dominating; +1 where zeros occur (traffic load is 0 within 300 m for 19% of the 284 model rows, taxi ranks for 12%, bus stops for none).
- **Why the removals:** one radius per source (D63). `nearest_major_road_aadf` overlaps traffic load (c). Taxi present/absent is a cruder form of (f).

## D63. 300 m buffers (supersedes the two-radius use of D23 in Stage 2; D23 stands for the Stage 1 data)
- **Decision:** buffer covariates at 300 m only.
- **Why:** the station point (D9) is not the tube's position, and the tube's position is uncertain by roughly 50-100 m (reports give a description, not coordinates), which is large against a 100 m buffer. At 100 m many values are zero (traffic load in 55% of the 284 model rows, taxi ranks in 31%, bus stops in 9%). 300 m sits within the distance over which near-road pollution decays (Karner et al. 2010; Liu et al. 2019; HEI 2010) and is one of ESCAPE's set buffer sizes (Beelen et al. 2013). Using one radius also halves the candidates, which matters with about 101 stations (D66). 500 m is a check (D69 viii).

## D64. Candidates considered and left out
- **Land use** (e.g. built-up or industrial area within a buffer): a proxy for emissions, used in ESCAPE models. Around railway stations land use is almost uniformly urban, so it varies little between our stations, and the emissions it stands for are already in the Defra map (a) and the direct traffic, bus and taxi terms.
- **Population density:** a proxy for domestic and commercial emissions and local traffic, already part of the map's area sources. Around stations, resident population poorly reflects daytime activity; footfall (h) measures that activity directly.
- **Car parks:** drop-off and parking traffic is a plausible source, but no consistent national source of car-park size near stations was checked for this project, and footfall (h) captures much of the same activity.
- **Weather:** annual means at nearby sites already carry that year's regional weather (b), and weather varies little within a station's neighbourhood, so a station-level weather term would add little beyond (b) and the year-to-year spread.
- **Tube position** (height, distance from the kerb, sheltering): the reports give only a text description, not consistent measurements, so it cannot be coded reliably for all stations. Its uncertainty is the reason for 300 m buffers (D63).
- **Shared reason:** at most 3 predictors can be supported (D66), so each extra candidate makes selection noisier.

## D65. Station footfall (Stage 1, Step 6)
- **Decision:** add ORR "Estimates of station usage" to `station_year.csv`: entries + exits (not interchanges), from Table 1415a (time series by station). Calendar year Y is matched to the ORR financial year April Y to March Y+1 (2023 → April 2023 to March 2024). Matched on the real CRS code (`crs`, D8) to ORR's three-letter code.
- **Source:** Office of Rail and Road, Estimates of station usage, Table 1415, April 1997 to March 2026, initially published 09:30 on 19 November 2026 (cover sheet; no revisions), https://dataportal.orr.gov.uk/statistics/usage/estimates-of-station-usage/ (Open Government Licence v3.0). Downloaded 2026-12-15; SHA-256 and size in `data/raw/orr/manifest.csv`. `R/11b_download_station_usage.R` keeps the full file out of git and commits an extract of every station's 2022-23 to 2025-26 values; it does nothing on later runs unless `ORR_REFRESH=true`.
- **Why entries + exits, not interchanges:** people who enter or leave the station are the ones who arrive by taxi, car or bus; interchanging passengers stay inside.
- **Why the April-start year:** 9 of the 12 months of ORR year April Y to March Y+1 fall in calendar year Y, the most overlap of the two choices.
- **Result:** all 117 AQMN stations matched in all four years (320 of 320 station-years), and every ORR name agrees with the AQMN name once case and punctuation are ignored. No station is unmatched.
- **Caution:** ORR marks April 2022 to March 2023 as a break in series: from April 2023 the method adds split tickets and changes how "London Terminals" tickets are allocated to stations. Calendar 2022 therefore uses the older method (`footfall_break_in_series = TRUE`). Across the 117 stations, the 2022-23 to 2023-24 change (median +9%, range −2% to +31%) is similar to the 2023-24 to 2024-25 change (median +10%), so the break is not obvious in these stations overall (D77).

## D66. Selecting the model's predictors (supersedes D36 and D46; D45 stands)
- **Decision:** forward step-by-step selection, at most 3 predictors. Starting from no predictors, at each step add the candidate that gives the lowest inner cross-validated mean absolute error, giving the best model with 0, 1, 2 and 3 predictors. Then choose the smallest of these whose MAE is within one standard error of the lowest (one-SE rule). Done separately for situation 1 and situation 2. Transforms (D62) have no fitted parameters; centring and scaling are fitted on training rows only (D45).
- **Why at most 3:** with about 101 stations, Riley et al.'s sample-size reasoning for prediction models limits how many parameters can be estimated without overfitting; check (x) (D69) recomputes this with `pmsampsize`.
- **Why forward selection:** with 8 candidates and a cap of 3, the path is short and cheap, and every step is itself tested out of sample (D67).
- **Why one-SE:** among models that score about the same, the smallest is less likely to have been chosen by chance (Hastie, Tibshirani & Friedman, The Elements of Statistical Learning).
- **Why MAE:** it is the headline score, in µg/m³, and less driven by a few large errors than squared error (as D46).

## D67. Testing (supersedes D38 and D50; D37 stands)
- **Decision:** nested cross-validation grouped by station: 10 outer station groups, 5 inner, 5 repeats, with recorded seeds. Situation 1 hides one year at stations with other years (their other years stay in training); situation 2 hides whole stations. Selection (D66) runs inside every outer training set, so the choice of predictors is tested too.
- **Rows (as D37):** usable background tubes, full-year and annualised; excluding flag `c`, the 24 gap cases and rows with fewer than 2 qualifying sites: 284 rows, 101 stations. Situation 1 scores the 248 rows (65 stations) with at least one other usable year; situation 2 scores all 284.
- **Same rows for every method:** methods 1-6 are scored on exactly the same hidden rows in each situation (method 2 in situation 1 only).
- **Why:** grouping by station stops a station's other years leaking into its own test; the two situations match the two kinds of real gap (D55); repeats show how much the random grouping matters.

## D68. Scores and intervals (supersedes D51 and D54)
- **Decision:** bias (mean error, estimate minus tube), mean absolute error, share within ±5 µg/m³, and Pearson correlation, each with a 95% interval from 1,000 bootstrap resamples of stations; plus intervals on each method's difference from the model (method 6).
- **Why:** bias shows systematic over- or under-estimation; MAE is the typical error in µg/m³; ±5 µg/m³ is a practical tolerance; correlation shows whether a method ranks stations correctly even when its level is off. Stations, not station-years, are the independent units, so resampling is by station; differences from the model are the main findings.

## D69. Checks (supersedes D39, D49 and D52)
- (i) drop-one importance: how much the selected model's error changes when each of its predictors is removed;
- (ii) how often each candidate is picked across outer rounds, and at which step;
- (iii) coverage of 95% prediction intervals: the share of hidden rows inside their interval;
- (iv) what the background error means for published rail contributions (rail contribution = tube minus background, so a background error passes straight into every rail contribution at that station);
- (v) where it fails: biggest errors by station;
- (vi) 2022-only stations against long-running stations;
- (vii) annualised against full-year rows;
- (viii) 500 m versions of traffic, bus and taxi in place of 300 m;
- (ix) the PCM map in place of LAQM;
- (x) Riley minimum sample size via the `pmsampsize` package with our numbers.
- **Why:** (i)-(ii) show which information matters and how stable the choice is; (iii)-(iv) whether the stated uncertainty can be trusted where it is used; (v)-(vii) whether results hold across kinds of station and data quality; (viii)-(ix) whether the 300 m and LAQM choices drive the result; (x) whether the cap of 3 predictors is justified.

## Answers to the Stage 2 open questions (2026-12-15; D70-D87)
The project owner accepted all 18 recommendations in `STAGE2_OPEN_QUESTIONS.md` (now removed),
with additions to Q6, Q11 and Q15. One entry per question.

## D70. Wording of the question (Q1; revises D55)
- **Decision:** the gap is a year whose background tube is **missing, or has less than 3 months of data**.
- **Why:** of the 24 gap cases, 3 have less than 3 months (flag `c`); 21 have no background tube at all. The methods are the same either way.

## D71. Prediction intervals (Q2)
- **Decision:** main: empirical. In each outer round, the errors (estimate minus tube) each method makes on the hidden rows of that round's inner loop give the 2.5% and 97.5% quantiles; the interval for the tube is [estimate − q97.5, estimate − q2.5]. Separately for each method and situation. For the model, also an analytic interval: normal, ±1.96 × √(fixed-effect variance at the row + station variance (unseen station) or the station intercept's conditional variance (station in training) + residual variance).
- **Why:** the empirical interval works the same way for all six methods and includes the uncertainty of choosing predictors; the analytic one ignores selection and uncertainty in the variance estimates, so it is reported for comparison only.

## D72. Standard error in the one-SE rule (Q3)
- **Decision:** station-level: average the best model's absolute inner-loop errors within each station, then SD of those station means / √(number of stations).
- **Why:** stations are the independent units; 5 fold MAEs give a very noisy SE; row-level SE treats a station's years as independent and understates it.

## D73. Forward path details (Q4)
- **Decision:** the path is always built to 3 predictors, even if a step raises inner MAE; (g) counts as one of the 3 and can be added only at a step after (b) is in; ties go to the candidate listed first (a to h); inner MAE is pooled over all hidden inner rows, each once.

## D74. Inner loop and seeds (Q5)
- **Decision:** situation 1's inner loop hides one year at a time within inner station groups (as D50); situation 2's hides whole inner groups. Seeds as D50: master 20261214; outer grouping for repeat r uses 20261214 + r; the inner grouping of an outer round uses 20261214 + 1000r + 100 × situation + round number. Bootstrap seed 20261215 (as D51).
- **Why:** the inner loop tests the same task as the outer; the same station groups as the earlier run allow row-by-row comparison.

## D75. Final model, simplicity order and the winner rule (Q6)
- **Final model:** for each situation, the same forward selection and one-SE rule run on all 284 rows (inner loop of 5 station groups, seed 20261214). This is the model that would be applied to gap cases.
- **Simplicity order, simplest first** (by how much machinery lies behind the number):
  1. **Average station:** one mean of training tubes; no information about the station.
  2. **Station's other years:** one mean per station from its own tubes (situation 1 only).
  3. **Nearby sites:** an unfitted average of same-year measurements at 2-4 monitoring sites.
  4. **Defra map:** an unfitted value from a national model (emission inventory, dispersion and calibration chain, projected from 2021): more machinery than averaging measurements, and nothing fitted here.
  5. **Adjusted map:** the map plus one ratio fitted on training rows.
  6. **Mixed-effects model:** intercept, station random effect and up to 3 fitted predictors.
- **Winner rule (fixed before results):** within each situation, let B be the method with the lowest MAE. The winner is the simplest method S, at or before B in the order above, for which the 95% station-bootstrap interval of MAE(B) − MAE(S) is **not** entirely below zero. (S = B always qualifies, so a winner always exists; if B is clearly better than every simpler method, B wins.) Situation 1 and situation 2 each get their own winner.
- **Correlation is always reported alongside the winner**, so a method that wins on MAE by predicting near the average is visible as such.
- **Why:** decided in advance, it cannot be bent to the results; it prefers simple methods unless the evidence clearly separates them.

## D76. Rows with fewer than 2 qualifying nearby sites (Q7)
- **Decision:** kept out of the main testing (D37). Scored as a small separate check: the 12 usable rows (Aberdeen 2023-25, Carlisle 2022, Holyhead 2022-25, Inverness 2023-25, Plymouth 2025), with methods 1, 2 (where the station has rows in the 284), 4, 5, and the final model, or, if it uses (b) or (g), the final model chosen without (b) and (g). In the final step (D40, not yet done), Penzance 2023-25 is estimated with the winning method if it does not need nearby sites, otherwise with the best-scoring one that does not, reported separately.

## D77. Footfall year matching (Q8)
- **Decision:** year-matched as in D65; no extra check for ORR's break in series.
- **Why:** on a log scale the break and year-to-year changes are tiny next to the differences between stations.

## D78. 500 m data for check (viii) (Q9)
- **Decision:** a new OpenStreetMap snapshot of taxi ranks within 500 m (separate files; the 14 December 300 m snapshot stays the source of the main values), with a report of whether the new snapshot's 300 m counts match the old. `station_covariates.csv` gains `n_bus_500m`, `n_taxi_500m`, `traffic_load_500m` and `major_road_m_500m`.

## D79. Drop-one importance (Q10)
- **Decision:** on the final model (D75): with its predictors fixed, compute the outer cross-validated MAE on the same outer splits (all repeats), then again without each predictor in turn; report the rise in MAE with a paired station-bootstrap interval.

## D80. Rail contributions (Q11)
- **Decision:** for each hidden station-year, recompute the published rail contributions of its in-station tubes (D31 rule) with each method's estimate in place of the background tube. Report (1) the change in µg/m³ (mean and median absolute change, which equal the background error at that station), (2) the change as a share of the published rail contribution (median), and (3) the share of tubes whose rail contribution changes sign.
- **Why µg/m³ as well (owner's addition):** shares are misleading where the rail contribution is near zero.

## D81. 2022-only and long-running stations (Q12)
- **Decision:** from `aqmn_years`: 2022-only = tubes in 2022 only (45 stations); long-running = tubes in all four years (60); others (12) reported as "other". 2022-only stations appear only in situation 2.

## D82. Bootstrap details (Q13)
- **Decision:** pool the 5 repeats' predictions (each row counts once per repeat); differences between methods are paired (same resampled stations); method 1's correlation is reported as not applicable, since it predicts nearly the same value for every row.

## D83. Rail-leakage check (Q14; D48 folded into check v)
- **Decision:** check (v) also compares each station's mean error with its in-station NO2 (D31 columns).
- **Why:** if rail emissions leak into the background tube, the stations with the largest under-estimates should have high in-station NO2.

## D84. References (Q15)
- **Decision:** before the technical note, compile full references and check each cited paragraph or finding against the source. TG22 paragraph and box numbers refer to **LAQM Technical Guidance TG22, version 2.0 (May 2025)**.

## D85. Fitting problems (Q16)
- **Decision:** as D50: singular fits allowed and recorded; convergence warnings counted and recorded; a fit that fails outright stops the run.

## D86. Code and old results (Q17)
- **Decision:** `R/13`-`R/16` are replaced by the new design; the earlier results move to `results/stage2_superseded/`. Git keeps the old scripts.

## D87. Runtime (Q18)
- **Decision:** run everything in full, with no shortcuts.

## D88. Stage 2 implementation (2026-12-15)
- **Scripts:** `R/13_stage2_functions.R` (shared definitions), `R/14_stage2_testing.R` (nested testing of the six methods, for the main analysis and the 500 m and PCM variants), `R/15_stage2_final_model.R` (final model, drop-one, rows with too few nearby sites, Riley), `R/16_stage2_results.R` (scores, winner, checks). Output in `results/stage2/` (README there).
- **Choices made in building, within the agreed design:**
  - All candidates, including (a) and (b), are centred and scaled on the training rows (D45); this does not change predictions.
  - Methods' inner-loop errors for the empirical intervals (D71) come from the same inner rounds as the model selection; for the model they are the chosen path model's inner errors.
  - The final model's selection (D75) uses 5 station groups with seed 20261214, as an inner loop on all rows.
  - Check (ix) replaces the map for methods 4 and 5 and for candidate (a); check (viii) replaces candidates (c), (e), (f) with their 500 m versions. Each variant is a complete re-run with the same seeds, so rows and splits match the main run.
  - Check (x): `pmsampsize` for a continuous outcome with the outcome's mean and SD on the 284 rows, 3 and 8 parameters, assumed R² of 0.1, 0.2, 0.3 and 0.5 plus each situation's cross-validated R² (1 − SSE/SST of the model on hidden rows); every criterion is saved, since criteria 3–4 (precision of the residual SD and mean) rather than overfitting set the overall minimum.
  - Check (iv) uses the published rail contribution of each in-station tube (D31 rule); the share and sign change use only tubes whose published value is not zero.
- **Runtime (8 cores, Apple M4):** testing 15 minutes for the three variants (about 81,000 fits each), final model 3 minutes, results 1 minute. 5 convergence warnings in 243,195 fits; no singular outer fits.
- **Dry run (`STAGE2_DRY_RUN=true`):** 1 repeat, main variant, 200 bootstrap resamples. It showed no errors in the checks; it found two coding errors (a one-dimensional array column and a masked variable name), both fixed before the full run.
- **Reproducibility check (2026-12-15):** the main variant of `R/14` re-run with the same seeds on 6 cores instead of 8 gave byte-identical `predictions.csv.gz` and `selections.csv`; re-running `R/15` and `R/16` reproduced every output file byte for byte.

## D89. Combined method "nearby sites unless busy" (situation 2; added 2026-12-15, after seeing the main Stage 2 results)
- **Added after the results.** This method was defined after the main Stage 2 results had been seen. It follows from the planned check (vi) (2022-only against long-running stations, D81), which showed the average station 7.0 µg/m³ too high at stations with one usable year, where the nearby-sites average was unbiased, and the reverse at long-running stations. Because it was chosen with knowledge of the results, its scores are not an independent test in the way methods 1-6 are, and it does not enter the winner rule (D75) retrospectively.
- **Decision:** situation 2 only. If the station's ORR footfall that year (`footfall_entries_exits`, D65) is above 20 million, or there is no nearby-sites value (fewer than 2 qualifying sites), use the average-station estimate (method 1); otherwise use the nearby-sites average (method 3).
- **Scoring:** on the existing situation 2 hidden rows of the main run, from the saved predictions of methods 1 and 3 (no refitting), against the average station: bias, MAE, share within ±5, correlation, each with a 1,000-sample station-bootstrap 95% interval (seed 20261215, as D74); the same by number of usable years (1-4); the paired MAE difference (combined minus average station); the number of rows and stations each side of the cut-off. Sensitivity only, not for choosing the cut-off: overall MAE at cut-offs of 10 and 40 million.
- **Note:** every test row has a nearby-sites value (D37), so the "no nearby-sites value" branch is never used in testing; it matters only for Penzance in the final step.
- **Not yet applied** to the 24 gap cases. Script `R/17_stage2_combined_method.R`; outputs in `results/stage2/combined_method/`.

## D90. Fill the 24 gap cases with the Stage 2 winners (2026-12-15)
- **Decision:** fill the 24 gap cases (D40) with the winners chosen by the pre-set rule (D75), with no change to any Stage 2 output.
  - Situation 1 (4 gaps, at stations with usable years among the 284 model rows): method 2, the mean of the station's usable model rows.
  - Situation 2 (20 gaps): method 1, the mean of all 284 model rows.
- **Rejected alternative:** "nearby sites unless busy" (D89) was tested and rejected. It was defined after seeing the results, and its overall MAE was 8.81 against 5.20 for the average station (difference +3.61, 95% range 2.42 to 4.67).
- **2022-only stations:** the 8 situation 2 gaps at stations monitored only in 2022 (ADV, CBG, CRG, ELY, IPS, KET, SSD, WIM) also show the nearby-sites average (method 3). This is a flagged comparison, not the estimate. Flag: "at 1-year test stations the average-station method read about 7 µg/m³ high (MAE 7.3); nearby sites was unbiased (MAE 4.4)".
- **Intervals:** the empirical 95% interval (D71), the one whose coverage was checked in Stage 2 (check iii: station's other years 93.9%, average station 94.4%). It is built as in testing, with all 284 rows as the training set: the 2.5% and 97.5% quantiles of the method's errors over the inner-loop rounds used by R/15 (5 station groups, seed SEED) are subtracted from the estimate. Both winning methods have a checked interval.
- **Rail contribution:** mean in-station NO2 minus the estimated background, with the background interval carried through. The in-station mean is treated as measured, so tube uncertainty is not included. In-station tubes follow D31 rules (2) and (3): not a taxi rank, roadside or bus stop, and not <25% capture. Rule (1), a published rail contribution, is dropped because gap cases have no background and so no published value. Flagged where the interval crosses zero.
- **No rail contribution:** London Euston 2024, Liverpool Lime Street 2025 and Nottingham 2025 have no in-station tube with ≥25% capture, so they get no rail contribution.
- Script `R/18_gap_fill.R`; outputs in `results/gap_fill/`.

## D91. In-station tubes for the gap-case rail contributions (2026-12-15; accepted after D90 was run)
- **Decision:** for the 24 gap cases, a tube counts as in-station if it has at least 25% capture (not flag c) and is not a taxi rank, roadside or bus stop (D31 rules 2 and 3). The D31 requirement for a published rail contribution (rule 1) is dropped, because no gap case can have one: there is no background value. D31 is unchanged for the station-year columns in `station_year.csv`.
- **Uncertainty:** the rail-contribution intervals carry through only the background estimate's 95% interval. They ignore error in the in-station tubes themselves.
- Applied in `R/18_gap_fill.R` (D90); outputs unchanged.

## D92. Repository tidy-up before publishing (2026-12-16)
- **RSSB reports out of git:** the two AQMN report PDFs are no longer committed, because RSSB's reuse terms are not confirmed. They now sit, ignored by git, in `data/raw/rssb/` (`R/01` reads them there and stops with a pointer if they are missing); `data/raw/rssb/README.md` gives titles, dates, source and SHA-256 (unchanged from D1). The extracted `data/processed/aqmn_tubes.csv` and other processed tables stay committed for now. The files remain in earlier commits of the git history.
- **Removed:** `results/stage2_superseded/` (earlier Stage 2 design, D33-D54; still in git history) and an empty `R/.Rapp.history`.
- **Licences:** code under MIT (`LICENSE`); a "Data sources and credits" section in `data/README.md` gives each dataset's attribution, the ODbL share-alike requirement for the taxi-rank counts, the openair citation, and flags Air Quality England's terms as unconfirmed.

## D93. Technical note build (2026-12-16)
- **Document:** `report/technical_note.qmd`, rendered to `report/technical_note.pdf` (4 pages of A4, 11 pt). Reader: an air quality specialist; sections as requested (summary, problem, data, method, results, filled gaps, what the analysis suggests, limitations, reproducibility, software and references).
- **Renderer:** Quarto 1.11.9 (official macOS release, checksum-verified, unpacked to `~/Applications/quarto`; not part of the repository) with its bundled **Typst** engine. The LaTeX route was tried first and failed: this Mac's TinyTeX lacks the `caption`, `titlesec` and KOMA-Script packages Quarto needs, and Typst needs no extra downloads. Figures use R's Quartz PDF device (`quartz_pdf`), because the Cairo device needs XQuartz, which is not installed; on Linux or Windows change `dev` to `cairo_pdf` or `pdf`.
- **R packages:** `knitr` and `rmarkdown` added to `renv.lock` (needed by Quarto's R engine); no existing package changed. `report/.Rprofile` points R at the project's renv library, because Quarto runs R inside `report/`.
- **Numbers:** every result in the text, tables and figures is computed when the note renders, from `results/` and `data/processed/` (and the bootstrap count from `R/16`). Figure 2 recomputes the per-tube rail-contribution changes from `predictions.csv.gz` and the tube table, and the render stops unless its medians equal those in `results/stage2/rail_contribution.csv`. Written as text, not read from files: the fixed design settings (three months, 85% capture, 80 km, 300 m, 25% capture, ±5 µg/m³, 95%), and the bibliographic details of references.
- **Content choices:** Figure 2 (cumulative share of tubes by size of rail-contribution change, against published rail contributions) is included because the note fits in 4 pages with it. References not recorded in full in this log were completed from the publications: Marner B. (2016) *Deriving background concentrations of NOx and NO2*, Air Quality Consultants. Kerckhoffs et al. (2022) was removed from the note's references: it was cited only for the per-station random intercept (D61), which could not be confirmed from the paper. The repository link is a placeholder.
- **Citations (2026-12-16):** references are cited author–year where used (TG22 paras 7.65, Box 7-9 and 7.73; Marner 2016; Bates et al. 2015 for lme4, added; Riley et al. 2019; Hastie et al. 2009; Carslaw & Ropkins 2012). Rasp et al. 2020, Beelen et al. 2013, Cesaroni et al. 2012 and Wang et al. 2014 were removed: no sentence in the note makes the claims they support. Author: Finlay Miller.
- **README figure (2026-12-16):** Figure 1's code moved to `report/figures.R`; the note sources it, and `Rscript report/figures.R` saves the same figure as `report/figures/fig1_mae.png` for the README. The note's text is unchanged.
- **Re-render:** from `report/`, `quarto render technical_note.qmd` (Quarto on the PATH).
- **Narrative rewrite (2026-12-16):** see D97.

## D94. Year-shift adjustment, a check added after seeing the main results (2026-12-16)
- **Status:** ADDED AFTER SEEING THE MAIN STAGE 2 RESULTS. It follows from a descriptive check of the 2022-2025 trend: at the 56 stations with all four years, the mean background tube fell by about 0.67 µg/m³ a year, and situation 1 errors for the station's other years were biased by hidden year (about −1 in 2022-23, +1.5 in 2025). Outside the winner rule (D75): the winners, all Stage 2 outputs and the gap fill (D90) are unchanged.
- **Method A:** situation 1, the station's mean of its other usable years + (year effect of the hidden year − mean year effect of those other years). Situation 2, the average station + (year effect of the hidden year − mean year effect over the training rows).
- **Year effects:** in each outer round, from the training rows only, by OLS `bg_no2 ~ factor(station_code) + factor(year)`, so each station is compared with itself and the mix of stations reporting in a year does not matter. Stations with one training row add nothing to the year effects. In situation 2 the average station is the mean of the training rows, a mix of years, so the hidden year's effect is taken relative to the row-weighted mean effect of those rows; with any other reference level the estimate would carry a constant shift.
- **Scoring:** the same outer rounds (rebuilt from the R/14 seeds), hidden rows, 5 repeats and 1,000-resample station bootstrap (BOOT_SEED) as the main run, paired against the winner. The script stops unless the winners' scores reproduce `results/stage2/scores.csv`. No intervals for Method A (no inner loop).
- **Result:** situation 1 MAE 1.88 (1.58-2.19) against 2.03; difference −0.15 (−0.29 to −0.01). Situation 2 MAE 5.21 against 5.20; difference +0.01 (−0.04 to 0.07). Year effects relative to 2022 (mean over rounds): 2023 +0.06, 2024 −1.08, 2025 −1.82 µg/m³.
- Script `R/19_stage2_year_shift.R`; outputs in `results/stage2/year_shift/`.

## D95. Lowest-error model instead of the one-SE rule, a sensitivity check added after seeing the main results (2026-12-16)
- **Status:** ADDED AFTER SEEING THE MAIN STAGE 2 RESULTS (the final model path showed the one-SE rule choosing no predictors while 3-predictor paths had lower inner MAE). Outside the winner rule (D75): the winners, all Stage 2 outputs and the gap fill (D90) are unchanged.
- **Method:** in every outer round of both situations and all 5 repeats, the inner forward selection is the main run's, as saved in `results/stage2/selections.csv` (not rerun). The model with the lowest inner MAE on that path (`best_size`, at most 3 predictors) replaces the one-SE choice (D66, D72); it is fitted on the outer training rows exactly as method 6 (lmer REML, scaling on training rows) and predicts the hidden rows. Ties and candidate rules as D73 (already applied in the saved path).
- **Scoring:** the same outer rounds (rebuilt from the R/14 seeds), hidden rows, repeats and 1,000-resample station bootstrap (BOOT_SEED), paired. The script stops unless refitting the saved one-SE choice reproduces the saved model predictions (to 1e-6) and the winners' and one-SE model's scores reproduce `results/stage2/scores.csv`. No prediction intervals (the inner errors of the lowest-error model were not saved).
- **Result:** situation 1 MAE 1.87 (1.58-2.18) against 2.03 for the station's other years; difference −0.15 (−0.23 to −0.07). The map is in every lowest-error model, road distance in 92% and traffic in 82% of rounds. Situation 2 MAE 5.26 (4.48-6.23) against 5.20 for the average station; difference +0.06 (−0.48 to 0.59); footfall in 76% and bus stops in 62% of rounds.
- Script `R/20_stage2_min_error_model.R`; outputs in `results/stage2/min_error_model/`.

## D96. Year-shifted estimate for the situation 1 gap cases (2026-12-16; added after the main results)
- **Decision:** for the 4 situation 1 gap cases, also give the station's other years adjusted by the year shift (D94), with year effects from `lm(bg_no2 ~ factor(station_code) + factor(year))` on all 284 model rows. Adjustment = year effect of the gap year minus the mean year effect of the station's model-row years.
- **Status:** a comparison only. The official gap estimates (D90, `gap_fill.csv`) are unchanged. The method has no prediction interval (no inner loop); this is stated wherever it appears. Rail contributions from it are point values.
- **Result:** EUS 2024 17.4 (official 17.9), GLQ 2024 20.9 (21.0), LIV 2025 26.2 (27.7), NOT 2025 25.0 (26.5) µg/m³; GLQ rail contribution 38.0 (official 37.8).
- Script `R/21_gap_fill_year_shift.R`; outputs `results/gap_fill/year_shift_situation1.csv` and `year_effects_all_rows.csv`.

## D97. Descriptive year-trend tables and the narrative rewrite of the note and README (2026-12-16; added after the main results)
- **Tables:** `R/22_stage2_year_trend.R` writes `results/stage2/year_trend/` so that every year-trend number in the note is read from a file (D93). Definitions: the yearly trend uses stations with a usable background tube (`bg_status == "usable"`, 296 rows, so including rows with fewer than 2 nearby sites) in all 4 years, slope of the yearly means by least squares; London = ORR region "London" (`data/raw/orr/orr_station_usage_extract.csv`); year-to-year changes use consecutive usable years only, footfall and traffic as log changes, traffic only where load > 0 in both years; year effects of the tube, nearby sites and map use station and year fixed effects on the 284 model rows. No method is fitted or scored.
- **Bias-adjustment factors:** transcribed by hand from the RSSB reports into `data/raw/rssb/bias_adjustment_factors.csv`, with PDF and printed page numbers; the 2024 and 2025 slope factors as printed. Used only for an observation in the note.
- **Note and README:** rewritten as a narrative (planned analysis, then further investigation clearly marked as added after the main results). The note is now up to 5 pages; Figure 2 is the situation 1 bias by hidden year (winner and year shift), replacing the rail-contribution distribution, whose detail moved into the text. Tables 3-5 added. Reference added: RSSB (2026), for the tube changes and bias-adjustment factors. The README findings table adds the year-adjusted station's other years as a third row; its numbers are typed and checked against the results files.

## D98. README rewrite, ANALYSIS.md and the gap-estimate wording (2026-12-18)
- **Decision:** README.md replaced with the user's new text (summary, key findings, background, data with links to each source's public page, methodology, what the results mean, limitations, outputs), keeping Repository structure, How to reproduce, Tools, Credits and Contact; Contents generated from its headings. New ANALYSIS.md, the full analysis (aim, baselines, model and its candidate predictors with reasons, testing design, winner rule, main results, further investigation, the 24 gaps, limitations, next steps, 12 references). No method, result or decision changes.
- **Figures** (`report/figures.R`, PNGs in `report/figures/`): README Figure 1, a map of the 117 stations from `stations.csv` with the 16 gap stations filled; the outline of Great Britain is drawn from the committed NaPTAN bus and coach stops extract, so no boundary file or new package is needed. README Figure 2 / ANALYSIS Figure 1, the existing MAE figure (byte-identical). README Figure 3 / ANALYSIS Figure 3, situation 1 bias by withheld year (as note Figure 2). ANALYSIS Figure 2, each winner's estimate against the tube, one point per station-year (mean of the 5 repeats), with a 1:1 line.
- **Tables:** ANALYSIS Tables 1-2 are written by `report/md_tables.R` from `results/stage2/scores.csv`, between marker comments.
- **Numbers:** `report/check_numbers.R` recomputes every number in README.md and ANALYSIS.md from `results/` and `data/processed/` and stops on any mismatch (122 checks; none failed on 2026-12-18).
- **References:** checked against the publishers' records. Corrections: the bus-stop sentence now cites only the 2024–2025 RSSB report [9] (printed p. 98), since the 2022–2023 report does not name bus stops as an influence on background tubes; months added for the RSSB reports (February 2026, November 2026) and Marner (January 2016); issue numbers added for Wang et al. (122(8)) and Riley et al. (38(7)).
- **Wording:** the gap estimates from the planned winners are called "primary" (not "official") in the note, README and ANALYSIS; they are this study's estimates, not RSSB's.
- **Follow-up (2026-12-18):** ANALYSIS.md traffic row now says 58 of the 101 stations in the analysis (not 69 of all 117) have no major road within 100 m; taxi-rank row cites the 2024–2025 report [9] for taxi activity as an influence on background tubes and the 2022–2023 report [8] for taxis idling at ranks. `year_shift_situation1.csv` columns renamed `official_estimate` → `primary_estimate` and `rail_contribution_official` → `rail_contribution_primary` (R/21 and `results/gap_fill/README.md` updated; values unchanged).
