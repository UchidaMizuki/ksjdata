# Writes the synthetic archives used by the tests. Run from the package root:
# source("tests/testthat/fixtures/make-fixtures.R")

fixtures <- fs::path("tests", "testthat", "fixtures")

square <- function(x, y) {
  sf::st_polygon(list(rbind(
    c(x, y),
    c(x + 1, y),
    c(x + 1, y + 1),
    c(x, y + 1),
    c(x, y)
  )))
}

write_archive <- function(zipfile, write) {
  dir <- fs::dir_create(fs::file_temp())
  write(dir)
  zipfile <- fs::path_abs(zipfile)
  fs::file_delete(zipfile[fs::file_exists(zipfile)])
  zip::zip(zipfile, files = fs::path_file(fs::dir_ls(dir)), root = dir)
}

# An archive with GeoJSON and shapefiles, like N03 since 2017. The GeoJSON
# holds other names and values, so that a test can tell which one was read.
write_archive(fs::path(fixtures, "geojson-and-shapefile.zip"), function(dir) {
  shapefile <- sf::st_sf(
    N03_001 = "東京都",
    N03_007 = "13101",
    geometry = sf::st_sfc(square(139, 35), crs = 6668)
  )
  sf::write_sf(
    shapefile,
    fs::path(dir, "N03-20250101_13.shp"),
    layer_options = "ENCODING=UTF-8"
  )
  geojson <- sf::st_sf(
    "都道府県名" = "geojson",
    geometry = sf::st_sfc(square(139, 35), crs = 4326)
  )
  sf::write_sf(geojson, fs::path(dir, "N03-20250101_13.geojson"))
  readr::write_lines("<gml/>", fs::path(dir, "N03-20250101_13.xml"))
})

# An archive with GeoJSON only.
write_archive(fs::path(fixtures, "geojson.zip"), function(dir) {
  geojson <- sf::st_sf(
    N03_001 = "東京都",
    N03_007 = "13101",
    geometry = sf::st_sfc(square(139, 35), crs = 6668)
  )
  sf::write_sf(geojson, fs::path(dir, "N03-20250101_13.geojson"))
})

# An archive with two shapefiles in Shift_JIS without `.cpg` files, like S05-d
# before 2016. Counts include a published zero and a blank cell.
write_archive(fs::path(fixtures, "shapefile.zip"), function(dir) {
  cargo <- sf::st_sf(
    S05d_001 = c("北海道", "沖縄"),
    S05d_002 = c(0, NA),
    geometry = sf::st_sfc(square(141, 43), square(127, 26), crs = 4612)
  )
  passenger <- sf::st_sf(
    S05d_044 = "東京",
    geometry = sf::st_sfc(sf::st_point(c(139, 35)), crs = 4612)
  )
  sf::write_sf(
    cargo,
    fs::path(dir, "S05-d-10-g_CargoRegionFlow.shp"),
    layer_options = "ENCODING=CP932"
  )
  sf::write_sf(
    passenger,
    fs::path(dir, "S05-d-10-g_PassengerRegionFlow.shp"),
    layer_options = "ENCODING=CP932"
  )
  fs::file_delete(fs::dir_ls(dir, glob = "*.cpg"))
  readr::write_lines("<gml/>", fs::path(dir, "S05-d-10-g.xml"))
})

# An archive with GML only.
write_archive(fs::path(fixtures, "gml.zip"), function(dir) {
  readr::write_lines("<gml/>", fs::path(dir, "N03-20250101_13.xml"))
})

# An archive with the same shapefile in a folder `Shift-JIS` and in a folder
# `UTF-8`, without `.cpg` files, like N02 since 2021. The copies hold other
# values, so that a test can tell which one was read.
write_archive(fs::path(fixtures, "encoding-folders.zip"), function(dir) {
  for (encoding in c("Shift-JIS", "UTF-8")) {
    fs::dir_create(fs::path(dir, "N02-25_GML", encoding))
    station <- sf::st_sf(
      N02_005 = if (encoding == "UTF-8") "東京" else "品川",
      geometry = sf::st_sfc(sf::st_point(c(139.77, 35.68)), crs = 6668)
    )
    sf::write_sf(
      station,
      fs::path(dir, "N02-25_GML", encoding, "N02-25_Station.shp"),
      layer_options = stringr::str_c(
        "ENCODING=",
        if (encoding == "UTF-8") "UTF-8" else "CP932"
      )
    )
  }
  fs::file_delete(fs::dir_ls(dir, glob = "*.cpg", recurse = TRUE))
})

# An archive of archives, one per prefecture, like the national files of P05
# and P11 since 2022.
write_archive(fs::path(fixtures, "nested.zip"), function(dir) {
  for (code in c("01", "13")) {
    write_archive(
      fs::path(dir, stringr::str_c("P05-22_", code, "_GML.zip")),
      function(inner) {
        office <- sf::st_sf(
          P05_001 = stringr::str_c(code, "101"),
          geometry = sf::st_sfc(sf::st_point(c(139, 35)), crs = 6668)
        )
        sf::write_sf(
          office,
          fs::path(inner, stringr::str_c("P05-22_", code, ".shp")),
          layer_options = "ENCODING=UTF-8"
        )
      }
    )
  }
})
