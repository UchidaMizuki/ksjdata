#' Get National Land Numerical Information
#'
#' `ksj_get()` downloads and reads one file of [ksj_available], and returns one
#' of its layers as an `sf` tibble. Only that file is downloaded. Each file is
#' read once and cached by the bundled 'targets' pipelines (see the tarchives
#' package), so later calls read the cache. To get several files, iterate over
#' their names, for example with `purrr::map()`.
#'
#' The first time in a session that a dataset is requested, the pages of its
#' terms of use are shown: the page of the dataset (`page_url` in
#' [ksj_available]), whose links lead to the page of each version with its
#' terms, and the terms of the site. Terms can differ
#' by release and by area, and some older releases cannot be used commercially
#' (非商用). Complying with them is up to you: published or processed data must
#' credit the source (National Land Numerical Information, with the name of the
#' dataset, by the Ministry of Land, Infrastructure, Transport and Tourism),
#' and processed data must say that they were processed.
#'
#' @param file_name Name of a file: a value of `file_name` in [ksj_available].
#' @param layer If the file holds more than one layer (data file), the layer to
#'   return: its name in the archive (the file name without the extension), or
#'   its `layer_pattern` or `feature_name` in [ksj_attributes].
#' @param col_names How to name the columns. Unlike in readr, it chooses a
#'   naming, not the names themselves:
#'   * `"ja"` (the default): Japanese names of the attribute table
#'     ([ksj_attributes]). They are used only if the columns of the layer are
#'     exactly the codes that the attribute table lists for the release of the
#'     file, which it does only for the latest release of a dataset.
#'   * `"raw"`: the names of the file, usually attribute codes such as
#'     `N03_001`. Use it for older releases.
#' @returns An `sf` tibble with the attributes and the geometry of the layer,
#'   as published.
#' @export
#' @examples
#' \dontrun{
#' ksj_get("N03-20260101_13_GML.zip")
#'
#' # Several files
#' files <- ksj_available |>
#'   dplyr::filter(
#'     dataset_code == "N03",
#'     year == 2026,
#'     prefecture_code %in% c("13", "14")
#'   )
#' purrr::map(files$file_name, ksj_get)
#' }
ksj_get <- function(file_name, layer = NULL, col_names = c("ja", "raw")) {
  check_string(file_name)
  check_string(layer, allow_null = TRUE)
  col_names <- rlang::arg_match(col_names)
  file <- ksj_find_file(file_name)
  ksj_inform_terms(file)

  layers <- ksj_read_target(file)
  name <- ksj_select_layer(layers, file, layer)
  data <- layers[[name]]
  if (col_names == "ja") {
    data <- ksj_name_columns(data, file, name)
  }
  data
}

# Builds the target of a file, if needed, and returns its named list of layers.
# The target keeps the URL it was built from, so that the data of another file
# are never returned.
ksj_read_target <- function(file, call = rlang::caller_env()) {
  value <- ksj_get_archive(
    ksj_target_name(file$file_name),
    stringr::str_to_lower(file$dataset_code)
  )
  if (!identical(value$url, file$url)) {
    cli::cli_abort(
      c(
        "The cached data of {.file {file$file_name}} are not from its URL in {.code ksj_available}.",
        i = "Restart R to rebuild them, for example after reinstalling ksjdata."
      ),
      class = "ksjdata_error_target",
      call = call
    )
  }
  value$layers
}

ksj_get_archive <- function(name, pipeline) {
  tarchives::tar_get_archive_raw(
    name = name,
    package = "ksjdata",
    pipeline = pipeline
  )
}

# Files ------------------------------------------------------------------------

# The row of `ksj_available` of a file. File names are unique.
ksj_find_file <- function(file_name, call = rlang::caller_env()) {
  available <- ksjdata::ksj_available
  file <- available[available$file_name == file_name, ]
  if (nrow(file) == 0) {
    cli::cli_abort(
      c(
        "Can't find {.file {file_name}} in {.code ksj_available}.",
        i = "Use a value of {.field file_name} in {.code ksj_available}."
      ),
      class = "ksjdata_error_file",
      call = call
    )
  }
  file
}

# rlang points to the terms of a dataset once per session, by the id of the
# dataset. The terms are not copied: they can differ by release and by area,
# and the pages of the site do not state them in a form that can be read for
# each file.
ksj_inform_terms <- function(file) {
  cli::cli_inform(
    c(
      "Check the terms of use of {file$dataset_code} ({file$dataset_name}) for this release on its page.",
      "!" = "Terms can differ by release and by area; some older releases cannot be used commercially.",
      i = "{.url {file$page_url}}",
      i = "{.url {ksj_terms_url()}}"
    ),
    .frequency = "once",
    .frequency_id = ksj_terms_id(file$dataset_code)
  )
}

ksj_terms_id <- function(dataset_code) {
  stringr::str_c("ksjdata_terms_", dataset_code)
}

# Page of the terms of use of the site, which lists the terms that the pages
# of the datasets refer to.
ksj_terms_url <- function() {
  "https://nlftp.mlit.go.jp/ksj/other/agreement.html"
}

# Layers -----------------------------------------------------------------------

# Layers of `ksj_attributes` (one per version and pattern) that describe a
# layer of a file: their pattern matches its name, or their codes are exactly
# its columns.
ksj_described_layers <- function(name, columns, dataset_code) {
  attributes <- ksjdata::ksj_attributes
  attributes <- attributes[
    ksj_dataset_key(attributes$dataset_code) == ksj_dataset_key(dataset_code),
  ]
  layers <- vctrs::vec_split(
    attributes,
    attributes[c("version_name", "layer_pattern")]
  )$val
  keep(layers, \(layer) {
    ksj_matches_pattern(name, layer) || setequal(layer$attribute_code, columns)
  })
}

# The attribute table and the download pages write the codes of some datasets
# differently (`G04a` and `G04-a`, `A18s_a` and `A18s-a`), so they are compared
# without `-` and `_`.
ksj_dataset_key <- function(dataset_code) {
  stringr::str_remove_all(dataset_code, "[-_]")
}

ksj_matches_pattern <- function(name, layer) {
  stringr::str_detect(name, ksj_layer_regex(layer$layer_pattern[[1]]))
}

# Regular expression of a shapefile name pattern of the attribute table. The
# placeholders stand for digits: `YY` and `YYYY` for years, `MM` for months,
# `DD` for days, `PP` for prefecture codes, `CCCCC` for municipality codes,
# `AA` for subprefecture codes, and `mmmm` for mesh codes.
ksj_layer_regex <- function(pattern) {
  placeholders <- c(
    YYYY = "[0-9]{4}",
    CCCCC = "[0-9]{5}",
    mmmm = "[0-9]{4}",
    YY = "[0-9]{2}",
    MM = "[0-9]{2}",
    DD = "[0-9]{2}",
    PP = "[0-9]{2}",
    AA = "[0-9]{2}"
  )
  regex <- pattern |>
    stringr::str_remove(stringr::regex("\\.shp$", ignore_case = TRUE)) |>
    stringr::str_escape() |>
    stringr::str_replace_all(
      stringr::str_flatten(names(placeholders), "|"),
      \(placeholder) unname(placeholders[placeholder])
    )
  stringr::str_c("^", regex, "$")
}

ksj_columns <- function(data) {
  setdiff(names(data), attr(data, "sf_column"))
}

# Values of `layer` that select each layer of a file.
ksj_layer_labels <- function(layers, dataset_code) {
  map(names(layers), \(name) {
    columns <- ksj_columns(layers[[name]])
    described <- ksj_described_layers(name, columns, dataset_code)
    described <- vctrs::vec_rbind(!!!described)
    unique(c(name, described$layer_pattern, described$feature_name))
  })
}

ksj_select_layer <- function(layers, file, layer, call = rlang::caller_env()) {
  layer_names <- names(layers)
  labels <- ksj_layer_labels(layers, file$dataset_code)
  listed <- rlang::set_names(
    cli_escape(map_chr(labels, stringr::str_flatten_comma)),
    "*"
  )

  if (is.null(layer)) {
    if (length(layer_names) == 1) {
      return(layer_names)
    }
    cli::cli_abort(
      c(
        "{.file {file$file_name}} holds more than one layer.",
        i = "Choose one with {.arg layer}:",
        listed
      ),
      class = "ksjdata_error_layer",
      call = call
    )
  }

  selected <- layer_names[map_lgl(labels, \(choices) layer %in% choices)]
  if (length(selected) != 1) {
    problem <- if (length(selected) == 0) {
      "{.file {file$file_name}} has no layer {.val {layer}}."
    } else {
      "{.val {layer}} matches more than one layer of {.file {file$file_name}}."
    }
    cli::cli_abort(
      c(problem, i = "Its layers are:", listed),
      class = "ksjdata_error_layer",
      call = call
    )
  }
  selected
}

# Names ------------------------------------------------------------------------

# Renames the columns of a layer to the Japanese names of the attribute table.
# The columns must be exactly the codes of a layer of the attribute table for
# the release of the file. If several layers have these codes, the one whose
# pattern matches the name is used; layers that share codes and names (A10)
# are interchangeable.
ksj_name_columns <- function(data, file, name, call = rlang::caller_env()) {
  fail <- function(problem) {
    cli::cli_abort(
      c(
        "Can't name the columns of layer {.val {name}} of {.file {file$file_name}}.",
        x = cli_escape(problem),
        i = "Use {.code col_names = \"raw\"} to keep the names of the file."
      ),
      class = "ksjdata_error_names",
      call = call
    )
  }

  columns <- ksj_columns(data)
  described <- ksj_described_layers(name, columns, file$dataset_code) |>
    keep(\(layer) layer$year[[1]] %in% file$year)
  if (length(described) == 0) {
    fail(cli::format_inline(
      "The attribute table doesn't describe this layer for the release of {file$year}."
    ))
  }

  same <- keep(described, \(layer) {
    setequal(layer$attribute_code, columns) &&
      !anyDuplicated(layer$attribute_code)
  })
  if (length(same) == 0) {
    fail(ksj_column_differences(columns, described[[1]]$attribute_code))
  }
  if (length(same) > 1) {
    by_pattern <- keep(same, \(layer) ksj_matches_pattern(name, layer))
    if (length(by_pattern) > 0) {
      same <- by_pattern
    }
  }
  named <- map(same, \(layer) layer$attribute_name[order(layer$attribute_code)])
  if (length(unique(named)) > 1) {
    fail("The columns match several layers of the attribute table.")
  }

  attributes <- same[[1]]
  if (anyNA(attributes$attribute_name)) {
    fail("The attribute table doesn't give unique names to this layer.")
  }
  index <- vctrs::vec_match(attributes$attribute_code, names(data))
  names(data)[index] <- attributes$attribute_name
  data
}

ksj_column_differences <- function(columns, codes) {
  unexpected <- setdiff(columns, codes)
  missing <- setdiff(codes, columns)
  if (length(unexpected) == 0 && length(missing) == 0) {
    return("The attribute table lists a code of this layer more than once.")
  }
  stringr::str_flatten(
    c(
      if (length(unexpected) > 0) {
        cli::format_inline(
          "Columns not in the attribute table: {.field {unexpected}}."
        )
      },
      if (length(missing) > 0) {
        cli::format_inline("Columns missing from the data: {.field {missing}}.")
      }
    ),
    " "
  )
}

# Utilities --------------------------------------------------------------------

# Text from the data, escaped so that cli shows it as it is.
cli_escape <- function(x) {
  stringr::str_replace_all(x, c("\\{" = "{{", "\\}" = "}}"))
}
