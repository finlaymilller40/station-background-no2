# Full analysis

This document sets out the reasoning, design and results in full. The [README](README.md) gives a summary.

## 1. Aim

The aim was to estimate a missing station background tube accurately enough to calculate the station's rail contribution: the in-station tube's reading minus the background tube's. Methods were compared first on how close their estimates came to the real tube, and then on what their errors would mean for the rail contribution.

## 2. Baseline methods

Five methods were compared as baselines, each representing an approach that could reasonably be used now.

| Method | What it uses | Reason for inclusion | Used in |
|---|---|---|---|
| Network average | The mean background tube across the training data | The estimate available with no information about the station. A method using station-specific information is useful only if it improves on this. | Both situations |
| Station's other years | The mean of the station's own other usable years | A background tube measures the same location each year, and its surroundings tend to change slowly, so the station's own readings are likely to be the most direct evidence available. | Situation 1 only; a new station has no history |
| Nearby sites | The mean of the nearest national background monitoring sites, obtained via openair [2] | Defra's guidance uses nearby background sites to estimate background levels where there is no local measurement [1]. | Both situations |
| Defra background map | The map value for the station's 1 km square | The official background estimate used by local authorities for locations without monitoring [1]. | Both situations |
| Adjusted map | The map value multiplied by the ratio of mean tube to mean map in the training data | Adjusting a modelled value to local measurements is standard practice [3]. This tests whether the map performs better once its typical gap to the tubes is removed. | Both situations |

## 3. The model

None of the baselines explicitly incorporates the transport activity around each station. The tube sits outside the station, close to roads, bus stops and taxi ranks, so local activity may explain part of the difference between stations. A model was built to test this.

**Model type.** A linear mixed-effects regression model was chosen for three reasons:

1. Its estimates can be interpreted directly, for example as the change associated with each additional bus stop.
2. It provides standard uncertainty intervals, which the rail contribution requires.
3. Land use regression is widely used in published studies of this kind [4, 5].

More flexible machine-learning methods were not used: with 101 stations, they would be more likely to fit noise specific to these stations than to generalise to new ones.

**Model structure.** Each station appears in up to four years, so its readings are not independent. The model therefore includes a station-level random intercept, estimated from the station's other years and drawn towards the overall average where data are few. This is a common approach to repeated measurements at the same location [6], and it allows the model to use a station's history in situation 1. For a new station the intercept cannot be estimated, so the model relies on the predictors alone.

```math
y_{it} = \beta_0 + \sum_{k=1}^{p} \beta_k x_{kit} + u_i + \varepsilon_{it}, \quad u_i \sim N(0, \sigma_u^2), \quad \varepsilon_{it} \sim N(0, \sigma^2)
```

where $`y_{it}`$ is the background NO₂ at station $`i`$ in year $`t`$, $`x_{kit}`$ are the selected predictors ($`p \le 3`$), $`u_i`$ is the station's random intercept and $`\varepsilon_{it}`$ is the residual error.

**Candidate predictors.** Each candidate was included because of a specific way it could raise or lower a station's background tube.

| Predictor | Reason for inclusion |
|---|---|
| Nearby-sites average | Reflects the region and the year, such as a more polluted area or a worse year. |
| Defra map value | Reflects all known emission sources across the station's square kilometre. |
| Road traffic within 300 m | Vehicle exhaust is the main source of urban NO₂, and nearby traffic is among the strongest predictors in large European studies [4, 5]. Road pollution falls to background levels within a few hundred metres [7]. A 300 m radius was used because 58 of the 101 stations in the analysis have no major road within 100 m. |
| Distance to the nearest major road | NO₂ concentrations fall steeply with distance from busy roads [7]. |
| Bus stops within 300 m | Buses idle and pull away close to stations. RSSB's 2024–2025 report names bus stops as an influence on background tubes [9], and a Greater London study found that more bus stops near schools were associated with a higher likelihood of exceeding the annual NO₂ guideline [10]. |
| Taxi ranks within 300 m | Taxis idle at station entrances. RSSB's 2024–2025 report names taxi activity as an influence on background tubes [9], and the 2022–2023 report describes taxis idling at ranks [8]; no published study was found that tests it, so its inclusion rests on RSSB's observations. |
| Distance to the nearby sites | More distant nearby sites are more likely to be rural and cleaner than the station's area, so their average may undershoot. |
| Station footfall | Busier stations are likely to attract more buses, taxis, drop-offs and traffic, so footfall may capture this activity in a single measure. |

**Number of predictors.** With 101 stations, only a few effects can be estimated reliably. The sample-size calculation indicated that up to three predictors could be supported under the assumptions used [11]; eight would carry a high risk of overfitting.

**Predictor selection.** Predictors were added one at a time, selected using the training data only. A predictor was retained only if it improved accuracy by more than the uncertainty in the accuracy score itself (the one-SE rule [12]). This rule reduces the chance of retaining a predictor that appears useful by chance.

## 4. Testing design

Every method was tested where the answer is known. A real background tube was withheld, the method estimated it from the training data, and the estimate was compared with the withheld value.

The 101 stations were divided into 10 groups, and in each round one group was held out:

- **Situation 1 (248 station-years at 65 stations):** one year was withheld at each held-out station with other usable years. Those stations' other years stayed in the training data, along with every year at every other station. Each of the four years was withheld in a separate round, so situation 1 has 200 rounds (10 groups × 4 years × 5 repeats). The 36 stations with only one usable year cannot appear in this situation.
- **Situation 2 (284 station-years at 101 stations):** all years at the held-out stations were withheld, as if the stations were new. This gives 50 rounds (10 groups × 5 repeats).

The process was repeated 5 times with different groupings.

Each method was described by four scores:

- **Bias:** whether it tends to read high or low.
- **MAE:** the typical size of its error.
- **Share within ±5 µg/m³:** how often it is close. This is a practical tolerance set in the design, roughly a fifth of a typical background level, not an external standard.
- **Correlation:** whether it ranks stations in the right order.

Two kinds of uncertainty are reported:

- **Confidence intervals** (95%) describe how certain each score is. They are percentile intervals from 1,000 resamples of stations.
- **Prediction intervals** (95%) describe the uncertainty of a single estimate. They are built from each method's errors in the inner testing loop (the 2.5th and 97.5th percentiles). Coverage was evaluated using outer-fold observations excluded from interval construction, providing an out-of-sample assessment of calibration.

## 5. Choosing a winner

The rule for choosing a winner was set before any results were seen. A more complex method was preferred only if it was clearly more accurate than a simpler one, defined as the 95% confidence interval for the difference in MAE lying entirely below zero. Otherwise the simpler method was chosen.

## 6. Main results

<!-- tables:start (generated by report/md_tables.R from results/stage2/scores.csv; do not edit by hand) -->

*Table 1. Situation 1: one year withheld at stations with other usable years (248 station-years at 65 stations). µg/m³; a negative bias means the estimate is too low. CI: 95% confidence interval from 1,000 resamples of stations.*

| Method | Bias | MAE (95% CI) | Within ±5 µg/m³ | Correlation |
|---|---:|---:|---:|---:|
| Network average | −1.0 | 4.84 (3.99 to 5.77) | 63% | – |
| Station's other years (winner) | 0.0 | 2.03 (1.72 to 2.35) | 92% | 0.89 |
| Nearby sites | −9.6 | 9.98 (8.60 to 11.38) | 23% | 0.15 |
| Defra background map | −8.9 | 10.05 (8.80 to 11.36) | 16% | 0.35 |
| Adjusted map | −0.5 | 7.42 (5.93 to 8.96) | 42% | 0.35 |
| Mixed-effects model | −0.1 | 2.02 (1.72 to 2.34) | 91% | 0.89 |

*Table 2. Situation 2: all years withheld, as for a new station (284 station-years at 101 stations). µg/m³. Correlation is not defined for the network average, which gives one value for every station. The station's other years cannot be used here.*

| Method | Bias | MAE (95% CI) | Within ±5 µg/m³ | Correlation |
|---|---:|---:|---:|---:|
| Network average (winner) | 0.0 | 5.20 (4.44 to 6.07) | 58% | – |
| Nearby sites | −8.4 | 9.27 (7.96 to 10.57) | 28% | 0.10 |
| Defra background map | −8.2 | 9.37 (8.27 to 10.51) | 21% | 0.40 |
| Adjusted map | 0.0 | 7.14 (5.83 to 8.62) | 45% | 0.39 |
| Mixed-effects model | −1.4 | 5.48 (4.68 to 6.43) | 58% | 0.00 |

<!-- tables:end -->

![Mean absolute error with 95% confidence interval for each of the six methods, in each situation; the winner is filled.](report/figures/fig1_mae.png)

*Figure 1. Mean absolute error (MAE) of each method, with its 95% confidence interval, in situation 1 (station has other usable years) and situation 2 (no usable years). The filled point is each situation's winner. The station's other years, the model and the network average have the lowest errors; the Defra map and nearby sites are furthest from the tubes.*

**Situation 1.** The station's other years came within 2.03 µg/m³ of the real value on average, with 92% of estimates within ±5 µg/m³. The model performed almost identically (a difference of 0.004 µg/m³), so the simpler method was chosen. The model selected no predictors in 199 of 200 rounds. In practice it estimated only each station's own level, which the station's other years already provides. A station's background level appears to change little from year to year: most of the variation lies between stations rather than between years.

**Situation 2.** With no history, no method improved on the network average (MAE 5.20 µg/m³). The model scored 5.48 µg/m³, and its estimates showed no correlation with the tube values (0.00). No local predictor improved accuracy by enough to pass the selection rule.

![Estimated against observed background tube for the two winners, one panel per situation, with a 1:1 line.](report/figures/fig_observed_estimated.png)

*Figure 2. Each winner's estimate against the withheld background tube, one point per station-year (the mean of the 5 repeats). Points on the dashed 1:1 line are exact. In situation 1 the station's other years track the tubes closely across the whole range. In situation 2 the network average gives almost the same value for every station, so it cannot tell high stations from low ones.*

**The standard Defra approaches.** At the 56 stations with all four years, the map averaged about 14.5 µg/m³, against about 23.5 µg/m³ for the station background tubes. Across the tests, nearby sites and the map read 8.2 to 9.6 µg/m³ below the tubes on average. The adjusted map multiplied the map by 1.57, the training data's ratio of mean tube to mean map, which implies the map reads about 36% below the tubes on average. This removed the overall gap (bias close to zero), but its typical error remained high (MAE 7.1 to 7.4 µg/m³), well above both winners. The map ranked stations best of the outside sources (correlation 0.35 to 0.40, against 0.10 to 0.15 for nearby sites). It therefore appears to carry some information about which stations are higher, but not enough to improve on the network average. That the tubes sit well above both sources suggests they measure a more locally influenced level than urban background sites or the map represent.

**Effect on the rail contribution.** The selected method performed best under the predefined selection criteria, which does not necessarily make it accurate enough. Because the rail contribution is the reason for estimating the background tube, a final check translated estimation errors into rail-contribution terms. For each withheld tube, every in-station rail contribution was calculated twice: once with the real background tube, and once with the winner's estimate.

| | Situation 1 | Situation 2 |
|---|---|---|
| Median change in rail contribution | 1.4 µg/m³ | 4.1 µg/m³ |
| Median published rail contribution | 12.2 µg/m³ | 11.5 µg/m³ |
| Rail contributions that would change sign | 4% | 13% |

In situation 1, the change is small relative to the rail contribution, which suggests an estimated background can support a usable figure. In situation 2, it is about a third of a typical rail contribution, and the sign changes for about one tube in eight, so rail contributions for new stations are best treated as indicative. The 95% prediction intervals of both winners contained the withheld value in about 94% of cases, close to the intended 95%.

## 7. Further investigation

The checks below were defined after the main results were seen. They are not independent tests, and they do not change the winners.

### 7.1 Stations with one usable year

| Method | MAE at the 36 stations with one usable year |
|---|---|
| Network average | 7.3 µg/m³ (bias +7.0) |
| Nearby sites | 4.4 µg/m³ (bias −0.1) |

At these stations, nearby sites gave an MAE about 40% lower than the network average. At longer-monitored stations, the reverse held. This matters in practice because 8 of the 20 gaps without history are at stations monitored only in 2022, which share a similarly short monitoring history.

- *Check:* nearby sites were used at quieter stations, and the network average at busy ones (annual footfall above 20 million).
- *Result:* worse overall (MAE 8.8 against 5.2 µg/m³) at every cut-off tried. Footfall did not identify the stations where nearby sites performed well.
- *Conclusion:* not adopted. The reason these stations differ remains unexplained. It suggests the stations needing estimates may differ systematically from the wider test sample.

### 7.2 The year trend

- *Observation:* the situation 1 winner read about 0.9 µg/m³ low when 2022 was withheld, and 1.5 µg/m³ high when 2025 was withheld.
- *Likely cause:* background tubes fell year on year, so averaging a station's other years pulls an early year down and a late year up.
- *Size:* at the 56 stations with all four years, the tubes fell by about 0.7 µg/m³ a year, the nearby sites by 0.6 and the map by 0.5. At the 6 London stations with all four years, the tubes fell by 1.7 µg/m³ a year, against 0.6 elsewhere.
- *Single stations:* the change at a single station from one year to the next (a median of 1.5 µg/m³ either way) was not tracked by any input. Correlations with changes in nearby sites, the map, footfall and traffic ranged from −0.02 to 0.14. The reports record no background tube being moved [9].
- *Observation only:* the network's fall from 2023 to 2024 (1.13 µg/m³) is close to the change in the bias-adjustment intercept printed in the reports (1.29 µg/m³) [9]. The pattern does not hold from 2024 to 2025.

![Situation 1 bias by withheld year, with 95% confidence intervals, for the planned winner and the year shift.](report/figures/fig_year_bias.png)

*Figure 3. Situation 1 bias (mean of estimate minus tube) by withheld year, with 95% confidence intervals, for the planned winner (the station's other years) and the year shift. The winner reads low when an early year is withheld and high when a late one is, because the tubes fell across the network; the year shift brings every year close to zero.*

### 7.3 Adjusting for the year

The year shift moves the station's other-years mean by how much the network typically differed between the missing year and the years being averaged. For example, if a station's other years average 28 µg/m³ and the network sat 1.5 µg/m³ lower in the missing year, the estimate becomes 26.5 µg/m³. The year effects were estimated from the training data only, comparing each station with itself across years.

- *Situation 1:* MAE fell from 2.03 to 1.88 µg/m³ (95% CI of the difference −0.29 to −0.01), and the year-specific bias was largely removed.
- *Situation 2:* no improvement.

### 7.4 Re-testing the model without the one-SE rule

The model was re-run retaining whichever predictors scored best, instead of applying the one-SE rule.

- *Situation 1:* it almost always retained the map, usually with road distance and traffic, and gave the same improvement as the year shift (95% CI of the difference −0.23 to −0.07). The map falls each year, so for a single station it appears to act as a year signal. In London, where the decline was faster, it performed slightly better than the national shift (MAE 1.84 against 1.88 µg/m³, on only 27 cases).
- *Situation 2:* footfall and bus stops improved the model, but it still did not improve on the network average (MAE 5.26 against 5.20 µg/m³), and the predictors selected varied from round to round.

### 7.5 Summary

Two separate approaches, the year shift and the model with the map, gave the same improvement. This suggests the year trend is a genuine effect, and allowing for it was the one consistent improvement found. Relaxing the one-SE rule reduced MAE by approximately 0.15 µg/m³ in situation 1 in exploratory testing. For stations without history, the inputs used here did not appear to contain enough information to distinguish stations.

## 8. The 24 gaps

The primary estimates use the planned winners. For the 4 situation 1 gaps, the year-shifted estimate is shown alongside; it has no prediction interval.

| Station | Year | Primary estimate (95% PI) | Year-shifted | Rail contribution (primary / year-shifted) |
|---|---|---|---|---|
| London Euston | 2024 | 17.9 (11.7 to 24.9) | 17.4 | – |
| Glasgow Queen Street | 2024 | 21.0 (14.8 to 28.0) | 20.9 | 37.8 / 38.0 |
| Liverpool Lime Street | 2025 | 27.7 (21.5 to 34.6) | 26.2 | – |
| Nottingham | 2025 | 26.5 (20.3 to 33.5) | 25.0 | – |

*µg/m³. PI is a 95% prediction interval. A dash means no in-station tube with at least 25% data capture.*

Only Glasgow Queen Street has an in-station tube with which to calculate a rail contribution, so the more reliable method recovers one usable rail contribution among the 24 gaps.

The 20 situation 2 gaps receive the network-average estimate of 22.8 µg/m³ (95% PI 13.0 to 39.0). For 13 of them, the 95% interval for the rail contribution includes zero. The 8 gaps at stations monitored only in 2022 are flagged, because the network average read about 7 µg/m³ high at stations with a similarly short monitoring history ([section 7.1](#71-stations-with-one-usable-year)). Their nearby-sites values (8.9 to 23.7 µg/m³) are given alongside, and 7 of their 8 implied rail contributions are negative, which is consistent with the estimate being too high. Penzance (45.0 to 61.1 µg/m³) and Sunderland (53.1 to 69.4 µg/m³) have high implied rail contributions in every gap year; this is noted as an observation only. All estimates are in [results/gap_fill/](results/gap_fill/).

## 9. Limitations

- The dataset is small (101 stations, at most 4 years each) and from one network, and every score comes from cross-validation within it. No independent set of station background tubes was available.
- The stations needing estimates may differ systematically from those used for testing. Stations with one usable year behaved differently, for reasons that remain unexplained, and 8 of the 20 gaps without history are at stations monitored only in 2022.
- A single national year shift appears to under-correct London, where the tubes fell faster.
- Taxi, bus and road inputs are single snapshots, so changes around a station over time could not be detected.
- The largest year-to-year misses remain unexplained.
- Uncertainty in rail contributions includes only the background estimate, not error in the in-station tubes.

## 10. Next steps

With more data, the natural extensions would be:

- **Test the year adjustment as a planned method,** fixed before results are seen, to confirm the improvement found here.
- **Estimate regional year effects.** With more stations per region, a separate trend for London and elsewhere could be estimated reliably.
- **Test station characteristics not used here,** such as station type (terminus or through station), region and urban density, as predictors for stations without history. The behaviour of the one-year stations suggests station type may matter.
- **Use year-varying local inputs,** such as taxi ranks and bus stops recorded each year, to test whether local changes explain single-station movements.
- **Validate on independent data,** such as station background tubes from later years or other networks.

## References

1. Defra (2025) Local Air Quality Management Technical Guidance (TG22), version 2.0. Para 7.65 and Box 7-9 (nearby sites); para 7.73 (background maps).
2. Carslaw, D.C. and Ropkins, K. (2012) openair — an R package for air quality data analysis. Environmental Modelling & Software 27–28, 52–61.
3. Marner, B. (2016) Deriving background concentrations of NOx and NO2. Air Quality Consultants, January 2016.
4. Beelen, R. et al. (2013) Development of NO2 and NOx land use regression models for estimating air pollution exposure in 36 study areas in Europe – the ESCAPE project. Atmospheric Environment 72, 10–23.
5. Wang, M. et al. (2014) Performance of multi-city land use regression models for nitrogen dioxide and fine particles. Environmental Health Perspectives 122(8), 843–849.
6. Bates, D., Mächler, M., Bolker, B. and Walker, S. (2015) Fitting linear mixed-effects models using lme4. Journal of Statistical Software 67(1), 1–48.
7. Karner, A.A., Eisinger, D.S. and Niemeier, D.A. (2010) Near-roadway air quality: synthesizing the findings from real-world data. Environmental Science & Technology 44(14), 5334–5344.
8. RSSB (2026) Air Quality Monitoring Network – 2022 and 2023 Annual Report. February 2026.
9. RSSB (2026) Air Quality Monitoring Network – 2024 and 2025 Annual Report. November 2026.
10. Shoari, N., Heydari, S. and Blangiardo, M. (2022) School neighbourhood and compliance with WHO-recommended annual NO2 guideline: a case study of Greater London. Science of the Total Environment 803, 150038.
11. Riley, R.D. et al. (2019) Minimum sample size for developing a multivariable prediction model: Part I – continuous outcomes. Statistics in Medicine 38(7), 1262–1275.
12. Hastie, T., Tibshirani, R. and Friedman, J. (2009) The Elements of Statistical Learning, 2nd edn. Springer.
