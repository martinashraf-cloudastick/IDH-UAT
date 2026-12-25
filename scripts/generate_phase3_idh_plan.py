#!/usr/bin/env python3
"""Generate IDH Phase 3 plan — 2 devs, consolidated stories, lean person-day estimates."""

from collections import defaultdict

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill, Border, Side
from openpyxl.utils import get_column_letter

OUTPUT = "/Users/Maheen/Desktop/Projects/cld/docs/IDH_Phase3_Plan.xlsx"
LEGACY_OUTPUT = "/Users/Maheen/Desktop/Projects/cld/docs/IDH_Sprint3_Phase3_Backlog.xlsx"

TEAM_DEVELOPERS = 2
SPRINT_WORKING_DAYS = 10
SPRINT_NET_CAPACITY = 12  # focused delivery days per dev per sprint (2 devs ⇒ ~24 person-days/sprint max)
SPRINT_WEEKS = 2

# req, pri, epic, id, title, user_story, ac, tech, deps, sp, dev, qa, total, sprint, milestone, assignee, notes
# Estimates = person-days (build + dev test). QA = business demo / spot UAT only.
stories = [
    (1, 1, "AU-for Visits Permission Framework", "IDH-P3-001",
     "AU-for Visits — permissions for accounts & visits",
     "As admin, visit permissions use AU-for Visits instead of legacy AU.",
     "Swap object in sharing/AssignedUser* paths; account + visit visibility; smoke tests.",
     "AssignedUser* / sharing", "AU-for Visits in org", 5, 2, 0.5, 2.5, "P3-S1", "M1", "Dev A", ""),
    (1, 1, "AU-for Visits Permission Framework", "IDH-P3-002",
     "AU-for Visits — nightly sync & deploy",
     "As ops, relationships refresh nightly and cutover completes in UAT.",
     "Schedulable batch; backfill if needed; deploy checklist.",
     "Batch Apex", "IDH-P3-001", 3, 1, 0.5, 1.5, "P3-S1", "M1", "Dev B", ""),
    (2, 2, "User Hierarchy Permission Engine", "IDH-P3-003",
     "Hierarchy permissions (AM / PM / Manager + Full-Time + activities)",
     "As manager, I see subordinates' accounts, visits, and activities per hierarchy rules.",
     "Extend AssignedUserHelperclass; Full_Time__c; activity sharing in same change set.",
     "AssignedUserHelperclass", "IDH-P3-002", 5, 2, 0.5, 2.5, "P3-S1", "M2", "Dev A", "After AU-for Visits cutover."),
    (3, 3, "Sales Director Access by Account Category", "IDH-P3-004",
     "Sales Director access by account category",
     "As Sales Director, I see accounts for my mapped categories; admins maintain mapping.",
     "Metadata mapping for 3 directors + sharing/access rules.",
     "Metadata + Sharing", "Business mapping", 3, 1.5, 0.5, 2, "P3-S1", "M3", "Dev B", "Parallel with hierarchy on Dev A."),
    (4, 4, "Geofencing Exception Approval", "IDH-P3-005",
     "Geofence bypass approval workflow (end-to-end)",
     "As AM, bypass goes AM → HCR → Commercial Planning; account coords update on approval.",
     "Single flow/approval; notifications; update shipping lat/long.",
     "Flow", "Approver queues", 5, 2, 0.5, 2.5, "P3-S2", "M4", "Dev A", ""),
    (5, 5, "PACE Page Enhancements", "IDH-P3-006",
     "PACE — scope, segments, Achieved / Not Achieved",
     "As user, correct accounts for selected user; segment-based Walk-In/Corporate; no Total button; Achieved groups.",
     "employeePace* LWCs; hierarchy fix; conditional cards/columns.",
     "LWC", "EmployeePaceHierarchyService", 5, 2, 0.5, 2.5, "P3-S2", "M5", "Dev B", "Parallel with Req 4."),
    (5, 5, "PACE Page Enhancements", "IDH-P3-007",
     "PACE — sort, graph filters, Revenue/test & MAGO %",
     "As user, sort all columns (default Revenue Ach. % asc); graph filters; two new columns.",
     "Sort + filters on graph only; formulas per business spec.",
     "LWC + Apex", "IDH-P3-006", 3, 1.5, 0.5, 2, "P3-S2", "M5", "Dev B", ""),
    (6, 6, "Corporate Accounts Approval Cycle", "IDH-P3-008",
     "Corporate approval prod fix + LMS check",
     "As commercial user, corporate approval and LMS hook work in prod.",
     "Fix routing/notifications/audit; LMS UAT pass.",
     "Flow + LMS", "Prod access", 5, 2, 0.5, 2.5, "P3-S2", "M6", "Dev A", "After geofence flow if shared approvers."),
    (7, 7, "Weekly MTD Performance Reporting", "IDH-P3-009",
     "Weekly Sunday MTD under-target email",
     "As leader, Sunday email lists accounts below MTD with KPI columns.",
     "Schedulable + query + HTML email + recipients.",
     "Batch + Email", "MTD fields", 3, 1.5, 0.5, 2, "P3-S3", "M7", "Dev A", ""),
    (8, 8, "Daily VIP Revenue SMS Alert", "IDH-P3-010",
     "Daily VIP zero-revenue SMS",
     "As TM/AM, SMS for top 10 VIPs (prior month revenue, zero MTD) from week 2 of month.",
     "Batch selection + SMS template/callout.",
     "Batch + SMS", "SMS creds", 3, 1.5, 0.5, 2, "P3-S3", "M7", "Dev B", ""),
    (9, 9, "Revenue Allocation & Commission (New BUs)", "IDH-P3-011",
     "New BU revenue allocation & commission",
     "As finance, new BUs flow through allocation and commission like existing BUs.",
     "Extend allocation + CommissionSchemeLookup; mapping from finance list.",
     "Allocation + Commission", "BU list", 8, 3, 0.5, 3.5, "P3-S3", "M8", "Dev A", ""),
    (9, 9, "Revenue Allocation & Commission (New BUs)", "IDH-P3-012",
     "New BU sample reconciliation",
     "As finance, sample month reconciles source vs allocated/commission.",
     "Reconcile spreadsheet + fix deltas.",
     "Test", "IDH-P3-011", 2, 0.5, 0.5, 1, "P3-S3", "M8", "Both", ""),
    (10, 10, "Automated Account Classification", "IDH-P3-013",
     "Quarterly account class automation",
     "As commercial planning, configure criteria for next quarter; batch upgrades/downgrades.",
     "Metadata criteria + quarterly schedulable batch + summary.",
     "Metadata + Batch", "Class rules", 5, 2, 0.5, 2.5, "P3-S3", "M9", "Dev B", "Parallel with BU work on Dev A."),
]

PHASE_SPRINTS = [
    (
        "P3-S1",
        "Sprint 1 — Security & access (Req 1–3)",
        "1, 2, 3",
        "M1 AU-for Visits | M2 Hierarchy | M3 Sales Director",
        "~8.5 person-days",
    ),
    (
        "P3-S2",
        "Sprint 2 — Field & commercial UX (Req 4–6)",
        "4, 5, 6",
        "M4 Geofence | M5 PACE | M6 Corporate/LMS",
        "~9.5 person-days",
    ),
    (
        "P3-S3",
        "Sprint 3 — Reporting & finance (Req 7–10)",
        "7, 8, 9, 10",
        "M7 MTD/VIP | M8 New BUs | M9 Classification",
        "~11 person-days",
    ),
]

HEADERS_STORIES = [
    "Req #", "Priority", "Epic", "Story ID", "Story Title", "User Story", "Acceptance Criteria",
    "Technical Area", "Dependencies", "Story Points", "Dev (days)", "QA (days)", "Total (days)",
    "Phase Sprint", "Milestone", "Assignee (2 devs)", "Notes / Risks",
]

REQ_SUMMARIES = {
    1: "Replace AU with AU-for Visits + nightly sync",
    2: "User hierarchy permission engine",
    3: "Sales Director access by account category",
    4: "Geofencing exception approval workflow",
    5: "PACE page enhancements",
    6: "Corporate accounts approval cycle",
    7: "Weekly MTD performance reporting",
    8: "Daily VIP revenue SMS alert",
    9: "New BUs — allocation & commission",
    10: "Automated account classification",
}


def req_roadmap_rows():
    pri = {s[0]: s[1] for s in stories}
    by_req = defaultdict(list)
    for s in stories:
        by_req[s[0]].append(s)
    rows = []
    for req in sorted(by_req.keys()):
        grp = by_req[req]
        sprints = sorted({x[13] for x in grp}, key=lambda x: int(x.split("-S")[1]))
        sprint_label = sprints[0] if len(sprints) == 1 else f"{sprints[0]} – {sprints[-1]}"
        milestones = ", ".join(sorted({x[14] for x in grp}))
        days = round(sum(x[12] for x in grp), 1)
        rows.append((req, pri[req], REQ_SUMMARIES[req], sprint_label, milestones, len(grp), days))
    return rows


def style_header(ws, row=1):
    fill = PatternFill("solid", fgColor="1F4E79")
    font = Font(bold=True, color="FFFFFF", size=11)
    thin = Side(style="thin", color="CCCCCC")
    border = Border(left=thin, right=thin, top=thin, bottom=thin)
    for col in range(1, ws.max_column + 1):
        cell = ws.cell(row=row, column=col)
        cell.fill = fill
        cell.font = font
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        cell.border = border


def autosize(ws, max_width=55):
    for col in range(1, ws.max_column + 1):
        letter = get_column_letter(col)
        max_len = 10
        for row in range(1, min(ws.max_row + 1, 200)):
            val = ws.cell(row=row, column=col).value
            if val:
                max_len = max(max_len, min(len(str(val)), max_width))
        ws.column_dimensions[letter].width = max_len + 2


def main():
    wb = Workbook()
    total_days = round(sum(s[12] for s in stories), 1)
    num_sprints = len(PHASE_SPRINTS)
    calendar_weeks = num_sprints * SPRINT_WEEKS
    # With 2 devs in parallel, elapsed build time ≈ total person-days / 2 (rough)
    elapsed_dev_weeks = round(total_days / TEAM_DEVELOPERS / 5, 1)

    by_sprint = defaultdict(list)
    for s in stories:
        by_sprint[s[13]].append(s)

    ws0 = wb.active
    ws0.title = "Phase Overview"
    ws0.append(["IDH — Phase 3 Plan (consolidated stories, lean estimates)"])
    ws0.append([])
    ws0.append(["Team", f"{TEAM_DEVELOPERS} Salesforce developers"])
    ws0.append(["Stories", f"{len(stories)} (one or two per requirement — not 30 micro-stories)"])
    ws0.append(["Total estimate", f"{total_days} person-days (dev + light UAT)"])
    ws0.append(["Per requirement (avg)", f"{round(total_days / 10, 1)} person-days"])
    ws0.append(["Phase 3 delivery", f"{num_sprints} sprints × {SPRINT_WEEKS} weeks = ~{calendar_weeks} weeks total"])
    ws0.append(["Rough build elapsed", f"~{elapsed_dev_weeks} weeks of pure dev time with 2 devs in parallel (excl. wait on business/LMS/SMS)"])
    ws0.append(["Capacity guide", f"~{SPRINT_NET_CAPACITY} focused days/dev/sprint ⇒ up to ~{SPRINT_NET_CAPACITY * TEAM_DEVELOPERS} person-days/sprint"])
    ws0.append([])
    ws0.append(["Milestones", "Phase sprint"])
    for m in [
        ("M1", "AU-for Visits", "P3-S1"),
        ("M2", "Hierarchy permissions", "P3-S1"),
        ("M3", "Sales Director access", "P3-S1"),
        ("M4", "Geofence approval", "P3-S2"),
        ("M5", "PACE", "P3-S2"),
        ("M6", "Corporate + LMS", "P3-S2"),
        ("M7", "MTD + VIP SMS", "P3-S3"),
        ("M8", "New BU finance", "P3-S3"),
        ("M9", "Account classification", "P3-S3"),
    ]:
        ws0.append(list(m))
    ws0["A1"].font = Font(bold=True, size=14)
    style_header(ws0, row=10)

    ws1 = wb.create_sheet("Requirements Roadmap")
    ws1.append(["Req #", "Priority", "Requirement", "Phase sprint(s)", "Milestone(s)", "# Stories", "Est. days"])
    for row in req_roadmap_rows():
        ws1.append(list(row))
    style_header(ws1)
    autosize(ws1)

    ws_sprints = wb.create_sheet("Phase Sprints")
    ws_sprints.append(["Phase Sprint", "Theme", "Req #", "Milestones / deliverables", "Planned load"])
    for row in PHASE_SPRINTS:
        ws_sprints.append(list(row))
    ws_sprints.append([])
    ws_sprints.append(["Phase Sprint", "# Stories", "Person-days (sum)", "Max capacity", "Req #"])
    for sp, theme, reqs, ms, _load in PHASE_SPRINTS:
        grp = by_sprint[sp]
        days = round(sum(x[12] for x in grp), 1)
        cap = SPRINT_NET_CAPACITY * TEAM_DEVELOPERS
        ws_sprints.append([sp, len(grp), days, cap, ", ".join(str(sorted({x[0] for x in grp})))])
    style_header(ws_sprints)
    style_header(ws_sprints, row=ws_sprints.max_row - len(PHASE_SPRINTS))
    autosize(ws_sprints)

    ws = wb.create_sheet("User Stories")
    ws.append(HEADERS_STORIES)
    for s in stories:
        ws.append(list(s))
    style_header(ws)
    for row in range(2, ws.max_row + 1):
        for col in range(1, ws.max_column + 1):
            ws.cell(row=row, column=col).alignment = Alignment(vertical="top", wrap_text=True)
    ws.freeze_panes = "A2"
    autosize(ws)

    ws2 = wb.create_sheet("Capacity (2 Devs)")
    ws2.append(["Phase Sprint", "Dev A", "Dev B", "Both", "Total", f"Budget ({SPRINT_NET_CAPACITY * TEAM_DEVELOPERS})"])
    for sp in sorted(by_sprint.keys(), key=lambda x: int(x.split("-S")[1])):
        a = b = both = 0.0
        for s in by_sprint[sp]:
            assign, total = s[15], s[12]
            if assign == "Dev A":
                a += total
            elif assign == "Dev B":
                b += total
            else:
                both += total
        ws2.append([sp, round(a, 1), round(b, 1), round(both, 1), round(a + b + both, 1), SPRINT_NET_CAPACITY * TEAM_DEVELOPERS])
    ws2.append([])
    ws2.append(["Estimate philosophy", "Person-days count effort; two devs on different reqs ⇒ calendar < sum."])
    ws2.append(["Out of scope in estimate", "Dedicated QA sprint, data migration projects, net-new objects, change requests."])
    style_header(ws2)
    autosize(ws2)

    ws3 = wb.create_sheet("Assumptions")
    for line in [
        ["Assumptions"],
        ["Stories are bundled to requirement-level deliverables (PM view)."],
        ["Estimates assume extending existing IDH Apex/LWC/flows — not greenfield platforms."],
        ["Business provides mappings (categories, BUs, SMS, approvers) within 2 business days of sprint start."],
        ["Slippage drivers: prod unknowns (Req 6), finance reconciliation depth (Req 9), not story count."],
    ]:
        ws3.append(line)
    ws3["A1"].font = Font(bold=True, size=12)
    autosize(ws3)

    wb.save(OUTPUT)
    wb.save(LEGACY_OUTPUT)
    print(f"Wrote {OUTPUT} — {len(stories)} stories, {total_days} person-days, {num_sprints} sprints")


if __name__ == "__main__":
    main()
