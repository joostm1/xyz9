"""Flatten KNMI station-series NetCDF into Parquet for the ingest pipe.

One row per station, time, and variable. Grids are refused: a model field would
overwhelm the dataset warehouse. Reads raw/{dataset}/ and writes parquet/{dataset}/.
"""
import json
import math
import sys
import tempfile
import traceback
from datetime import datetime
from pathlib import Path

import numpy
import pyarrow
import pyarrow.parquet
import xarray
from azure.identity import DefaultAzureCredential
from azure.storage.blob import BlobServiceClient

MAX_CELLS = 200_000
SKIP_VARIABLES = {
    "lat",
    "lon",
    "latitude",
    "longitude",
    "height",
    "station",
    "time",
    "station_id",
    "stationname",
}
PARQUET_SCHEMA = pyarrow.schema(
    [
        ("dataset_name", pyarrow.string()),
        ("dataset_version", pyarrow.string()),
        ("source_file", pyarrow.string()),
        ("observed_at", pyarrow.timestamp("us")),
        ("station_id", pyarrow.string()),
        ("latitude", pyarrow.float64()),
        ("longitude", pyarrow.float64()),
        ("variable", pyarrow.string()),
        ("value", pyarrow.float64()),
        ("unit", pyarrow.string()),
    ]
)


def log(config_path, message):
    line = datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ ") + message
    print(line)
    path = Path(config_path).resolve().parent / "decode.log"
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as handle:
        handle.write(line + "\n")


def py_float(value):
    if value is None:
        return None
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    if math.isnan(number) or math.isinf(number):
        return None
    return number


def as_datetime(value):
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.replace(tzinfo=None)
    if hasattr(value, "year") and hasattr(value, "month") and hasattr(value, "day"):
        return datetime(
            int(value.year),
            int(value.month),
            int(value.day),
            int(getattr(value, "hour", 0)),
            int(getattr(value, "minute", 0)),
            int(getattr(value, "second", 0)),
        )
    array = numpy.asarray(value)
    if numpy.issubdtype(array.dtype, numpy.datetime64):
        if numpy.isnat(array):
            return None
        item = array.astype("datetime64[us]").item()
        if isinstance(item, datetime):
            return item.replace(tzinfo=None)
    return None


def decode_text(values, size):
    array = numpy.asarray(values)
    if array.dtype.kind == "S":
        if array.ndim == 1:
            return [item.decode("utf-8", "replace").strip().strip("\x00") for item in array]
        if array.ndim == 2 and array.shape[0] == size:
            return [row.tobytes().decode("utf-8", "replace").strip().strip("\x00") for row in array]
    if array.dtype.kind == "U":
        if array.ndim == 1:
            return [str(item).strip() for item in array]
        if array.ndim == 2 and array.shape[0] == size:
            return ["".join(row).strip() for row in array]
    if array.dtype.kind == "O" and array.ndim == 1:
        return ["" if item is None else str(item).strip() for item in array]
    return None


def station_labels(dataset):
    if "station" not in dataset.dims:
        return []
    size = int(dataset.sizes["station"])
    for name in ("station_id", "stationname", "station"):
        if name not in dataset.variables or "station" not in dataset[name].dims:
            continue
        labels = decode_text(dataset[name].values, size)
        if labels is not None and len(labels) == size:
            return labels
        variable = dataset[name]
        if variable.dims == ("station",) and variable.dtype.kind in "iu":
            return [str(int(item)) for item in variable.values]
    return [str(index) for index in range(size)]


def axis_float(dataset, names, dim, index):
    if dim is None or index is None:
        for name in names:
            if name in dataset.variables and dataset[name].ndim == 0:
                return py_float(dataset[name].values)
        return None
    for name in names:
        if name not in dataset.variables:
            continue
        variable = dataset[name]
        if variable.dims == (dim,):
            return py_float(variable.values[index])
    return None


def rows_from_dataset(dataset, dataset_name, dataset_version, source_file):
    labels = station_labels(dataset)
    station_dim = "station" if "station" in dataset.dims else None
    rows = []
    for name, variable in dataset.data_vars.items():
        if name in SKIP_VARIABLES or name.endswith("_bounds") or "time" not in variable.dims:
            continue
        if variable.dtype.kind not in "fiu":
            continue
        cells = 1
        for count in variable.shape:
            cells *= int(count)
        if cells > MAX_CELLS:
            raise RuntimeError(
                f"{source_file} variable {name} has {cells} values; this loader flattens station series"
            )
        unit = str(variable.attrs.get("units", "") or "")
        values = numpy.asarray(variable.values)
        for coord in numpy.ndindex(values.shape):
            number = py_float(values[coord])
            if number is None:
                continue
            at = dict(zip(variable.dims, coord))
            station_at = at.get("station")
            time_raw = dataset["time"].values[at["time"]] if "time" in dataset.variables else None
            rows.append(
                {
                    "dataset_name": dataset_name,
                    "dataset_version": dataset_version,
                    "source_file": source_file,
                    "observed_at": as_datetime(time_raw),
                    "station_id": labels[station_at] if station_at is not None and station_at < len(labels) else None,
                    "latitude": axis_float(dataset, ("latitude", "lat"), station_dim, station_at),
                    "longitude": axis_float(dataset, ("longitude", "lon"), station_dim, station_at),
                    "variable": name,
                    "value": number,
                    "unit": unit,
                }
            )
    return rows


def write_parquet(rows, path):
    table = pyarrow.Table.from_pylist(rows, schema=PARQUET_SCHEMA)
    pyarrow.parquet.write_table(table, path)


def decode_bytes(payload, dataset_name, dataset_version, source_file):
    with tempfile.NamedTemporaryFile(suffix=".nc", delete=False) as handle:
        handle.write(payload)
        netcdf_path = handle.name
    try:
        with xarray.open_dataset(netcdf_path, engine="netcdf4") as dataset:
            return rows_from_dataset(dataset, dataset_name, dataset_version, source_file)
    finally:
        Path(netcdf_path).unlink(missing_ok=True)


def main(config_path):
    config = json.loads(Path(config_path).read_text(encoding="utf-8-sig"))
    dataset_name = config["dataset_name"]
    dataset_version = config["dataset_version"]
    raw_prefix = f"raw/{dataset_name}/"
    parquet_prefix = f"parquet/{dataset_name}/"
    service = BlobServiceClient(
        account_url=f"https://{config['storage_account']}.blob.core.windows.net",
        credential=DefaultAzureCredential(exclude_interactive_browser_credential=True),
    )
    container = service.get_container_client(config["container"])
    failed = False
    for blob in container.list_blobs(name_starts_with=raw_prefix):
        if not blob.name.endswith(".nc"):
            continue
        stem = blob.name.rsplit("/", 1)[-1][: -len(".nc")]
        target_name = f"{parquet_prefix}{stem}.parquet"
        target = container.get_blob_client(target_name)
        if target.exists():
            continue
        log(config_path, f"decode {blob.name}")
        try:
            payload = container.get_blob_client(blob.name).download_blob().readall()
            rows = decode_bytes(payload, dataset_name, dataset_version, blob.name)
            with tempfile.NamedTemporaryFile(suffix=".parquet", delete=False) as handle:
                parquet_path = handle.name
            try:
                write_parquet(rows, parquet_path)
                with open(parquet_path, "rb") as handle:
                    target.upload_blob(handle, overwrite=True)
            finally:
                Path(parquet_path).unlink(missing_ok=True)
            log(config_path, f"wrote {target_name} ({len(rows)} rows)")
        except Exception:
            failed = True
            log(config_path, traceback.format_exc().rstrip())
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("usage: knmi_decode.py config.json", file=sys.stderr)
        sys.exit(2)
    main(sys.argv[1])
