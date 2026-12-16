# 07b_check_defra_maps.R
# Check that every Defra map file downloaded by R/07 is real data, not an error
# page or a cut-off download. Run from the project root, after R/07 has
# downloaded the files to data/raw/defra_maps/full/.
#
# Per LAQM CSV: no HTML; ends with a newline; region name, "base year 2021" and
#   units in the header lines; exactly the expected columns, with the year
#   suffix matching the filename; no parse problems; x/y are 1 km square
#   centres inside GB; values numeric or "MISSING", none negative, totals
#   <= 200 ug/m3 and under 5% missing.
# Across LAQM CSVs: each year of a region/pollutant lists the same squares,
#   NO2 and NOx list the same squares, and sizes are within 2% of the group median.
# PCM CSVs 2022-2024: x, y and no2<year> columns, >= 200k unique squares,
#   values in range. PCM 2025 zip: a real zip with .shp/.shx/.dbf/.prj that sf
#   reads, with CENTER_X, CENTER_Y, BAND_1 and British National Grid.
#
# Prints one row per expected file and stops with an error if any file fails or
# is missing. If none has been downloaded (a clean clone), it says so and carries on.
suppressPackageStartupMessages({
  library(dplyr); library(readr); library(stringr); library(purrr); library(tibble)
})
dir_f   <- "data/raw/defra_maps/full"
YEARS   <- 2022:2025
REGIONS <- c("East_of_England", "Greater_London", "Midlands", "Northern_England",
             "Scotland", "Southern_England", "Wales")
NOX_SECTORS <- c("Total_NOx", "Motorway_in", "Motorway_out", "Trunk_A_Rd_in", "Trunk_A_Rd_out",
                 "Primary_A_Rd_in", "Primary_A_Rd_out", "Minor_Rd+Cold_Start_in",
                 "Minor_Rd+Cold_Start_out", "Industry_in", "Industry_out", "Domestic_in",
                 "Domestic_out", "Aircraft_in", "Aircraft_out", "Rail_in", "Rail_out",
                 "Other_in", "Other_out", "Point_Sources", "Rural")
ID_COLS <- c("Local_Auth_Code", "x", "y", "geo_area", "EU_zone_agglom_01")

looks_html <- function(f) {
  b <- readBin(f, "raw", 2048)
  s <- rawToChar(b[b != as.raw(0)])   # may be binary (zip): match bytes, not text
  grepl("<!doctype|<html|<head|<body", s, ignore.case = TRUE, useBytes = TRUE)
}
ends_nl <- function(f) { con <- file(f, "rb"); on.exit(close(con))
  seek(con, file.size(f) - 1); readBin(con, "raw", 1) == as.raw(10) }

res <- list()
add <- function(file, ok, n_rows = NA, bytes = NA, note = "") {
  res[[length(res) + 1]] <<- tibble(file, ok, n_rows, bytes, note)
}

# ---- LAQM CSVs ---------------------------------------------------------------
laqm_shape <- list()   # region/pollutant -> x,y keys of each year, for cross-year checks
for (reg in REGIONS) for (pol in c("no2", "nox")) for (yr in YEARS) {
  fn <- sprintf("laqm2021_%s_%s_%d.csv", pol, reg, yr); f <- file.path(dir_f, fn)
  if (!file.exists(f)) { add(fn, NA, note = "not downloaded yet"); next }
  probs <- character()
  if (looks_html(f)) probs <- c(probs, "HTML page")
  if (!ends_nl(f)) probs <- c(probs, "no final newline (truncated?)")
  hdr <- read_lines(f, n_max = 6)
  if (hdr[1] != sprintf('"%s"', reg)) probs <- c(probs, paste("line 1 is", hdr[1]))
  if (!str_detect(hdr[3], "base year 2021")) probs <- c(probs, "no 'base year 2021'")
  unit <- if (pol == "no2") "ug.m-3 NO2" else "ug.m-3 NOx as NO2"
  if (str_trim(hdr[5]) != paste("Concentrations are as", unit)) probs <- c(probs, "unit line")
  yy  <- sprintf("%02d", yr %% 100)
  exp_cols <- c(ID_COLS, paste0(if (pol == "no2") "Total_NO2" else NOX_SECTORS, "_", yy))
  d <- suppressWarnings(read_csv(f, skip = 5, col_types = cols(.default = col_character()),
                                 progress = FALSE))
  if (!identical(names(d), exp_cols)) probs <- c(probs, "columns differ from expected")
  if (nrow(problems(d)) > 0) probs <- c(probs, paste(nrow(problems(d)), "parse problems"))
  if (nrow(d) < 100) probs <- c(probs, "fewer than 100 rows")
  x <- suppressWarnings(as.numeric(d$x)); y <- suppressWarnings(as.numeric(d$y))
  if (anyNA(x) || anyNA(y)) probs <- c(probs, "non-numeric x/y")
  else {
    if (!all(x %% 1000 == 500 & y %% 1000 == 500)) probs <- c(probs, "x/y not 1 km square centres")
    if (any(x < 0 | x > 700000 | y < 0 | y > 1300000)) probs <- c(probs, "x/y outside GB")
  }
  vals <- as.matrix(d[setdiff(exp_cols, ID_COLS)[setdiff(exp_cols, ID_COLS) %in% names(d)]])
  num  <- suppressWarnings(as.numeric(vals))
  bad  <- is.na(num) & !(vals %in% c("MISSING", NA))
  if (any(bad)) probs <- c(probs, paste(sum(bad), "non-numeric values"))
  if (any(num < 0, na.rm = TRUE)) probs <- c(probs, "negative values")
  tot <- suppressWarnings(as.numeric(d[[exp_cols[6]]]))
  if (mean(is.na(tot)) > 0.05) probs <- c(probs, sprintf("%.0f%% totals missing", 100 * mean(is.na(tot))))
  if (any(tot > 200, na.rm = TRUE)) probs <- c(probs, "total > 200 ug/m3")
  laqm_shape[[paste(reg, pol)]][[as.character(yr)]] <- paste(d$Local_Auth_Code, d$x, d$y)
  add(fn, length(probs) == 0, nrow(d), file.size(f), paste(probs, collapse = "; "))
}
out <- bind_rows(res)

# Same region and pollutant: every year should list the same squares, and file
# sizes should be within 2% of each other. NO2 and NOx should list the same squares.
cross <- character()
for (k in names(laqm_shape)) {
  s <- laqm_shape[[k]]
  if (length(s) > 1 && !all(map_lgl(s, ~ setequal(.x, s[[1]]))))
    cross <- c(cross, paste(k, ": squares differ between years"))
}
for (reg in REGIONS) {
  a <- laqm_shape[[paste(reg, "no2")]]; b <- laqm_shape[[paste(reg, "nox")]]
  if (length(a) && length(b) && !setequal(a[[1]], b[[1]])) cross <- c(cross, paste(reg, ": NO2 and NOx squares differ"))
}
sz <- out |> filter(!is.na(bytes)) |>
  mutate(group = str_remove(file, "_\\d{4}\\.csv$")) |>
  group_by(group) |> mutate(rel = bytes / median(bytes)) |> ungroup()
off <- sz |> filter(abs(rel - 1) > 0.02)
if (nrow(off)) cross <- c(cross, paste(off$file, sprintf("size %.1f%% of group median", 100 * off$rel)))

# ---- PCM CSVs 2022-2024 ----------------------------------------------------------
for (yr in 2022:2024) {
  fn <- sprintf("pcm_no2_%d.csv", yr); f <- file.path(dir_f, fn)
  if (!file.exists(f)) { add(fn, NA, note = "not downloaded yet"); next }
  probs <- character()
  if (looks_html(f)) probs <- c(probs, "HTML page")
  if (!ends_nl(f)) probs <- c(probs, "no final newline (truncated?)")
  d <- suppressWarnings(read_csv(f, skip = 5, col_types = cols(.default = col_character()), progress = FALSE))
  need <- c("x", "y", paste0("no2", yr))
  if (!all(need %in% names(d))) probs <- c(probs, paste("columns:", paste(names(d), collapse = ",")))
  else {
    x <- as.numeric(d$x); y <- as.numeric(d$y); v <- suppressWarnings(as.numeric(d[[need[3]]]))
    if (!all(x %% 1000 == 500 & y %% 1000 == 500, na.rm = TRUE) || anyNA(x)) probs <- c(probs, "x/y not square centres")
    if (nrow(d) < 200000) probs <- c(probs, "fewer than 200k squares for GB")
    if (mean(is.na(v)) > 0.05) probs <- c(probs, "many missing values")
    if (any(v < 0 | v > 200, na.rm = TRUE)) probs <- c(probs, "values out of range")
    if (any(duplicated(paste(x, y)))) probs <- c(probs, "duplicate squares")
  }
  if (nrow(problems(d)) > 0) probs <- c(probs, paste(nrow(problems(d)), "parse problems"))
  add(fn, length(probs) == 0, nrow(d), file.size(f), paste(probs, collapse = "; "))
}

# ---- PCM 2025 shapefile zip -------------------------------------------------------
fn <- "pcm_no2_2025.zip"; f <- file.path(dir_f, fn)
if (!file.exists(f)) add(fn, NA, note = "not downloaded yet") else {
  probs <- character()
  if (looks_html(f)) probs <- c(probs, "HTML page")
  if (!identical(readBin(f, "raw", 4), as.raw(c(0x50, 0x4b, 0x03, 0x04)))) probs <- c(probs, "not a zip")
  n <- NA
  if (!length(probs)) {
    td <- tempfile(); unzip(f, exdir = td)
    parts <- list.files(td, recursive = TRUE)
    for (ext in c("shp", "shx", "dbf", "prj")) if (!any(str_detect(parts, paste0("\\.", ext, "$")))) probs <- c(probs, paste("no .", ext))
    shp <- tryCatch(sf::st_read(list.files(td, "\\.shp$", full.names = TRUE, recursive = TRUE)[1], quiet = TRUE),
                    error = function(e) { probs <<- c(probs, paste("sf:", conditionMessage(e))); NULL })
    if (!is.null(shp)) {
      n <- nrow(shp); a <- sf::st_drop_geometry(shp)
      if (!all(c("CENTER_X", "CENTER_Y", "BAND_1") %in% names(a))) probs <- c(probs, "missing CENTER_X/CENTER_Y/BAND_1")
      else {
        if (!all(a$CENTER_X %% 1000 == 500 & a$CENTER_Y %% 1000 == 500)) probs <- c(probs, "not square centres")
        if (any(a$BAND_1 < 0 | a$BAND_1 > 200, na.rm = TRUE)) probs <- c(probs, "values out of range")
      }
      if (n < 200000) probs <- c(probs, "fewer than 200k squares for GB")
      if (!isTRUE(sf::st_crs(shp)$epsg == 27700) && !str_detect(sf::st_crs(shp)$wkt, "British_National_Grid|OSGB"))
        probs <- c(probs, "CRS is not British National Grid")
    }
    unlink(td, recursive = TRUE)
  }
  add(fn, length(probs) == 0, n, file.size(f), paste(probs, collapse = "; "))
}

out <- bind_rows(res)
options(width = 200, tibble.print_max = 100)
print(out |> mutate(MB = round(bytes / 1e6, 2)) |> select(file, ok, n_rows, MB, note), n = 100)
cat("\nCross-file checks:", if (length(cross)) paste0("\n  ", cross) else "all pass", "\n")
cat(sprintf("\nPassed %d, failed %d, not downloaded yet %d (of %d)\n",
            sum(out$ok %in% TRUE), sum(out$ok %in% FALSE), sum(is.na(out$ok)), nrow(out)))

if (all(is.na(out$ok))) {
  # Clean clone: R/07 used the committed extract and downloaded nothing.
  message("No full Defra map downloads in ", dir_f, "; nothing to check.")
} else if (any(out$ok %in% FALSE) || anyNA(out$ok) || length(cross)) {
  stop("Defra map check failed: see the table above")
}
