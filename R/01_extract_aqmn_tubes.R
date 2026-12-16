# 01_extract_aqmn_tubes.R
# Extract the per-tube annual mean NO2 tables from the two AQMN annual reports
# into one long table (one row per tube per year).
#
# Inputs : data/raw/rssb/AQMN-2022-2023-Annual-Report.pdf  (Table 10, Appendix D)
#          data/raw/rssb/AQMN-2024-2025-Annual-Report.pdf  (Table C1, Appendix C)
#          Not in git: place them there first (titles and SHA-256 in data/raw/rssb/README.md).
# Output : data/processed/aqmn_tubes.csv
#
# Method (DECISIONS.md D2): read word positions and fonts with pdftools::pdf_data.
#   - Body text is ~11pt; superscript flags are ~7pt, so flags are told apart
#     from letters inside location names (e.g. "Platform 3c") by font size.
#   - Words on one line are joined into phrases; each phrase goes to the column
#     whose header centre is nearest, and to the table row (tube ID) nearest
#     vertically. This copes with cells that wrap over several lines.
#   - Background tubes are printed with a bold location description (D3).

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(stringr)
  library(purrr)
  library(readr)
})

# ---- Report-specific settings ----------------------------------------------
reports <- list(
  list(
    source_report = "AQMN 2022-2023",
    file          = "data/raw/rssb/AQMN-2022-2023-Annual-Report.pdf",
    pages         = 53:86,          # Table 10
    years         = c(2022, 2023),
    has_manager   = FALSE,
    flag_map      = c(A = "annualised")
  ),
  list(
    source_report = "AQMN 2024-2025",
    file          = "data/raw/rssb/AQMN-2024-2025-Annual-Report.pdf",
    pages         = 78:102,         # Table C1
    years         = c(2024, 2025),
    has_manager   = TRUE,
    flag_map      = c(b = "annualised", c = "lowcapture_not_annualised",
                      d = "no_suitable_background")
  )
)
missing <- Filter(function(f) !file.exists(f), vapply(reports, `[[`, "", "file"))
if (length(missing)) stop("RSSB report PDF(s) not found: ", paste(missing, collapse = ", "),
                          ". They are not in git; see data/raw/rssb/README.md.")

BODY_SIZE  <- c(10.5, 11.5)   # body text font size range (pt)
SUPER_SIZE <- c(6.8, 7.3)     # superscript flag font size range (pt)
PHRASE_GAP <- 6               # max horizontal gap (pt) between words in a phrase
ROW_MAX_DY <- 16              # max vertical distance (pt) from a row's tube ID
ID_RE      <- "^[A-Z]{3}[0-9]+$"
NUM_RE     <- "^[-−]?[0-9]+(\\.[0-9]+)?$|^[-−–]$|^No Data$"

# ---- Helpers ----------------------------------------------------------------

# Column centres for one page, from that page's header words.
header_centres <- function(w, header_bottom, has_manager) {
  h  <- w |> filter(y <= header_bottom)
  cx <- function(d) d$x + d$width / 2
  pick <- function(word) h |> filter(text == word) |> arrange(x)

  annual  <- pick("Annual");        stopifnot(nrow(annual) == 2)
  contrib <- pick("contribution");  stopifnot(nrow(contrib) == 2)
  loc     <- pick("Location");      desc <- pick("description")
  stopifnot(nrow(loc) == 1, nrow(desc) == 1)
  tube    <- pick("tube");          stopifnot(nrow(tube) == 1)
  station <- pick("Station")        # 2024-25 has "Station" twice (Station, Station manager)

  out <- c(
    tube_id     = cx(tube),
    station     = cx(station[1, ]),
    description = (loc$x + desc$x + desc$width) / 2,
    mean1       = cx(annual[1, ]),
    rail1       = cx(contrib[1, ]),
    mean2       = cx(annual[2, ]),
    rail2       = cx(contrib[2, ])
  )
  if (has_manager) {
    mgr <- pick("manager"); stopifnot(nrow(mgr) == 1)
    out["manager"] <- cx(mgr)
  }
  out
}

# Join adjacent same-line words into phrases.
make_phrases <- function(w) {
  w |>
    mutate(across(c(x, y, width), as.numeric)) |>
    arrange(y, x) |>
    group_by(y) |>
    mutate(gap = x - lag(x + width, default = -Inf),
           phrase_id = cumsum(gap > PHRASE_GAP)) |>
    group_by(y, phrase_id) |>
    summarise(text  = paste(text, collapse = " "),
              x0    = min(x), x1 = max(x + width),
              fonts = paste(unique(font_name), collapse = "|"),
              .groups = "drop") |>
    mutate(xc = (x0 + x1) / 2)
}

nearest <- function(v, targets) {
  vapply(v, function(z) which.min(abs(targets - z)), integer(1))
}

parse_page <- function(w, page, rep) {
  # Header ends at the last line of unit labels "(µg/mᶟ)".
  unit_rows <- w |> filter(str_detect(text, "^\\(µg/m"))
  if (nrow(unit_rows) == 0) stop("No table header found on page ", page)
  header_bottom <- max(unit_rows$y)
  centres <- header_centres(w, header_bottom, rep$has_manager)
  header_fonts <- unique(w$font_name[w$y <= header_bottom & w$y >= min(unit_rows$y) - 60])

  body  <- w |> filter(y > header_bottom, font_size >= BODY_SIZE[1], font_size <= BODY_SIZE[2])
  supers <- w |> filter(y > header_bottom, font_size >= SUPER_SIZE[1], font_size <= SUPER_SIZE[2])

  # Row anchors: tube IDs in the tube-ID column.
  anchors <- body |>
    filter(str_detect(text, ID_RE)) |>
    mutate(col = names(centres)[nearest(x + width / 2, centres)]) |>
    filter(col == "tube_id") |>
    transmute(row_y = y, tube_id = text) |>
    arrange(row_y)
  if (nrow(anchors) == 0) stop("No tube IDs found on page ", page)

  # Phrases (excluding the anchor words themselves) -> column and row.
  ph <- body |>
    filter(!(str_detect(text, ID_RE) & y %in% anchors$row_y &
             names(centres)[nearest(x + width / 2, centres)] == "tube_id")) |>
    make_phrases()
  ph$col <- names(centres)[nearest(ph$xc, centres)]
  ph$row <- nearest(ph$y, anchors$row_y)
  ph$dy  <- abs(ph$y - anchors$row_y[ph$row])
  # Drop page-number footers and anything else far from any row.
  ph <- ph |> filter(dy <= ROW_MAX_DY | col == "manager")

  num_cols <- c("mean1", "rail1", "mean2", "rail2")
  # A few values carry their flag letter at body size, joined to the number
  # (e.g. "33b", "31c"). Split those off, but only inside numeric columns.
  inline_re <- "^([-−]?[0-9]+(\\.[0-9]+)?|[-−–])([A-Za-z])$"
  inl <- ph$col %in% num_cols & str_detect(ph$text, inline_re)
  inline_flags <- tibble(row = ph$row[inl], col = ph$col[inl],
                         flag = str_match(ph$text[inl], inline_re)[, 4])
  ph$text[inl] <- str_match(ph$text[inl], inline_re)[, 2]

  # Numeric-column phrases must look numeric.
  bad <- ph |> filter(col %in% num_cols, !str_detect(text, NUM_RE))
  if (nrow(bad) > 0) {
    print(bad)
    stop("Non-numeric text in a numeric column on page ", page)
  }
  dup <- ph |> filter(col %in% num_cols) |> count(row, col) |> filter(n > 1)
  if (nrow(dup) > 0) {
    print(dup)
    stop("More than one value in a numeric cell on page ", page)
  }

  # Superscript flags -> the numeric cell whose right edge is closest.
  num_cells <- ph |> filter(col %in% num_cols)
  if (nrow(supers) > 0) {
    supers <- supers |> filter(str_detect(text, "^[A-Za-z]$"))
    idx <- vapply(seq_len(nrow(supers)), function(i) {
      d <- abs(num_cells$x1 - supers$x[i]) + abs(num_cells$y - supers$y[i])
      which.min(d)
    }, integer(1))
    dist <- abs(num_cells$x1[idx] - supers$x) + abs(num_cells$y[idx] - supers$y)
    if (any(dist > 25)) {
      print(supers[dist > 25, ])
      stop("Superscript flag far from any value on page ", page)
    }
    flags <- tibble(row = num_cells$row[idx], col = num_cells$col[idx], flag = supers$text)
  } else {
    flags <- tibble(row = integer(), col = character(), flag = character())
  }
  flags <- bind_rows(flags, inline_flags)

  # Assemble one record per row (tube).
  text_cell <- function(r, cl) {
    p <- ph |> filter(row == r, col == cl) |> arrange(y, x0)
    if (nrow(p) == 0) return(NA_character_)
    str_squish(paste(p$text, collapse = " "))
  }
  flag_cell <- function(r, cl) {
    f <- flags |> filter(row == r, col == cl)
    if (nrow(f) == 0) "" else paste(sort(unique(f$flag)), collapse = "")
  }

  recs <- map_dfr(seq_len(nrow(anchors)), function(r) {
    dph <- ph |> filter(row == r, col == "description")
    tibble(
      tube_id     = anchors$tube_id[r],
      source_page = page,
      row_y       = anchors$row_y[r],
      station_name = text_cell(r, "station"),
      location_description = text_cell(r, "description"),
      desc_bold   = nrow(dph) > 0 &&
                    all(str_split(paste(dph$fonts, collapse = "|"), "\\|")[[1]] %in% header_fonts),
      mean1 = text_cell(r, "mean1"), mean1_flag = flag_cell(r, "mean1"),
      rail1 = text_cell(r, "rail1"), rail1_flag = flag_cell(r, "rail1"),
      mean2 = text_cell(r, "mean2"), mean2_flag = flag_cell(r, "mean2"),
      rail2 = text_cell(r, "rail2"), rail2_flag = flag_cell(r, "rail2")
    )
  })

  # Manager text kept separately: it is a merged cell spanning a station's rows.
  mgr <- if (rep$has_manager) {
    ph |> filter(col == "manager") |>
      transmute(page = page, y, x0, text, tube_id = anchors$tube_id[row])
  } else NULL

  list(records = recs, manager = mgr)
}

to_num <- function(s) {
  s <- str_replace_all(s, "−", "-")
  out <- suppressWarnings(as.numeric(s))
  out[s %in% c("-", "–", "No Data")] <- NA_real_
  out
}

# ---- Extract ----------------------------------------------------------------
extract_report <- function(rep) {
  message("Reading ", rep$file)
  pd <- suppressMessages(pdftools::pdf_data(rep$file, font_info = TRUE))

  # Check the page range: the table must not continue beyond it.
  has_table <- function(p) any(str_detect(pd[[p]]$text, "^\\(µg/m")) &&
                           any(str_detect(pd[[p]]$text, ID_RE))
  stopifnot(all(vapply(rep$pages, has_table, logical(1))))
  stopifnot(!has_table(min(rep$pages) - 1), !has_table(max(rep$pages) + 1))

  parsed <- map(rep$pages, ~ parse_page(pd[[.x]], .x, rep))
  recs   <- bind_rows(map(parsed, "records"))

  # Station manager: join a station's manager-cell text in reading order,
  # de-duplicating text repeated across a page break.
  if (rep$has_manager) {
    mgr <- bind_rows(map(parsed, "manager")) |>
      mutate(station_code = str_extract(tube_id, "^[A-Z]+")) |>
      arrange(page, y, x0) |>
      group_by(station_code) |>
      summarise(station_manager = str_squish(paste(unique(text), collapse = " ")),
                .groups = "drop")
  }

  long <- bind_rows(
    recs |> transmute(tube_id, source_page, station_name, location_description, desc_bold,
                      year = rep$years[1], mean_txt = mean1, mean_flag = mean1_flag,
                      rail_txt = rail1, rail_flag = rail1_flag),
    recs |> transmute(tube_id, source_page, station_name, location_description, desc_bold,
                      year = rep$years[2], mean_txt = mean2, mean_flag = mean2_flag,
                      rail_txt = rail2, rail_flag = rail2_flag)
  ) |>
    mutate(source_report   = rep$source_report,
           station_code    = str_extract(tube_id, "^[A-Z]+"),
           annual_mean_no2 = to_num(mean_txt),
           rail_contribution = to_num(rail_txt))

  # Sanity: every cell must be a number, a dash, or empty.
  unparsed <- long |> filter((!is.na(mean_txt) & is.na(annual_mean_no2) & !mean_txt %in% c("-", "–", "No Data")) |
                             (!is.na(rail_txt) & is.na(rail_contribution) & !rail_txt %in% c("-", "–", "No Data")))
  if (nrow(unparsed) > 0) { print(unparsed); stop("Unparsed numeric cells") }
  nodata <- long |> filter(mean_txt %in% "No Data" | rail_txt %in% "No Data")
  if (nrow(nodata) > 0) {
    message("Cells printed as 'No Data' (treated as missing): ",
            paste0(nodata$tube_id, " ", nodata$year, collapse = ", "))
  }
  # A rail contribution must never appear without an annual mean.
  orphan <- long |> filter(is.na(annual_mean_no2), !is.na(rail_contribution))
  if (nrow(orphan) > 0) { print(orphan); stop("Rail contribution without annual mean") }
  # Unknown flag letters.
  all_flags <- unique(unlist(str_split(c(long$mean_flag, long$rail_flag), "")))
  unknown <- setdiff(all_flags[all_flags != ""], c(names(rep$flag_map), "a"))
  if (length(unknown) > 0) stop("Unknown flag letters: ", paste(unknown, collapse = ", "))

  has_flag <- function(flags, what) {
    letters_for <- names(rep$flag_map)[rep$flag_map == what]
    if (length(letters_for) == 0) return(NA)
    str_detect(flags, paste0("[", paste(letters_for, collapse = ""), "]"))
  }

  out <- long |>
    filter(!is.na(annual_mean_no2)) |>
    mutate(
      flags_raw_mean = mean_flag,
      flags_raw_rail = rail_flag,
      flag_annualised                = has_flag(mean_flag, "annualised"),
      flag_lowcapture_not_annualised = has_flag(mean_flag, "lowcapture_not_annualised"),
      flag_no_suitable_background    = has_flag(paste0(mean_flag, rail_flag), "no_suitable_background")
    )
  if (rep$has_manager) {
    out <- left_join(out, mgr, by = "station_code")
  } else {
    out$station_manager <- NA_character_
  }
  out
}

tubes <- map_dfr(reports, extract_report)

# ---- Derived columns --------------------------------------------------------
tubes <- tubes |>
  mutate(
    is_background        = desc_bold,
    desc_says_background = str_detect(str_to_lower(location_description), "background"),
    background_marker_disagree = is_background != desc_says_background
  ) |>
  group_by(station_code, year) |>
  mutate(station_has_bg_value = any(is_background)) |>
  ungroup() |>
  mutate(rail_contribution_status = case_when(
    !is.na(rail_contribution)              ~ "reported",
    is_background                          ~ "background_tube",
    flag_no_suitable_background %in% TRUE  ~ "no_suitable_background_flag",
    !station_has_bg_value                  ~ "no_background_value_at_station",
    TRUE                                   ~ "not_calculated_other"
  ))

# ---- Corrections to printing errors in the reports (DECISIONS.md D7) ----------
# Each correction states the printed value it expects, so the script stops if
# the input differs. Corrected rows have flag_corrected = TRUE and a note; the
# printed value is kept in rail_contribution_printed.
corrections <- tribble(
  ~tube_id, ~year, ~printed, ~corrected, ~note,
  "WAT1", 2023,  3.8, 18.5, "Rail contribution printed swapped with WAT2 (2022-23 Table 10, p.72); tube 36.4 - background WAT6 17.9 = 18.5. Assumes the rail contributions, not the annual means, were swapped; the PDF alone cannot confirm which",
  "WAT2", 2023, 18.5,  3.8, "Rail contribution printed swapped with WAT1 (2022-23 Table 10, p.72); tube 21.7 - background WAT6 17.9 = 3.8. Assumes the rail contributions, not the annual means, were swapped; the PDF alone cannot confirm which"
)
tubes <- tubes |>
  mutate(rail_contribution_printed = rail_contribution) |>
  left_join(corrections, by = c("tube_id", "year"))
chk <- tubes |> filter(!is.na(corrected))
stopifnot(nrow(chk) == nrow(corrections),
          isTRUE(all.equal(chk$rail_contribution_printed, chk$printed)))
tubes <- tubes |>
  mutate(rail_contribution = if_else(is.na(corrected), rail_contribution, corrected),
         flag_corrected    = !is.na(corrected),
         correction_note   = note) |>
  select(-printed, -corrected, -note)

# Station names are printed on every row; check they are consistent per code.
name_check <- tubes |> distinct(station_code, station_name) |> count(station_code) |> filter(n > 1)
if (nrow(name_check) > 0) {
  warning("Station codes with more than one printed name: ",
          paste(name_check$station_code, collapse = ", "))
}

tubes <- tubes |>
  select(tube_id, station_code, station_name, station_manager, location_description,
         is_background, desc_says_background, background_marker_disagree,
         year, annual_mean_no2, rail_contribution, rail_contribution_status,
         flag_annualised, flag_lowcapture_not_annualised, flag_no_suitable_background,
         flag_corrected, correction_note, rail_contribution_printed,
         flags_raw_mean, flags_raw_rail, source_report, source_page) |>
  arrange(year, station_code, parse_number(str_remove(tube_id, "^[A-Z]+")))

dir.create("data/processed", showWarnings = FALSE, recursive = TRUE)
write_csv(tubes, "data/processed/aqmn_tubes.csv", na = "")
message("Wrote data/processed/aqmn_tubes.csv: ", nrow(tubes), " rows")
