"""Transfer capped May 2026 AUTR sample for External_Id 37003 from idh -> idhuat."""
from __future__ import annotations

import csv
import json
import subprocess
from pathlib import Path

SF = "sf.cmd"
SRC, DST = "idh", "idhuat"
OUT = Path(__file__).resolve().parent / "out"
OUT.mkdir(exist_ok=True)
EXT = "37003"
LIMIT = 150


def run(args, check=True):
    print(">", " ".join(args[:10]), "...")
    p = subprocess.run([SF, *args], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if check and p.returncode != 0:
        print(p.stdout[-3000:])
        print(p.stderr[-2000:])
        raise RuntimeError(args[:6])
    return p


def q(org, soql):
    p = run(["data", "query", "--target-org", org, "-q", soql, "--json"], check=False)
    data = json.loads(p.stdout or "{}")
    if "result" not in data:
        raise RuntimeError(data.get("message") or data)
    rows = data["result"]["records"]
    for r in rows:
        r.pop("attributes", None)
    return rows


def write_csv(path, rows, fields):
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore")
        w.writeheader()
        for r in rows:
            w.writerow({k: ("" if r.get(k) is None else r.get(k)) for k in fields})
    print(f"Wrote {len(rows)} -> {path}")


def bulk_upsert(sobject, ext_id, path):
    run(
        [
            "data",
            "upsert",
            "bulk",
            "--target-org",
            DST,
            "--sobject",
            sobject,
            "--external-id",
            ext_id,
            "--file",
            str(path),
            "--wait",
            "60",
            "--json",
        ]
    )


def bulk_insert(sobject, path):
    run(
        [
            "data",
            "import",
            "bulk",
            "--target-org",
            DST,
            "--sobject",
            sobject,
            "--file",
            str(path),
            "--wait",
            "60",
            "--json",
        ]
    )


def bulk_delete(sobject, path):
    run(
        [
            "data",
            "delete",
            "bulk",
            "--target-org",
            DST,
            "--sobject",
            sobject,
            "--file",
            str(path),
            "--wait",
            "30",
            "--json",
        ],
        check=False,
    )


def main():
    uat_user = q(DST, f"SELECT Id FROM User WHERE External_Id__c = '{EXT}'")[0]["Id"]

    autrs = q(
        SRC,
        "SELECT Id, Assigned_User__c, Assigned_User__r.TF_uniqueKey__c, "
        "Assigned_User__r.Status__c, Assigned_User__r.Type__c, Assigned_User__r.Company__c, "
        "Assigned_User__r.Account__r.External_Id__c, Assigned_User__r.Account__r.Name, "
        "Year__c, Month__c, Type__c, "
        "AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInRevenueTarget__c, "
        "AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInVisitsTarget__c, AlMokhtabarWalkInTests__c, "
        "AlBorgWalkInRevenue__c, AlBorgWalkInRevenueTarget__c, "
        "AlBorgWalkInVisits__c, AlBorgWalkInVisitsTarget__c, AlBorgWalkInTests__c, "
        "AlBorgScanWalkInRevenue__c, AlBorgScanWalkInRevenueTarget__c, "
        "AlBorgScanWalkInVisits__c, AlBorgScanWalkInVisitsTarget__c, AlBorgScanWalkInTests__c, "
        "Walkin_Revenue__c, WalkinTarget__c, NumberofVisits__c "
        "FROM AssignedUserTargetRevenue__c "
        f"WHERE Year__c = 2026 AND Month__c = 5 AND Type__c = 'Month' "
        f"AND Assigned_User__r.User__r.External_Id__c = '{EXT}' "
        "ORDER BY AlMokhtabarWalkInRevenue__c DESC NULLS LAST "
        f"LIMIT {LIMIT}",
    )
    print(f"AUTRs: {len(autrs)}")
    if not autrs:
        return

    accounts = {}
    aus = {}
    for a in autrs:
        au = a.get("Assigned_User__r") or {}
        acc = au.get("Account__r") or {}
        aext = acc.get("External_Id__c")
        if not aext:
            continue
        accounts[aext] = {"External_Id__c": aext, "Name": acc.get("Name") or aext}
        key = au.get("TF_uniqueKey__c") or f"MTDYTD_{EXT}_{aext}"
        aus[a["Assigned_User__c"]] = {
            "TF_uniqueKey__c": key,
            "User__c": uat_user,
            "Account__c": aext,  # temp; remap after account upsert
            "Status__c": au.get("Status__c") or "Active",
            "Type__c": au.get("Type__c") or "",
            "Company__c": au.get("Company__c") or "",
            "_acc_ext": aext,
        }

    acc_csv = OUT / "accounts_upsert.csv"
    write_csv(acc_csv, list(accounts.values()), ["External_Id__c", "Name"])
    bulk_upsert("Account", "External_Id__c", acc_csv)

    ext_in = ",".join(f"'{x}'" for x in accounts)
    uat_acc = {r["External_Id__c"]: r["Id"] for r in q(DST, f"SELECT Id, External_Id__c FROM Account WHERE External_Id__c IN ({ext_in})")}

    au_rows = []
    for src_id, row in aus.items():
        aext = row.pop("_acc_ext")
        if aext not in uat_acc:
            continue
        row["Account__c"] = uat_acc[aext]
        au_rows.append(row)
        aus[src_id] = row

    au_csv = OUT / "assigned_user_upsert.csv"
    write_csv(au_csv, au_rows, ["TF_uniqueKey__c", "User__c", "Account__c", "Status__c", "Type__c", "Company__c"])
    bulk_upsert("Assigned_User__c", "TF_uniqueKey__c", au_csv)

    keys = ",".join(f"'{r['TF_uniqueKey__c']}'" for r in au_rows)
    uat_au = {r["TF_uniqueKey__c"]: r["Id"] for r in q(DST, f"SELECT Id, TF_uniqueKey__c FROM Assigned_User__c WHERE TF_uniqueKey__c IN ({keys})")}

    # wipe existing AUTRs for these AUs May 2026
    uat_au_ids = list(uat_au.values())
    for i in range(0, len(uat_au_ids), 50):
        part = uat_au_ids[i : i + 50]
        id_in = ",".join(f"'{x}'" for x in part)
        existing = q(
            DST,
            "SELECT Id FROM AssignedUserTargetRevenue__c "
            f"WHERE Assigned_User__c IN ({id_in}) AND Year__c=2026 AND Month__c=5 AND Type__c='Month'",
        )
        if existing:
            p = OUT / f"autr_del_{i}.csv"
            write_csv(p, existing, ["Id"])
            bulk_delete("AssignedUserTargetRevenue__c", p)

    fields = [
        "Assigned_User__c",
        "Year__c",
        "Month__c",
        "Type__c",
        "AlMokhtabarWalkInRevenue__c",
        "AlMokhtabarWalkInRevenueTarget__c",
        "AlMokhtabarWalkInVisits__c",
        "AlMokhtabarWalkInVisitsTarget__c",
        "AlMokhtabarWalkInTests__c",
        "AlBorgWalkInRevenue__c",
        "AlBorgWalkInRevenueTarget__c",
        "AlBorgWalkInVisits__c",
        "AlBorgWalkInVisitsTarget__c",
        "AlBorgWalkInTests__c",
        "AlBorgScanWalkInRevenue__c",
        "AlBorgScanWalkInRevenueTarget__c",
        "AlBorgScanWalkInVisits__c",
        "AlBorgScanWalkInVisitsTarget__c",
        "AlBorgScanWalkInTests__c",
        "Walkin_Revenue__c",
        "WalkinTarget__c",
        "NumberofVisits__c",
    ]
    out = []
    for a in autrs:
        src_au = a["Assigned_User__c"]
        meta = aus.get(src_au)
        if not meta:
            continue
        key = meta["TF_uniqueKey__c"]
        if key not in uat_au:
            continue
        row = {f: a.get(f) for f in fields}
        row["Assigned_User__c"] = uat_au[key]
        out.append(row)

    autr_csv = OUT / "autr_insert.csv"
    write_csv(autr_csv, out, fields)
    if out:
        bulk_insert("AssignedUserTargetRevenue__c", autr_csv)
    print(f"Done. Inserted {len(out)} AUTRs for user {EXT}")


if __name__ == "__main__":
    main()
