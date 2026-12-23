# Prints the lint steps of the project's own workflow as one shell script
import yaml

steps = yaml.safe_load(open(".github/workflows/loom-pr.yml"))["jobs"]["lint"]["steps"]
print("code=0")
for step in steps:
    if step.get("name") in ("Lints", "Localization accessors are up to date"):
        print("echo '::group::" + step["name"] + "'\n(\nset -e\n" + step["run"] + "\n) || code=1\necho '::endgroup::'")
print("exit $code")
