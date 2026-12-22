#!/usr/bin/env python3
"""Atomically exchange two existing paths on macOS with renameatx_np(RENAME_SWAP)."""

from __future__ import annotations

import ctypes
import errno
import os
import sys


def main() -> int:
    if sys.platform != "darwin" or len(sys.argv) != 3:
        raise SystemExit("usage: atomic-swap.py <existing-path-a> <existing-path-b>")
    left, right = (os.path.abspath(value) for value in sys.argv[1:])
    if not os.path.isdir(left) or not os.path.isdir(right):
        raise SystemExit("atomic swap requires two existing directories")
    libc = ctypes.CDLL(None, use_errno=True)
    renameatx_np = getattr(libc, "renameatx_np", None)
    if renameatx_np is None:
        raise SystemExit("renameatx_np is unavailable")
    renameatx_np.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    renameatx_np.restype = ctypes.c_int
    result = renameatx_np(-2, os.fsencode(left), -2, os.fsencode(right), 0x00000002)
    if result != 0:
        error = ctypes.get_errno()
        raise SystemExit(f"atomic swap failed: {os.strerror(error) or errno.errorcode.get(error, error)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
