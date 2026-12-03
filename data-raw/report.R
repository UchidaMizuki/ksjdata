# Reports of the scripts in `data-raw/`.

report <- function(message, rows) {
  if (nrow(rows) > 0) {
    message(message)
    print(rows, n = Inf)
  }
}

# Rows of a data object added, removed, or changed since the saved one,
# counted by dataset.
report_changes <- function(name, new, keys) {
  path <- fs::path("data", name, ext = "rda")
  if (!fs::file_exists(path)) {
    return(invisible())
  }
  env <- new.env()
  load(path, envir = env)
  # Numbers are compared without their classes (such as `fs_bytes`).
  plain <- function(data) {
    dplyr::mutate(data, dplyr::across(dplyr::where(is.numeric), as.numeric))
  }
  old <- plain(env[[name]])
  new <- plain(new)
  changes <- dplyr::bind_rows(
    added = dplyr::anti_join(new, old, by = keys),
    removed = dplyr::anti_join(old, new, by = keys),
    changed = new |>
      dplyr::semi_join(old, by = keys) |>
      dplyr::anti_join(old, by = names(new)),
    .id = "change"
  )
  report(
    stringr::str_c("Changes of `", name, "`:"),
    dplyr::count(changes, dataset_code, change)
  )
}
