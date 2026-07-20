"""
Transfer a small Pace test slice from Production (idh) -> UAT (idhuat).

Scope (default):
  - 3 employees by External_Id__c (already exist in UAT)
  - Employee_Time_Card__c Jan-Jun 2026 + Day Entries
  - Up to AUTR_LIMIT AssignedUserTargetRevenue__c for May 2026 (one user)
    + related Account + Assigned_User__c

Uses sf.cmd data query / bulk upsert. Does NOT copy Users (matched by External_Id__c).
"""
from __future__ import annotations

import csv
import json
import subprocess
import sys
from pathlib import Path

SF = "sf.cmd"
SRC = "idh"
DST = "idhuat"
ROOT = Path(__file__).resolve().parent
OUT = ROOT / "out"
OUT.mkdir(parents=True, exist_ok=True)

# Top May performers already verified present in UAT
EXTERNAL_IDS = ["37003", "43459", "47554"]
MONTHS = ["2026-01-01", "2026-02-01", "2026-03-01", "2026-04-01", "2026-05-01", "2026-06-01"]
AUTR_USER_EXT = "37003"
AUTR_YEAR = 2026
AUTR_MONTH = 5
AUTR_LIMIT = 150


def run_sf(args: list[str], check: bool = True) -> subprocess.CompletedProcess:
    cmd = [SF, *args]
    print(">", " ".join(cmd[:12]), ("..." if len(cmd) > 12 else ""))
    p = subprocess.run(cmd, capture_output=True, text=True, shell=False)
    if check and p.returncode != 0:
        print(p.stdout)
        print(p.stderr)
        raise RuntimeError(f"sf failed ({p.returncode}): {args[:8]}")
    return p


def sf_json(args: list[str]) -> dict:
    p = run_sf([*args, "--json"], check=False)
    try:
        data = json.loads(p.stdout or "{}")
    except json.JSONDecodeError:
        print(p.stdout)
        print(p.stderr)
        raise
    if data.get("status") not in (0, None) and "result" not in data:
        raise RuntimeError(data.get("message") or data)
    return data


def query_all(org: str, soql: str) -> list[dict]:
    """Query with automatic bulk for large results."""
    data = sf_json(["data", "query", "--target-org", org, "-q", soql, "--result-format", "json"])
    result = data.get("result") or {}
    records = result.get("records") or []
    # strip attributes
    clean = []
    for r in records:
        r = dict(r)
        r.pop("attributes", None)
        clean.append(r)
    return clean


def describe_createable(org: str, sobject: str) -> list[str]:
    desc = sf_json(["sobject", "describe", "--target-org", org, "--sobject", sobject])
    return [f["name"] for f in desc["result"]["fields"] if f.get("createable")]


def user_map(org: str, external_ids: list[str]) -> dict[str, str]:
    ids = ",".join(f"'{x}'" for x in external_ids)
    rows = query_all(
        org,
        f"SELECT Id, External_Id__c FROM User WHERE External_Id__c IN ({ids})",
    )
    m = {r["External_Id__c"]: r["Id"] for r in rows if r.get("External_Id__c")}
    missing = set(external_ids) - set(m)
    if missing:
        raise RuntimeError(f"Users missing in {org}: {sorted(missing)}")
    return m


def flatten_lookup(row: dict, path: str) -> str | None:
    cur = row
    for part in path.split("."):
        if not isinstance(cur, dict):
            return None
        cur = cur.get(part)
    return cur


def write_csv(path: Path, rows: list[dict], fieldnames: list[str]) -> None:
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fieldnames, extrasaction="ignore")
        w.writeheader()
        for r in rows:
            w.writerow({k: ("" if r.get(k) is None else r.get(k)) for k in fieldnames})
    print(f"Wrote {len(rows)} rows -> {path}")


def bulk_upsert(org: str, sobject: str, external_id: str, csv_path: Path) -> None:
    # sf data upsert bulk --sobject X --external-id Y --file f --wait 30
    p = run_sf(
        [
            "data",
            "upsert",
            "bulk",
            "--target-org",
            org,
            "--sobject",
            sobject,
            "--external-id",
            external_id,
            "--file",
            str(csv_path),
            "--wait",
            "60",
            "--json",
        ],
        check=False,
    )
    print(p.stdout[-2000:] if p.stdout else "")
    print(p.stderr[-1000:] if p.stderr else "")
    data = json.loads(p.stdout or "{}") if p.stdout else {}
    if p.returncode != 0 and data.get("status") != 0:
        raise RuntimeError(f"Bulk upsert failed for {sobject}")


def bulk_insert(org: str, sobject: str, csv_path: Path) -> None:
    p = run_sf(
        [
            "data",
            "import",
            "bulk",
            "--target-org",
            org,
            "--sobject",
            sobject,
            "--file",
            str(csv_path),
            "--wait",
            "60",
            "--json",
        ],
        check=False,
    )
    print(p.stdout[-2000:] if p.stdout else "")
    print(p.stderr[-1000:] if p.stderr else "")
    if p.returncode != 0:
        data = json.loads(p.stdout or "{}") if p.stdout else {}
        raise RuntimeError(f"Bulk insert failed for {sobject}: {data.get('message')}")


def transfer_etcs(src_users: dict[str, str], dst_users: dict[str, str]) -> dict[str, str]:
    """Returns map Unique_Identifier -> UAT ETC Id after upsert."""
    createable = set(describe_createable(SRC, "Employee_Time_Card__c"))
    # Always need these
    wanted = [
        "Employee__c",
        "Unique_Identifier__c",
        "Time_Card_Month_Start_Date__c",
        "Time_Card_Month_End_Date__c",
        "Salary_This_Month__c",
        "Target_Daily_Visits__c",
        "Walk_in_Revenue__c",
        "Walk_in_Revenue_Target__c",
        "Walk_in_Revenue_Ach__c",
        "Walk_in_Visits__c",
        "Walk_in_Visits_Target__c",
        "Walk_in_Visits_Ach__c",
        "Walk_In_Score__c",
        "Corporate_Score__c",
        "Walk_In_Score_Commission__c",
        "Corporate_Score_Commission__c",
        "Uncapped_Final_Commission__c",
        "Final_Commission__c",
        "Total_Walk_in_Commission__c",
        "Total_Corporate_Commission__c",
    ]
    brands = ["Al_Mokhtabar", "Al_Borg", "Al_Borg_Scan"]
    channels = [
        ("Walk_in_Revenue", True),
        ("Walk_in_Visits", True),
        ("Corp_Revenue", True),
        ("Corp_Visits", True),
    ]
    for b in brands:
        for ch, _ in channels:
            for suffix in ("__c", "_Target__c", "_Ach__c"):
                # field patterns differ slightly for walk-in vs corp
                if ch.startswith("Walk_in"):
                    name = f"{b}_{ch}{suffix}" if suffix != "__c" else f"{b}_{ch}__c"
                else:
                    name = f"{b}_{ch}{suffix}" if suffix != "__c" else f"{b}_{ch}__c"
                wanted.append(name)

    fields = [f for f in wanted if f in createable or f in ("Employee__c", "Unique_Identifier__c")]
    # Query with relationships for mapping
    select_fields = ", ".join(
        sorted(
            set(
                [
                    "Id",
                    "Employee__c",
                    "Employee__r.External_Id__c",
                    "Time_Card_Month_Start_Date__c",
                    "Time_Card_Month_End_Date__c",
                ]
                + [f for f in fields if f not in ("Employee__c", "Unique_Identifier__c")]
            )
        )
    )
    ext_in = ",".join(f"'{x}'" for x in EXTERNAL_IDS)
    month_in = ",".join(f"{m}" for m in MONTHS)  # date literals
    # SOQL date list
    month_or = " OR ".join(f"Time_Card_Month_Start_Date__c = {m}" for m in MONTHS)
    soql = (
        f"SELECT {select_fields} FROM Employee_Time_Card__c "
        f"WHERE Employee__r.External_Id__c IN ({ext_in}) AND ({month_or})"
    )
    rows = query_all(SRC, soql)
    print(f"Fetched {len(rows)} ETCs from prod")

    out_rows = []
    src_id_to_key = {}
    for r in rows:
        ext = flatten_lookup(r, "Employee__r.External_Id__c")
        month = r["Time_Card_Month_Start_Date__c"]
        key = f"MTDYTD_{ext}_{month}"
        src_id_to_key[r["Id"]] = key
        nr = {f: r.get(f) for f in fields if f in r or f in ("Employee__c", "Unique_Identifier__c")}
        nr["Employee__c"] = dst_users[ext]
        nr["Unique_Identifier__c"] = key
        # pull createable scalars present on record
        for f in fields:
            if f in ("Employee__c", "Unique_Identifier__c"):
                continue
            if f in r:
                nr[f] = r[f]
        out_rows.append(nr)

    csv_path = OUT / "etc_upsert.csv"
    write_csv(csv_path, out_rows, fields)
    bulk_upsert(DST, "Employee_Time_Card__c", "Unique_Identifier__c", csv_path)

    # Re-query UAT for Id map
    keys = ",".join(f"'{k}'" for k in src_id_to_key.values())
    uat = query_all(
        DST,
        f"SELECT Id, Unique_Identifier__c FROM Employee_Time_Card__c WHERE Unique_Identifier__c IN ({keys})",
    )
    key_to_uat = {r["Unique_Identifier__c"]: r["Id"] for r in uat}
    src_to_uat = {sid: key_to_uat[k] for sid, k in src_id_to_key.items() if k in key_to_uat}
    print(f"Mapped {len(src_to_uat)}/{len(src_id_to_key)} ETCs to UAT")
    (OUT / "etc_id_map.json").write_text(json.dumps(src_to_uat, indent=2), encoding="utf-8")
    return src_to_uat


def transfer_day_entries(etc_map: dict[str, str]) -> None:
    if not etc_map:
        print("No ETCs to attach day entries")
        return
    createable = set(describe_createable(SRC, "Employee_Time_Card_Day_Entry__c"))
    wanted = [
        "Employee_Time_Card__c",
        "Date__c",
        "Day_Definition__c",
        "Calendar_Working_Days__c",
        "Planned_AM_Visits__c",
        "Planned_PM_Visits__c",
        "Planned_Coaching_Visits__c",
        "Unplanned_AM_Visits__c",
        "Unplanned_PM_Visits__c",
        "Unplanned_Coaching_Visits__c",
        "Target_Daily_Visits__c",
        "Planned_Daily_Visits__c",
        "Total_Visits__c",
        "Days_with_Activities__c",
        "Time_off_Days__c",
        "TOT_Days__c",
        "TOT_Days_Excluding_Weekends__c",
    ]
    fields = [f for f in wanted if f in createable or f == "Employee_Time_Card__c"]
    # chunk parent ids for SOQL IN
    src_ids = list(etc_map.keys())
    rows = []
    chunk = 100
    for i in range(0, len(src_ids), chunk):
        part = src_ids[i : i + chunk]
        id_in = ",".join(f"'{x}'" for x in part)
        select = ", ".join(["Id"] + [f for f in fields if f != "Employee_Time_Card__c"] + ["Employee_Time_Card__c"])
        soql = f"SELECT {select} FROM Employee_Time_Card_Day_Entry__c WHERE Employee_Time_Card__c IN ({id_in})"
        rows.extend(query_all(SRC, soql))
    print(f"Fetched {len(rows)} day entries")

    # Delete existing day entries on UAT targets to avoid dupes (ponytail: wipe then insert)
    uat_etc_ids = list(set(etc_map.values()))
    for i in range(0, len(uat_etc_ids), 50):
        part = uat_etc_ids[i : i + 50]
        id_in = ",".join(f"'{x}'" for x in part)
        existing = query_all(
            DST,
            f"SELECT Id FROM Employee_Time_Card_Day_Entry__c WHERE Employee_Time_Card__c IN ({id_in})",
        )
        if existing:
            ids_file = OUT / f"day_delete_{i}.csv"
            write_csv(ids_file, existing, ["Id"])
            run_sf(
                [
                    "data",
                    "delete",
                    "bulk",
                    "--target-org",
                    DST,
                    "--sobject",
                    "Employee_Time_Card_Day_Entry__c",
                    "--file",
                    str(ids_file),
                    "--wait",
                    "30",
                ],
                check=False,
            )

    out_rows = []
    for r in rows:
        src_parent = r.get("Employee_Time_Card__c")
        if src_parent not in etc_map:
            continue
        nr = {f: r.get(f) for f in fields}
        nr["Employee_Time_Card__c"] = etc_map[src_parent]
        out_rows.append(nr)
    csv_path = OUT / "day_entries_insert.csv"
    write_csv(csv_path, out_rows, fields)
    if out_rows:
        bulk_insert(DST, "Employee_Time_Card_Day_Entry__c", csv_path)


def transfer_autr_sample(dst_users: dict[str, str]) -> None:
    """Accounts + Assigned_User + capped AUTR for one user / one month."""
    # Assigned users with account external ids
    soql = (
        "SELECT Id, TF_uniqueKey__c, User__c, Account__c, Status__c, Type__c, Company__c, "
        "User__r.External_Id__c, Account__r.External_Id__c, Account__r.Name "
        f"FROM Assigned_User__c WHERE User__r.External_Id__c = '{AUTR_USER_EXT}' "
        f"AND Id IN (SELECT Assigned_User__c FROM AssignedUserTargetRevenue__c "
        f"WHERE Year__c = {AUTR_YEAR} AND Month__c = {AUTR_MONTH} AND Type__c = 'Month') "
        f"LIMIT {AUTR_LIMIT}"
    )
    aus = query_all(SRC, soql)
    print(f"Fetched {len(aus)} Assigned_User rows for AUTR sample")
    if not aus:
        return

    # Upsert Accounts by External_Id__c (minimal fields)
    accounts = []
    for au in aus:
        ext = flatten_lookup(au, "Account__r.External_Id__c")
        name = flatten_lookup(au, "Account__r.Name") or ext or "Transferred Account"
        if not ext:
            continue
        accounts.append({"External_Id__c": ext, "Name": name})
    # dedupe
    seen = {}
    for a in accounts:
        seen[a["External_Id__c"]] = a
    accounts = list(seen.values())
    acc_csv = OUT / "accounts_upsert.csv"
    write_csv(acc_csv, accounts, ["External_Id__c", "Name"])
    bulk_upsert(DST, "Account", "External_Id__c", acc_csv)

    # Map account external -> UAT Id
    ext_in = ",".join(f"'{a['External_Id__c']}'" for a in accounts)
    uat_acc = query_all(DST, f"SELECT Id, External_Id__c FROM Account WHERE External_Id__c IN ({ext_in})")
    acc_map = {r["External_Id__c"]: r["Id"] for r in uat_acc}

    # Upsert Assigned_User
    au_rows = []
    for au in aus:
        uext = flatten_lookup(au, "User__r.External_Id__c")
        aext = flatten_lookup(au, "Account__r.External_Id__c")
        if not uext or aext not in acc_map:
            continue
        key = au.get("TF_uniqueKey__c") or f"MTDYTD_{uext}_{aext}"
        au_rows.append(
            {
                "TF_uniqueKey__c": key,
                "User__c": dst_users[uext],
                "Account__c": acc_map[aext],
                "Status__c": au.get("Status__c") or "Active",
                "Type__c": au.get("Type__c"),
                "Company__c": au.get("Company__c"),
            }
        )
    au_csv = OUT / "assigned_user_upsert.csv"
    write_csv(au_csv, au_rows, ["TF_uniqueKey__c", "User__c", "Account__c", "Status__c", "Type__c", "Company__c"])
    bulk_upsert(DST, "Assigned_User__c", "TF_uniqueKey__c", au_csv)

    # Map TF_uniqueKey -> UAT Assigned_User Id
    keys = ",".join(f"'{r['TF_uniqueKey__c']}'" for r in au_rows)
    uat_au = query_all(
        DST,
        f"SELECT Id, TF_uniqueKey__c FROM Assigned_User__c WHERE TF_uniqueKey__c IN ({keys})",
    )
    au_key_map = {r["TF_uniqueKey__c"]: r["Id"] for r in uat_au}
    src_au_to_key = {}
    for au in aus:
        uext = flatten_lookup(au, "User__r.External_Id__c")
        aext = flatten_lookup(au, "Account__r.External_Id__c")
        key = au.get("TF_uniqueKey__c") or f"MTDYTD_{uext}_{aext}"
        src_au_to_key[au["Id"]] = key

    # Fetch AUTRs for those Assigned_User Ids
    src_au_ids = list(src_au_to_key.keys())
    autr_rows_src = []
    for i in range(0, len(src_au_ids), 50):
        part = src_au_ids[i : i + 50]
        id_in = ",".join(f"'{x}'" for x in part)
        soql = (
            "SELECT Id, Assigned_User__c, Year__c, Month__c, Type__c, "
            "AlMokhtabarWalkInRevenue__c, AlMokhtabarWalkInRevenueTarget__c, "
            "AlMokhtabarWalkInVisits__c, AlMokhtabarWalkInVisitsTarget__c, "
            "AlMokhtabarWalkInTests__c, "
            "AlBorgWalkInRevenue__c, AlBorgWalkInRevenueTarget__c, "
            "AlBorgWalkInVisits__c, AlBorgWalkInVisitsTarget__c, "
            "AlBorgWalkInTests__c, "
            "AlBorgScanWalkInRevenue__c, AlBorgScanWalkInRevenueTarget__c, "
            "AlBorgScanWalkInVisits__c, AlBorgScanWalkInVisitsTarget__c, "
            "AlBorgScanWalkInTests__c, "
            "Walkin_Revenue__c, WalkinTarget__c, NumberofVisits__c "
            "FROM AssignedUserTargetRevenue__c "
            f"WHERE Assigned_User__c IN ({id_in}) AND Year__c = {AUTR_YEAR} "
            f"AND Month__c = {AUTR_MONTH} AND Type__c = 'Month'"
        )
        autr_rows_src.extend(query_all(SRC, soql))
    print(f"Fetched {len(autr_rows_src)} AUTR rows")

    # No reliable external id on AUTR — delete existing for these AU + month then insert
    uat_au_ids = list(au_key_map.values())
    for i in range(0, len(uat_au_ids), 50):
        part = uat_au_ids[i : i + 50]
        id_in = ",".join(f"'{x}'" for x in part)
        existing = query_all(
            DST,
            "SELECT Id FROM AssignedUserTargetRevenue__c "
            f"WHERE Assigned_User__c IN ({id_in}) AND Year__c = {AUTR_YEAR} "
            f"AND Month__c = {AUTR_MONTH} AND Type__c = 'Month'",
        )
        if existing:
            del_csv = OUT / f"autr_delete_{i}.csv"
            write_csv(del_csv, existing, ["Id"])
            run_sf(
                [
                    "data",
                    "delete",
                    "bulk",
                    "--target-org",
                    DST,
                    "--sobject",
                    "AssignedUserTargetRevenue__c",
                    "--file",
                    str(del_csv),
                    "--wait",
                    "30",
                ],
                check=False,
            )

    autr_fields = [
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
    createable = set(describe_createable(SRC, "AssignedUserTargetRevenue__c"))
    autr_fields = [f for f in autr_fields if f in createable or f == "Assigned_User__c"]

    out = []
    for r in autr_rows_src:
        key = src_au_to_key.get(r["Assigned_User__c"])
        if not key or key not in au_key_map:
            continue
        nr = {f: r.get(f) for f in autr_fields}
        nr["Assigned_User__c"] = au_key_map[key]
        out.append(nr)
    autr_csv = OUT / "autr_insert.csv"
    write_csv(autr_csv, out, autr_fields)
    if out:
        bulk_insert(DST, "AssignedUserTargetRevenue__c", autr_csv)


def main() -> int:
    print("Mapping users…")
    src_users = user_map(SRC, EXTERNAL_IDS)
    dst_users = user_map(DST, EXTERNAL_IDS)
    print("SRC", src_users)
    print("DST", dst_users)

    print("\n=== ETCs ===")
    etc_map = transfer_etcs(src_users, dst_users)

    print("\n=== Day Entries ===")
    transfer_day_entries(etc_map)

    print("\n=== AUTR sample ===")
    transfer_autr_sample(dst_users)

    print("\nDone. Test in UAT as users with External_Id:", ", ".join(EXTERNAL_IDS))
    return 0


if __name__ == "__main__":
    sys.exit(main())
