import json, subprocess, sys

def sf_json(args):
    p = subprocess.run(["sf", *args, "--json"], capture_output=True, text=True)
    return json.loads(p.stdout)

desc = sf_json(["sobject", "describe", "--target-org", "idh", "--sobject", "Employee_Time_Card__c"])
fields = desc["result"]["fields"]
keys = ("Target", "Revenue", "Visit", "Score", "Salary", "Commission", "Employee", "Time_Card", "Unique", "Daily")
for f in sorted(fields, key=lambda x: x["name"]):
    n = f["name"]
    if any(k in n for k in keys) and (f["createable"] or f["updateable"]):
        print(f"{n}: create={f['createable']} update={f['updateable']} type={f['type']}")
