# RSSB AQMN annual reports (not in git)

`R/01_extract_aqmn_tubes.R` reads the per-tube NO2 tables from these two reports. The PDFs
are not committed: they are public on RSSB's website (below), but their reuse and
redistribution terms have not been confirmed with RSSB. To re-run
`R/01`, place them in this folder under the file names below. The SHA-256 checksums confirm
they are the same files used here (DECISIONS.md D1).

| File | Title | Years covered | Published | SHA-256 |
|---|---|---|---|---|
| `AQMN-2022-2023-Annual-Report.pdf` | RSSB Air Quality Monitoring Network – 2022 and 2023 Annual Report (RSSB; tube table: Table 10, Appendix D, PDF pages 53–86) | 2022, 2023 | February 2026 | `5504c5aaea0c4c8dd5ec4ff6d977a0baef4938aba7ddcd4a55aadf205af35f07` |
| `AQMN-2024-2025-Annual-Report.pdf` | Air Quality Monitoring Network – 2024 and 2025 Annual Report (RSSB; tube table: Table C1, Appendix C, PDF pages 78–102) | 2024, 2025 | November 2026 | `ab464ce3c517325881aed5e717e8f19047d4dc85606b66d257aeb66129ad9ca8` |

**Source:** RSSB (Rail Safety and Standards Board), Air Quality Monitoring Network page:
https://www.rssb.co.uk/sustainability/clean-air/air-quality-monitoring-for-the-rail-industry/stations-air-quality-monitoring-network

Both reports are publicly downloadable from that page (its "Download" links), with no login.
Checked 2026-12-16: both links return a PDF of the same size in bytes as the files used here
(4,984,227 and 8,750,442). The checksums were not re-checked against the live files.

- 2022–2023: https://www.rssb.co.uk/-/media/Project/RSSB/RssbWebsite/Documents/Public/Public-content/Sustainability/AQMN-2022-2023-Annual-Report.pdf
- 2024–2025: https://www.rssb.co.uk/-/media/Project/RSSB/RssbWebsite/Documents/Public/Public-content/Sustainability/AQMN-2024-2025-Annual-Report.pdf

To fetch them and check they are the same files:

```bash
curl -L -o data/raw/rssb/AQMN-2022-2023-Annual-Report.pdf https://www.rssb.co.uk/-/media/Project/RSSB/RssbWebsite/Documents/Public/Public-content/Sustainability/AQMN-2022-2023-Annual-Report.pdf
curl -L -o data/raw/rssb/AQMN-2024-2025-Annual-Report.pdf https://www.rssb.co.uk/-/media/Project/RSSB/RssbWebsite/Documents/Public/Public-content/Sustainability/AQMN-2024-2025-Annual-Report.pdf
shasum -a 256 data/raw/rssb/*.pdf
```

RSSB may replace the files; if a checksum differs, the report has changed and `R/01` may
extract different values.

`bias_adjustment_factors.csv` (committed) holds the bias-adjustment intercepts and slope factors printed in the reports, transcribed by hand with page numbers (DECISIONS.md D97).

The extracted table `data/processed/aqmn_tubes.csv` is committed, so every step after `R/01`–`R/02` runs without the PDFs.
