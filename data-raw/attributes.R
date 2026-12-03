# Functions that read the attribute table of KSJ into `ksj_attributes`. Used by
# `data-raw/update.R`.

attribute_table_url <- "https://nlftp.mlit.go.jp/ksj/gml/codelist/shape_property_table2.xlsx"

read_attributes <- function() {
  table <- read_attribute_table(attribute_table_url) |>
    fill_cells() |>
    split_patterns()

  report(
    "Layers without a shapefile name pattern (dropped):",
    table |>
      dplyr::filter(is.na(layer_pattern)) |>
      dplyr::distinct(dataset_code, feature_name)
  )
  table <- table |>
    dplyr::filter_out(is.na(layer_pattern)) |>
    dplyr::mutate(year = parse_version_year(version_name))
  report(
    "Versions without a year (their names are not used):",
    table |>
      dplyr::filter(is.na(year)) |>
      dplyr::distinct(dataset_code, version_name)
  )

  table |>
    name_unique_layers() |>
    dplyr::select(
      dataset_code,
      version_name,
      year,
      layer_pattern,
      feature_name,
      attribute_code,
      attribute_name,
      note
    )
}

read_attribute_table <- function(url) {
  path <- fs::file_temp(ext = "xlsx")
  curl::curl_download(url, path)
  readxl::read_excel(path, sheet = "全データ", skip = 3, col_types = "text") |>
    rlang::set_names(c(
      "category_name",
      "subcategory_name",
      "feature_name",
      "version_name",
      "year_name",
      "layer_pattern",
      "attribute_name",
      "attribute_code",
      "dataset_code",
      "note"
    ))
}

# Cells are merged: the dataset, the layer, and the version are given on the
# first row of their group only. A cell that holds only a note in brackets,
# such as `（小班区画）`, continues the layer above it.
fill_cells <- function(table) {
  table |>
    dplyr::mutate(
      layer_pattern = dplyr::replace_when(
        layer_pattern,
        stringr::str_detect(layer_pattern, "^\\s*[（(]") ~ NA
      )
    ) |>
    tidyr::fill(dataset_code) |>
    tidyr::fill(feature_name, version_name, layer_pattern, .by = dataset_code)
}

# A cell can list several layers, one per line. Text after the file name in
# the same line (such as `（特別用途地区）`) is not part of the pattern.
split_patterns <- function(table) {
  table |>
    dplyr::mutate(
      layer_pattern = stringr::str_split(layer_pattern, "\\r?\\n")
    ) |>
    tidyr::unnest_longer(layer_pattern) |>
    dplyr::mutate(
      layer_pattern = layer_pattern |>
        stringr::str_remove("[（(].*$") |>
        stringr::str_trim()
    ) |>
    dplyr::filter_out(layer_pattern == "")
}

parse_version_year <- function(version_name) {
  as.integer(stringr::str_match(version_name, "^(\\d{4})年(?:度)?版$")[, 2])
}

# A layer gets Japanese names only if its codes and names are unique within
# it.
name_unique_layers <- function(table) {
  keys <- c("dataset_code", "version_name", "layer_pattern")
  unique_layer <- function(attribute_code, attribute_name) {
    !anyDuplicated(attribute_code) && !anyDuplicated(attribute_name)
  }
  table <- table |>
    dplyr::mutate(
      unique = unique_layer(attribute_code, attribute_name),
      .by = dplyr::all_of(keys)
    )

  report(
    "Layers whose codes or names are not unique (names are not used):",
    table |>
      dplyr::filter_out(unique) |>
      dplyr::filter(
        dplyr::n() > 1,
        .by = c(dplyr::all_of(keys), attribute_name)
      ) |>
      dplyr::distinct(dataset_code, layer_pattern, attribute_name)
  )
  table |>
    dplyr::mutate(
      attribute_name = dplyr::replace_when(attribute_name, !unique ~ NA)
    ) |>
    dplyr::select(!unique)
}
