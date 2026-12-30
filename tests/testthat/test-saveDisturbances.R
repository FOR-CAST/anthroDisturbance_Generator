# tests/testthat/test-saveDisturbances.R
# Set up temporary output directory and clear previous disturbance files
output_dir <- tempdir()
Paths <<- list(outputPath = output_dir) # Use <<- to assign in the global environment
# Clean up any existing disturbance files
existing <- list.files(output_dir, pattern = "^disturbances_", full.names = TRUE)
if (length(existing)) unlink(existing, recursive = TRUE)

# Core functionality tests

test_that("single SpatVector sector is saved as a GeoPackage", {
  pts <- vect(sf::st_as_sf(data.frame(x = 1:2, y = 3:4), coords = c("x", "y")))
  disturbances <- list(sectorA = pts)
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = "T1",
                     overwrite = TRUE,
                     runName = "runX"),
    "Layer: sectorA was likely not generated"
  )
  base <- file.path(output_dir, "disturbances_sectorA_T1_runX")
  expect_true(file.exists(paste0(base, ".gpkg")))
})

test_that("single RasterLayer sector is saved as tiff", {
  testthat::skip_if_not_installed("raster")
  r <- raster::raster(nrows = 5, ncols = 5)
  raster::values(r) <- 1
  disturbances <- list(sectorB = r)
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = "IC",
                     overwrite = TRUE,
                     runName = "runY"),
    "Layer: sectorB was likely not generated"
  )
  tif <- file.path(output_dir, "disturbances_sectorB_IC_runY.tif")
  expect_true(file.exists(tif))
})

test_that("multi-layer sector saves only non-potential layers", {
  vec <- vect(sf::st_as_sf(data.frame(x = 10, y = 20), coords = c("x", "y")))
  rastL <- rast(nrows = 3, ncols = 3)
  values(rastL) <- 2
  disturbances <- list(sectorC = list(
    potentialLayer = vec,
    actual = vec,
    rastL = rastL
  ))
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = 2025,
                     overwrite = FALSE,
                     runName = "testRun"),
    "Saving layer: sectorC -- actual"
  )
  gpkg_actual <- file.path(output_dir, "disturbances_sectorC_actual_2025_testRun.gpkg")
  tif_rastL <- file.path(output_dir, "disturbances_sectorC_rastL_2025_testRun.tif")
  expect_true(file.exists(gpkg_actual))
  expect_true(file.exists(tif_rastL))
  # potential layer should not be saved
  no_gpkg <- file.path(output_dir, "disturbances_sectorC_potentialLayer_2025_testRun.gpkg")
  expect_false(file.exists(no_gpkg))
})

test_that("NULL layers issue warnings and are not saved", {
  disturbances <- list(sectorD = list(layer1 = NULL))
  expect_warning(
    saveDisturbances(disturbances,
                     currentTime = "T2",
                     overwrite = TRUE,
                     runName = "r1"),
    "The layer for sectorD -- layer1 is NULL. Not saving."
  )
  file_path <- file.path(output_dir, "disturbances_sectorD_layer1_T2_r1.gpkg")
  expect_false(file.exists(file_path))
})

test_that("unsupported classes throw errors", {
  disturbances <- list(sectorE = list(layer1 = data.frame(a = 1)))
  expect_error(
    saveDisturbances(disturbances,
                     currentTime = "T3",
                     overwrite = TRUE,
                     runName = "r2"),
    "Objects of class"
  )
})

# Edge case tests

# 1. sf polygon input

test_that("sf polygon is saved as a GeoPackage", {
  poly <- st_as_sf(
    data.frame(id = 1),
    geometry = st_sfc(st_polygon(list(rbind(c(0,0), c(1,0), c(1,1), c(0,0)))))
  )
  disturbances <- list(sectorF = poly)
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = "T6",
                     overwrite = TRUE,
                     runName = "runZ"),
    "Layer: sectorF was likely not generated"
  )
  gpkg <- file.path(output_dir, "disturbances_sectorF_T6_runZ.gpkg")
  expect_true(file.exists(gpkg))
})

# 2. SpatRaster input

test_that("SpatRaster sector is saved as tiff", {
  sr <- rast(nrows = 2, ncols = 2)
  values(sr) <- 5
  disturbances <- list(sectorG = sr)
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = 2025,
                     overwrite = TRUE,
                     runName = "rg"),
    "Layer: sectorG was likely not generated"
  )
  tif <- file.path(output_dir, "disturbances_sectorG_2025_rg.tif")
  expect_true(file.exists(tif))
})

# 3. sp SpatialPointsDataFrame input

test_that("sp SpatialPointsDataFrame is saved as a GeoPackage", {
  coords <- matrix(c(1,2,3,4), ncol = 2, byrow = TRUE)
  sp_pts <- SpatialPointsDataFrame(coords,
                                   data = data.frame(val = c(1,2)))
  disturbances <- list(sectorH = sp_pts)
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = "IC",
                     overwrite = TRUE,
                     runName = "runSP"),
    "Layer: sectorH was likely not generated"
  )
  gpkg <- file.path(output_dir, "disturbances_sectorH_IC_runSP.gpkg")
  expect_true(file.exists(gpkg))
})

# 4. overwrite = FALSE on existing file triggers error

test_that("overwrite = FALSE with existing file errors", {
  pts <- vect(sf::st_as_sf(data.frame(x = 5, y = 6), coords = c("x", "y")))
  disturbances <- list(sectorI = pts)
  # first write succeeds
  saveDisturbances(disturbances, currentTime = "T4", overwrite = TRUE, runName = "runI")
  # second write should error when overwrite = FALSE
  expect_error(
    saveDisturbances(disturbances, currentTime = "T4", overwrite = FALSE, runName = "runI"),
    "file exists"
  )
})

# 5. existing Class column is preserved

test_that("existing Class column is preserved", {
  poly2 <- st_as_sf(
    data.frame(Class = c("A", "B"), id = 1:2),
    geometry = st_sfc(st_point(c(0,0)), st_point(c(1,1)))
  )
  disturbances <- list(sectorJ = poly2)
  saveDisturbances(disturbances,
                   currentTime = "T5",
                   overwrite = TRUE,
                   runName = "runJ")
  out <- vect(file.path(output_dir, "disturbances_sectorJ_T5_runJ.gpkg"))
  expect_equal(as.character(out$Class), c("A", "B"))
})

# 5b. long field names and large numbers are kept, with no warning (a shapefile cuts the names
# to 10 characters, and GDAL 3.8 warns for each value of more than 8 integer digits)

test_that("a saved layer keeps long field names and large numbers", {
  pts <- vect(sf::st_as_sf(data.frame(x = 1:2, y = 3:4), coords = c("x", "y")))
  pts$createdInSimulationTime <- c(2030L, 2035L)
  pts$STAKED_MS <- c(1308240000000, 1308240000001)
  disturbances <- list(sectorM = list(roads = pts))
  expect_no_warning(
    saved <- saveDisturbances(disturbances, currentTime = 2035, overwrite = TRUE, runName = "runM")
  )
  expect_identical(basename(saved), "disturbances_sectorM_roads_2035_runM.gpkg")
  out <- vect(saved)
  expect_identical(names(out), c("createdInSimulationTime", "STAKED_MS", "Class"))
  expect_equal(out$createdInSimulationTime, c(2030, 2035))
  expect_equal(out$STAKED_MS, c(1308240000000, 1308240000001))
})

# 5c. fields named like a GeoPackage's own key and geometry columns are saved as they are

test_that("a saved layer keeps fields named fid and geom", {
  pts <- vect(sf::st_as_sf(data.frame(x = 1:2, y = 3:4), coords = c("x", "y")))
  pts$FID <- c(7, 7)
  pts$geom <- c("a", "b")
  saved <- saveDisturbances(list(sectorN = pts), currentTime = 2035, overwrite = TRUE,
                            runName = "runN")
  out <- vect(saved)
  expect_identical(names(out), c("FID", "geom"))
  expect_equal(out$FID, c(7, 7))
  expect_identical(out$geom, c("a", "b"))
})

# 5d. fields whose names differ only in case are both saved, the later one renamed

test_that("a saved layer keeps fields whose names differ only in case", {
  pts <- vect(sf::st_as_sf(data.frame(x = 1:2, y = 3:4), coords = c("x", "y")))
  pts$CLASS <- c("Quarry", "Pit")
  pts$class_1 <- c("x", "y")
  # the module adds Class, as the layer has no field of exactly that name
  expect_warning(
    saved <- saveDisturbances(list(sectorP = list(mines = pts)), currentTime = 2035,
                              overwrite = TRUE, runName = "runP"),
    "saved as Class -> Class_2"
  )
  out <- vect(saved)
  expect_identical(names(out), c("CLASS", "class_1", "Class_2"))
  expect_identical(out$CLASS, c("Quarry", "Pit"))
  expect_identical(out$Class_2, c("mines", "mines"))
})

# 5e. the GeoPackage is written to a temporary file, then copied to the output folder

test_that("a saved layer is written outside the output folder, then copied in", {
  old <- Paths
  on.exit(Paths <<- old, add = TRUE)
  out_dir <- file.path(tempdir(), "saveDisturbances-copy")
  dir.create(out_dir, showWarnings = FALSE)
  on.exit(unlink(out_dir, recursive = TRUE), add = TRUE)
  Paths <<- list(outputPath = out_dir)
  written <- character(0)
  f <- saveDisturbances
  mockery::stub(f, "terra::writeVector", function(x, filename, ...) {
    written <<- c(written, filename)
    terra::writeVector(x, filename, ...)
  })
  pts <- vect(sf::st_as_sf(data.frame(x = 1:2, y = 3:4), coords = c("x", "y")))
  saved <- f(list(sectorO = pts), currentTime = 2035, overwrite = TRUE, runName = "runO")
  expect_length(written, 1L)
  expect_false(identical(normalizePath(dirname(written)), normalizePath(out_dir)))
  # the temporary file is removed, and the layer inside the copy is named after it
  expect_false(file.exists(written))
  expect_identical(list.files(out_dir), "disturbances_sectorO_2035_runO.gpkg")
  expect_identical(sf::st_layers(saved)$name, "disturbances_sectorO_2035_runO")
  expect_equal(nrow(vect(saved)), 2)
})

# 6. sector with only potential layers creates no files

test_that("sector with only potential layers creates no files", {
  vec2 <- vect(sf::st_as_sf(data.frame(x = 2, y = 2), coords = c("x", "y")))
  disturbances <- list(sectorK = list(potential1 = vec2))
  msg <- capture_messages(
    saveDisturbances(disturbances,
                     currentTime = "T6",
                     overwrite = TRUE,
                     runName = "runK")
  )
  expect_true(any(grepl("All disturbances saved for T6", msg)))
  files <- list.files(output_dir, pattern = "sectorK", full.names = TRUE)
  expect_length(files, 0)
})

# 7. case-sensitive potential filtering: uppercase 'PotentialX' is saved

test_that("uppercase 'PotentialX' layer is saved", {
  vec3 <- vect(sf::st_as_sf(data.frame(x = 3, y = 3), coords = c("x", "y")))
  disturbances <- list(sectorL = list(PotentialX = vec3))
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = 2025,
                     overwrite = TRUE,
                     runName = "runL"),
    "Saving layer: sectorL -- PotentialX"
  )
  gpkg <- file.path(output_dir, "disturbances_sectorL_PotentialX_2025_runL.gpkg")
  expect_true(file.exists(gpkg))
})

# 8. empty disturbance list prints final message and writes nothing

test_that("empty disturbance list does nothing but confirms save", {
  msg <- capture_messages(
    saveDisturbances(list(),
                     currentTime = "T7",
                     overwrite = TRUE,
                     runName = "runEmpty")
  )
  expect_true(any(grepl("All disturbances saved for T7", msg)))
  files <- list.files(output_dir, pattern = "runEmpty", full.names = TRUE)
  expect_length(files, 0)
})

# 9. unusual runName and sector names handled correctly

test_that("unusual names with spaces and punctuation are saved", {
  pts <- vect(sf::st_as_sf(data.frame(x = 7, y = 8), coords = c("x", "y")))
  disturbances <- list("sec tor!" = pts)
  run_name <- "run:Special*"
  expect_message(
    saveDisturbances(disturbances,
                     currentTime = "T8",
                     overwrite = TRUE,
                     runName = run_name),
    "Layer: sec tor! was likely not generated"
  )
  # characters not allowed in file names (e.g., ":" and "*") are replaced by "_"
  files <- list.files(output_dir)
  expect_true(any(grepl("disturbances_sec tor!_T8_run_Special_", files, fixed = TRUE)))
})
