saveDisturbances <- function(disturbanceList,
                             currentTime,
                             overwrite,
                             runName) {
  written <- character(0) ## collect files written, so the caller can registerOutputs() them
  # Characters that are not allowed in Windows file names are replaced by "_"
  safeFileName <- function(x) gsub("[<>:\"/\\\\|?*]", "_", x)
  
  ## Helper to write one spatial object; returns the path written (character(0) if skipped).
  write_one <- function(obj, sector, layer = NULL) {
    # decide extension and write func
    if (is.null(obj)) {
      warning(sprintf("The layer for %s%s is NULL. Not saving.", sector,
                      if (!is.null(layer)) paste0(" -- ", layer) else ""),
              immediate. = TRUE)
      return(character(0))
    }
    # Coerce and write vector, as a GeoPackage: a shapefile cuts field names to 10 characters
    # (createdInSimulationTime becomes createdInS), and GDAL 3.8 warns once for each value of more
    # than 8 integer digits, such as a date in milliseconds, written to one. The GeoPackage is
    # written to a temporary file, then copied to Paths$outputPath: SQLite needs file locks while
    # it writes, which some network drives do not give. A GeoPackage compares field names without
    # regard to the case of ASCII letters, and terra would write two fields whose names differ
    # only in case as one, losing one field's values without a warning: the later field is
    # renamed, with a warning. Its own key and geometry columns are named fid and geom, or other names where the
    # layer has a field of that name (in any case), so that the field is saved as it is
    if (any(class(obj) %in% c("SpatVector", "sf")) || is(obj, "Spatial")) {
      if (!inherits(obj, "SpatVector")) obj <- terra::vect(obj)
      fname <- paste0("disturbances_", sector,
                      if (!is.null(layer)) paste0("_", layer) else "",
                      "_", currentTime, "_", runName, ".gpkg")
      fname <- safeFileName(fname)
      out_path <- file.path(Paths$outputPath, fname)
      message(sprintf("Writing vector disturbance to %s", out_path))
      fold <- function(x) chartr("ABCDEFGHIJKLMNOPQRSTUVWXYZ", "abcdefghijklmnopqrstuvwxyz", x)
      nms <- names(obj)
      for (i in which(duplicated(fold(nms)))) {
        k <- 1L
        while (fold(paste0(nms[i], "_", k)) %in% fold(nms[-i])) k <- k + 1L
        nms[i] <- paste0(nms[i], "_", k)
      }
      if (!identical(nms, names(obj))) {
        chg <- nms != names(obj)
        warning(sprintf("%s: fields whose names differ only in case are saved as %s", fname,
                        paste(names(obj)[chg], nms[chg], sep = " -> ", collapse = ", ")),
                immediate. = TRUE)
        names(obj) <- nms
      }
      lowNames <- fold(names(obj))
      fid <- "fid"
      while (fid %in% lowNames) fid <- paste0(fid, "_")
      geom <- "geom"
      while (geom %in% lowNames) geom <- paste0(geom, "_")
      tmp <- tempfile(fileext = ".gpkg")
      on.exit(unlink(tmp), add = TRUE)
      tryCatch({
        if (file.exists(out_path) && !isTRUE(overwrite)) {
          stop("file exists. Use 'overwrite=TRUE' to overwrite it")
        }
        terra::writeVector(obj, tmp, filetype = "GPKG", layer = sub("[.]gpkg$", "", fname),
                           options = c(paste0("FID=", fid), paste0("GEOMETRY_NAME=", geom)))
        if (!file.copy(tmp, out_path, overwrite = TRUE)) {
          stop("could not copy it from ", tmp)
        }
      },
      error = function(e) stop(sprintf("writeVector failed for %s (%s): %s", out_path, class(obj)[1], conditionMessage(e)))
      )
      out_path
    }
    # Raster branch
    else if (any(class(obj) %in% c("RasterLayer", "SpatRaster"))) {
      if (!inherits(obj, "SpatRaster")) obj <- terra::rast(obj)
      lyr_count <- tryCatch(terra::nlyr(obj), error = function(...) NA_integer_)
      fname <- paste0("disturbances_", sector,
                      if (!is.null(layer)) paste0("_", layer) else "",
                      "_", currentTime, "_", runName, ".tif")
      fname <- safeFileName(fname)
      out_path <- file.path(Paths$outputPath, fname)
      if (length(out_path) != 1L) {
        lay_lbl <- if (is.null(layer)) "NA" else paste(layer, collapse = ";")
        stop(sprintf("saveDisturbances: expected single filename but got %d for sector=%s layer=%s (run=%s, time=%s)",
                     length(out_path), sector, lay_lbl, runName, currentTime))
      }
      message(sprintf("Writing raster disturbance to %s (layers: %s)",
                      out_path, lyr_count))
      tryCatch(
        terra::writeRaster(obj, out_path, filetype = "GTiff", overwrite = overwrite),
        error = function(e) stop(sprintf("writeRaster failed for %s (%s, %d layers): %s", out_path, class(obj)[1], lyr_count, conditionMessage(e)))
      )
      out_path
    } else {
      stop(sprintf("Objects of class %s can't be used. Please use raster, sp, sf, or terra formats.",
                   paste(class(obj), collapse=",")))
    }
  }
  
  for (sector in names(disturbanceList)) {
    obj <- disturbanceList[[sector]]
    # flat list: single object
    if (any(class(obj) %in% c("SpatVector", "sf", "RasterLayer", "SpatRaster")) ||
        is(obj, "Spatial")) {
      message(sprintf("Layer: %s was likely not generated. Saving current disturbance.", sector))
      written <- c(written, write_one(obj, sector))
    } else if (is.list(obj)) {
      # multi-layer
      layers <- setdiff(names(obj), grep("potential", names(obj), value=TRUE))
      for (lay in layers) {
        message(sprintf("Saving layer: %s -- %s", sector, lay))
        layer_obj <- obj[[lay]]
        # preserve or assign Class
        if (any(class(layer_obj) %in% c("SpatVector", "sf")) || is(layer_obj, "Spatial")) {
          if (!"Class" %in% names(layer_obj) || all(is.na(layer_obj$Class)))
            layer_obj$Class <- lay
        }
        written <- c(written, write_one(layer_obj, sector, lay))
      }
    }
  }
  message(crayon::green(sprintf("All disturbances saved for %s", currentTime)))
  invisible(written)
}
