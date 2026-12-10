"""Compare the release image with fixable findings from the previous candidate."""
import json
from pathlib import Path
import sys
import zipfile

reports = Path(sys.argv[1])
with zipfile.ZipFile("docs/evidence/ek3/s11-security-reports.zip") as archive:
    previous = json.loads(archive.read("image-scan.json"))
current = json.loads((reports / "image-scan.json").read_text())


def package_findings(report):
    if not report.get("Metadata", {}).get("ImageID") or not report.get("Results"):
        raise ValueError("Incomplete image report")
    return {(v["PkgName"], v["VulnerabilityID"]): v
            for result in report["Results"] for v in result.get("Vulnerabilities", [])}


before = package_findings(previous)
after = package_findings(current)
targets = {key for key, finding in before.items() if finding.get("FixedVersion")}
unresolved = sorted(targets & after.keys())
high = sorted(key for key, finding in after.items() if finding["Severity"] in {"HIGH", "CRITICAL"})
summary = {
    "image_id": current["Metadata"]["ImageID"],
    "previous_fixable_count": len(targets),
    "previous_fixable_still_reported": unresolved,
    "high_or_critical_for_review": high,
    "remaining_package_findings": len(after),
}
(reports / "image-review.json").write_text(json.dumps(summary, indent=2) + "\n")
print(json.dumps(summary, indent=2))
if unresolved or high:
    sys.exit("Image requires further remediation or review.")
