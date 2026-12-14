#!/usr/bin/env python3
"""deploy.py - copy build/RANDIMG/ to the board over FTP (the Ultimate's FTP server must be on).

  python3 tools/deploy.py --host c64u [--password SECRET] [--board /Flash/U64BBS] [--dry-run]

Uploads every file of build/RANDIMG/ (and its IMAGES folder) to <board>/LOCAL/MODULES/PFILES/RANDIMG/ (made if it is not there), file by
file, so nothing else on the board is touched. Names are sent in upper case. Then restart the board or press F5
on its console. Without FTP, the same folder can be copied with the c64bridge MCP tool c64_deploy (see README)."""
import argparse, ftplib, os, sys

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="the unpacked RANDIMG folder of a release zip")
    ap.add_argument("--host", required=True)
    ap.add_argument("--user", default="anonymous")
    ap.add_argument("--password", default="")
    ap.add_argument("--board", default="/Flash/U64BBS", help="the board's folder on the device")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    if not os.path.isdir(SRC):
        sys.exit("run tools/build.py first")
    files = sorted(os.path.relpath(os.path.join(d, f), SRC).replace(os.sep, "/") for d, _, fs in os.walk(SRC) for f in fs)
    dest = a.board.rstrip("/") + "/LOCAL/MODULES/PFILES/RANDIMG"
    print("%d files -> %s:%s" % (len(files), a.host, dest))
    if a.dry_run:
        for f in files[:5]:
            print("  ", f.upper())
        print("   ...")
        return
    ftp = ftplib.FTP(a.host, timeout=30)
    ftp.login(a.user, a.password)
    def cd(path):                      # into a folder, made when it is not there
        p = ""
        for part in path.strip("/").split("/"):
            p += "/" + part
            try:
                ftp.cwd(p)
            except ftplib.error_perm:
                ftp.mkd(p)
                ftp.cwd(p)
    here = None
    for i, f in enumerate(files, 1):
        folder = dest + ("/" + f.rsplit("/", 1)[0].upper() if "/" in f else "")
        if folder != here:
            cd(folder)
            here = folder
        with open(os.path.join(SRC, f), "rb") as fh:
            ftp.storbinary("STOR " + f.rsplit("/", 1)[-1].upper(), fh)
        if i % 20 == 0:
            print("  %d/%d" % (i, len(files)))
    ftp.quit()
    print("done: restart the board (or F5 on its console)")


main()
