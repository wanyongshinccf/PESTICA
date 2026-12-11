"""Read PhysIO extractor files and resample them to a common 50 Hz time base.

Usage:
    python read_physio_extracted_cli.py -ext EXT.txt -card PULS.txt \
        -resp RESP.txt -TR 1.79 [-out output.txt]

Options:
    -ext   path to the EXT (trigger) file
    -card  path to the PULS (cardiac) file
    -resp  path to the RESP (respiration) file
    -TR    repetition time in seconds
    -dir   optional output directory
    -out   optional output text file (columns: ext, card, resp)
"""
import argparse

import numpy as np
from scipy.interpolate import PchipInterpolator
from pathlib import Path


def _read_two_column_file(filename):
    """Read a two-column (time, data) text file.

    The first line is treated as a header and skipped; any later line that
    does not contain exactly two numbers is ignored.
    """
    times, data = [], []
    with open(filename, "r") as fid:
        next(fid, None)  # skip header line
        for line in fid:
            nums = []
            for token in line.split():
                try:
                    nums.append(float(token))
                except ValueError:
                    break  # sscanf stops at the first non-numeric token
            if len(nums) == 2:
                times.append(nums[0])
                data.append(nums[1])
    return np.array(times, dtype=float), np.array(data, dtype=float)


def read_physioExtracted(fnext, fnresp, fncard, TR, DS=50):
    """Read PhysIO extractor files and resample them to a common time base.

    Parameters
    ----------
    fnext, fnresp, fncard : str
        Paths to the EXT (trigger), RESP and PULS (cardiac) text files.
    TR : float
        Repetition time in seconds.
    DS : int, optional
        Target sampling rate in Hz (default 50).

    Returns
    -------
    fext, fcard, fresp : np.ndarray
        Trigger, cardiac and respiratory signals resampled at DS Hz.
    """
    card_time, card_data = _read_two_column_file(fncard)
    resp_time, resp_data = _read_two_column_file(fnresp)
    ext_time, ext_data = _read_two_column_file(fnext)

    # Find trigger timing
    dext_data = np.diff(ext_data)
    ext_trig = np.flatnonzero(dext_data == 1)
    if len(ext_trig) < 2:
        raise ValueError("Fewer than two triggers found in the EXT file.")
    dur_ext_trig = np.diff(ext_trig)

    SR_ext = np.floor(np.mean(dur_ext_trig) + 0.5) / TR  # MATLAB-style round
    dt_ext = ext_time[1] - ext_time[0]
    SR_resp = SR_ext * dt_ext / (resp_time[1] - resp_time[0])
    SR_card = SR_ext * dt_ext / (card_time[1] - card_time[0])

    # Relative time tables
    ext_time_rel = (ext_time - ext_time[0]) / SR_ext
    card_time_rel = (card_time - ext_time[0]) / SR_ext
    resp_time_rel = (resp_time - ext_time[0]) / SR_ext

    # Resample at DS Hz
    step = SR_ext / DS
    if abs(step - round(step)) > 1e-9:
        raise ValueError(
            f"SR_ext/DS = {step:.4f} is not an integer; cannot subsample ext_time."
        )
    ext_time_rel_ds = ext_time_rel[:: int(round(step))]

    fext = PchipInterpolator(ext_time_rel, ext_data)(ext_time_rel_ds)
    fresp = PchipInterpolator(resp_time_rel, resp_data)(ext_time_rel_ds)
    fcard = PchipInterpolator(card_time_rel, card_data)(ext_time_rel_ds)

    return fext, fcard, fresp


def main():
    parser = argparse.ArgumentParser(
        description="Resample PhysIO extractor files to a common 50 Hz time base."
    )
    parser.add_argument("-ext", required=True, help="EXT (trigger) file")
    parser.add_argument("-card", required=True, help="PULS (cardiac) file")
    parser.add_argument("-resp", required=True, help="RESP (respiration) file")
    parser.add_argument("-TR", required=True, type=float, help="TR in seconds")
    parser.add_argument("-dir", default=None, help="optional output directory")
    parser.add_argument("-out", default=None, help="optional output text file")
    args = parser.parse_args()

    fext, fcard, fresp = read_physioExtracted(args.ext, args.resp, args.card, args.TR)
    
    if getattr(args, "dir", None):
        odir = Path(args.dir)
        odir.mkdir(parents=True, exist_ok=True)
    else: 
        odir = Path(".")

    if args.out:
        for suffix, signal in (("ext", fext), ("card", fcard), ("resp", fresp)):
            fname = f"{odir}/{args.out}_{suffix}.txt"
            np.savetxt(fname, signal, fmt="%d")
            print(f"Saved {fname}")


if __name__ == "__main__":
    main()