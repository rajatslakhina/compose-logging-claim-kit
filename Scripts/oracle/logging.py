#!/usr/bin/env python3
"""Oracle for ComposeLoggingClaimKit: for each case it writes a fresh compose project, runs
`docker compose config --format json`, then `docker compose create` (or `up -d`, or an attached `up`) and reads the
container's `HostConfig.LogConfig` and `State` with `docker inspect`; where the case needs it, it also reads
`docker logs` and `docker compose logs`. Only the cached `swift:6.0` image is used (`pull_policy: never`); every
project carries a run token and is taken down after its case."""
import json, os, re, subprocess, sys, tempfile, time, uuid

TOKEN = "log" + uuid.uuid4().hex[:6]
BASE = os.path.realpath(tempfile.mkdtemp(prefix="logging-oracle-"))
ENV = {"PATH": os.environ["PATH"], "HOME": os.environ["HOME"]}
if "DOCKER_HOST" in os.environ:
    ENV["DOCKER_HOST"] = os.environ["DOCKER_HOST"]
IMAGE = "swift:6.0"


def run(args, cwd, timeout=120):
    try:
        result = subprocess.run(args, cwd=cwd, env=ENV, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as error:
        return 124, (error.stdout or b"").decode() if isinstance(error.stdout, bytes) else (error.stdout or ""), "timeout"
    return result.returncode, result.stdout, result.stderr


def clean(text):
    text = re.sub(r'^time="[^"]*" level=(\w+) msg=', r"\1: ", text)
    text = re.sub(r"[0-9a-f]{64}", "<id>", text)
    return text.replace(BASE + "/", "").replace(TOKEN, "")


def first_error(stderr):
    lines = [line.strip() for line in stderr.splitlines() if line.strip()]
    errors = [line for line in lines if "rror" in line or "invalid" in line.lower() or "must" in line.lower()
              or "unknown" in line.lower() or "not" in line.lower() or "cannot" in line.lower()]
    return clean(errors[-1] if errors else (lines[-1] if lines else ""))


def write(root, service_yaml, top="", tail=""):
    with open(os.path.join(root, "compose.yaml"), "w") as handle:
        handle.write(top + "services:\n  s:\n    image: " + IMAGE + "\n    pull_policy: never\n" + service_yaml + tail)


def project(name, service_yaml, top="", tail=""):
    root = os.path.join(BASE, name + TOKEN)
    os.makedirs(root, exist_ok=True)
    write(root, service_yaml, top, tail)
    return root, name.lower() + TOKEN


def config(root):
    code, out, err = run(["docker", "compose", "config", "--format", "json"], root)
    if code != 0:
        return code, None, first_error(err), []
    svc = json.loads(out)["services"]["s"]
    warnings = [clean(line) for line in err.splitlines() if line.strip()]
    return 0, svc.get("logging"), "", warnings


def inspect(container):
    code, out, _ = run(["docker", "inspect", container], "/")
    if code != 0:
        return None
    data = json.loads(out)[0]
    state = data["State"]
    return {"id": data["Id"][:12], "log": data["HostConfig"]["LogConfig"],
            "state": {"Status": state.get("Status"), "ExitCode": state.get("ExitCode"),
                      "Error": clean(state.get("Error") or "")}}


def logs(root, name, container):
    code, out, err = run(["docker", "logs", container], "/")
    docker = {"exit": code, "stdout": out[-400:], "bytes": len(out), "lines": len(out.splitlines()),
              "error": first_error(err) if code != 0 else ""}
    code, out, err = run(["docker", "compose", "-p", name, "logs", "--no-color", "--no-log-prefix"], root)
    compose = {"exit": code, "stdout": out[-400:], "lines": len(out.splitlines()), "error": clean(err.strip()[-300:])}
    return {"docker": docker, "compose": compose}


def down(root, name):
    run(["docker", "compose", "-p", name, "down", "-v", "--remove-orphans"], root, timeout=120)


cases = {}


def case(label, service_yaml, top="", tail="", action="up", wait=2, read=False):
    root, name = project(label, service_yaml, top, tail)
    with open(os.path.join(root, "compose.yaml")) as handle:
        entry = {"file": handle.read(), "action": action}
    code, model, error, warnings = config(root)
    entry["config"] = {"exit": code, "error": error, "model": model, "warnings": warnings}
    container = name + "-s-1"
    if code == 0:
        if action == "attached":
            code, out, err = run(["docker", "compose", "-p", name, "up", "--no-color"], root, timeout=60)
            entry["create"] = {"exit": code, "error": first_error(err) if code != 0 else ""}
            entry["attached"] = {"stdout": clean(out)[-600:], "stderr": clean(err)[-600:]}
        else:
            args = ["docker", "compose", "-p", name, "create"] if action == "create" else \
                ["docker", "compose", "-p", name, "up", "-d"]
            code, out, err = run(args, root, timeout=180)
            entry["create"] = {"exit": code, "error": first_error(err) if code != 0 else ""}
        if wait:
            time.sleep(wait)
        entry["inspect"] = inspect(container)
        if read and entry["inspect"]:
            entry["logs"] = logs(root, name, container)
    down(root, name)
    cases[label] = entry


ECHO = '    command: ["sh", "-c", "echo hello-from-s; echo second-line"]\n'
SLEEP = '    command: ["sleep", "2"]\n'


def logging(driver=None, options=None, extra=""):
    text = "    logging:\n"
    if driver is not None:
        text += f"      driver: {driver}\n"
    if options:
        text += "      options:\n" + "".join(f"        {k}: {v}\n" for k, v in options)
    return text + extra


# 1-3: the default, and whether it rotates.
case("defaultDriver", ECHO, action="up", wait=3, read=True)
case("jsonFileNoOptions", ECHO + logging("json-file"), action="up", wait=3, read=True)
case("jsonFileRotation", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"3"')]))
case("localDriver", ECHO + logging("local"), action="up", wait=3, read=True)
case("localRotation", ECHO + logging("local", [("max-size", '"10m"'), ("max-file", '"3"')]))
# 4-6: values and units.
case("bareNumberMaxFile", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", "3")]))
case("bareNumberMaxSize", ECHO + logging("json-file", [("max-size", "1048576")]))
for label, value in [("sizeLowerM", '"10m"'), ("sizeUpperM", '"10M"'), ("sizeMB", '"10MB"'), ("sizeMi", '"10Mi"'),
                     ("sizeK", '"512k"'), ("sizeG", '"1g"'), ("sizeSpaced", '"10 MB"'), ("sizePlain", '"1024"'),
                     ("sizeMiB", '"10MiB"')]:
    case(label, ECHO + logging("json-file", [("max-size", value)]))
case("maxFileZero", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"0"')]))
case("maxFileWithoutSize", ECHO + logging("json-file", [("max-file", '"3"')]))
case("compressOneFile", ECHO + logging("json-file", [("max-size", '"10m"'), ("compress", '"true"')]))
case("compressThreeFiles", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"3"'),
                                                         ("compress", '"true"')]))
case("compressBoolean", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"3"'),
                                                      ("compress", "true")]))
# 7-9: options that belong to another driver.
case("maxSizeOnSyslog", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"'),
                                                  ("max-size", '"10m"')]))
case("maxSizeOnGelf", ECHO + logging("gelf", [("gelf-address", '"udp://127.0.0.1:12201"'), ("max-size", '"10m"')]))
case("maxSizeOnNone", ECHO + logging("none", [("max-size", '"10m"')]))
case("typoOption", ECHO + logging("json-file", [("max_size", '"10m"')]))
case("optionsWithoutDriver", ECHO + logging(None, [("max-size", '"10m"'), ("max-file", '"3"')]))
# 10-12: drivers that send logs elsewhere, and whether `docker logs` still reads them.
case("syslogUdp", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"')]),
     action="up", wait=3, read=True)
case("gelfUdp", ECHO + logging("gelf", [("gelf-address", '"udp://127.0.0.1:12201"')]), action="up", wait=3, read=True)
case("gelfNoAddress", ECHO + logging("gelf"))
case("fluentdNoServer", ECHO + logging("fluentd", [("fluentd-address", '"127.0.0.1:24224"')]), action="up", wait=3)
case("fluentdAsync", ECHO + logging("fluentd", [("fluentd-address", '"127.0.0.1:24224"'),
                                               ("fluentd-async", '"true"')]), action="up", wait=3, read=True)
case("gelfUdpAgain", ECHO + logging("gelf", [("gelf-address", '"udp://127.0.0.1:12201"')]), action="up", wait=6, read=True)
case("syslogUdpAgain", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"')]), action="up", wait=6, read=True)
case("noneDriver", ECHO + logging("none"), action="up", wait=3, read=True)
case("noneAttached", ECHO + logging("none"), action="attached")
case("jsonAttached", ECHO, action="attached")
case("dualLoggingOff", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"'),
                                                ("cache-disabled", '"true"')]), action="up", wait=3, read=True)
case("unknownDriver", ECHO + logging("loki", [("loki-url", '"http://127.0.0.1:3100/loki/api/v1/push"')]))
# 13-14: where `logging:` goes, and its general options.
case("topLevelLogging", ECHO, tail="logging:\n  driver: json-file\n")
case("nonBlocking", ECHO + logging("json-file", [("mode", "non-blocking"), ("max-buffer-size", '"4m"')]),
     action="up", wait=3, read=True)
case("modeTypo", ECHO + logging("json-file", [("mode", "nonblocking")]))
case("driverOptsKey", ECHO + "    logging:\n      driver: json-file\n      driver_opts:\n        max-size: \"10m\"\n")
case("anchorLogging", ECHO + "    logging: *default-logging\n",
     top='x-logging: &default-logging\n  driver: json-file\n  options:\n    max-size: "10m"\n    max-file: "3"\n')
case("compressMaxFileOne", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"1"'), ("compress", '"true"')]))
# Option names are checked when the container is created, values when it starts: the same files, `create` only.
case("typoOptionCreate", ECHO + logging("json-file", [("max_size", '"10m"')]), action="create", wait=0)
case("maxSizeOnSyslogCreate", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"'),
                                                        ("max-size", '"10m"')]), action="create", wait=0)
case("sizeMiCreate", ECHO + logging("json-file", [("max-size", '"10Mi"')]), action="create", wait=0)
case("maxFileZeroCreate", ECHO + logging("json-file", [("max-size", '"10m"'), ("max-file", '"0"')]),
     action="create", wait=0)
case("compressOneFileCreate", ECHO + logging("json-file", [("max-size", '"10m"'), ("compress", '"true"')]),
     action="create", wait=0)
SLOW = '    command: ["sh", "-c", "echo hello-from-s; sleep 1; echo second-line; sleep 1"]\n'
case("gelfUdpSlow", SLOW + logging("gelf", [("gelf-address", '"udp://127.0.0.1:12201"')]), action="up", wait=5, read=True)
case("syslogUdpSlow", SLOW + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"')]), action="up", wait=5,
     read=True)
# Which drivers refuse the file-rotation options, and option spellings (names only need `create`).
case("maxFileOnSyslog", ECHO + logging("syslog", [("syslog-address", '"udp://127.0.0.1:514"'), ("max-file", '"3"')]),
     action="create", wait=0)
case("compressOnGelf", ECHO + logging("gelf", [("gelf-address", '"udp://127.0.0.1:12201"'), ("compress", '"true"')]),
     action="create", wait=0)
case("maxSizeOnFluentd", ECHO + logging("fluentd", [("fluentd-async", '"true"'), ("max-size", '"10m"')]),
     action="create", wait=0)
case("maxSizeOnAwslogs", ECHO + logging("awslogs", [("awslogs-region", '"eu-west-1"'), ("max-size", '"10m"')]),
     action="create", wait=0)
case("maxSizeOnSplunk", ECHO + logging("splunk", [("splunk-url", '"http://127.0.0.1:8088"'),
                                                 ("splunk-token", '"t"'), ("max-size", '"10m"')]),
     action="create", wait=0)
case("maxFileTypo", ECHO + logging("json-file", [("max-size", '"10m"'), ("max_file", '"3"')]), action="create", wait=0)
case("asyncBoolean", ECHO + logging("fluentd", [("fluentd-async", "true")]), action="create", wait=0)
case("sizeGi", ECHO + logging("json-file", [("max-size", '"1Gi"')]))
case("localTypo", ECHO + logging("local", [("max_size", '"10m"')]), action="create", wait=0)
# 15: rotation discards old lines.
SPAM = ('    command: ["sh", "-c", "i=0; while [ $$i -lt 400 ]; do echo line-$$i-'
        'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx; '
        'i=$$((i+1)); done"]\n')
case("rotationDiscards", SPAM + logging("json-file", [("max-size", '"4k"'), ("max-file", '"2"')]),
     action="up", wait=5, read=True)
case("noRotationKeeps", SPAM, action="up", wait=5, read=True)
case("maxFileOnlyKeeps", SPAM + logging("json-file", [("max-file", '"2"')]), action="up", wait=5, read=True)
case("localRotationDiscards", SPAM + logging("local", [("max-size", '"4k"'), ("max-file", '"2"')]),
     action="up", wait=5, read=True)


# 16: a changed `logging:` block: `restart` keeps the old one, `up -d` recreates the container with the new one.
def changed():
    label = "changedLogging"
    first = SLEEP.replace('"2"', '"60"') + logging("json-file", [("max-size", '"1m"')])
    second = SLEEP.replace('"2"', '"60"') + logging("json-file", [("max-size", '"5m"')])
    root, name = project(label, first)
    container = name + "-s-1"
    entry = {"file": first, "second": second}
    run(["docker", "compose", "-p", name, "up", "-d"], root, timeout=180)
    entry["before"] = inspect(container)
    write(root, second)
    code, _, err = run(["docker", "compose", "-p", name, "restart"], root, timeout=120)
    entry["restart"] = {"exit": code, "after": inspect(container)}
    code, _, err = run(["docker", "compose", "-p", name, "up", "-d"], root, timeout=180)
    entry["up"] = {"exit": code, "after": inspect(container)}
    down(root, name)
    code, out, err = run(["docker", "compose", "-p", name, "logs", "--no-color"], root)
    entry["logsAfterDown"] = {"exit": code, "lines": len(out.splitlines()), "error": clean(err.strip()[-200:])}
    cases[label] = entry


changed()

version = run(["docker", "compose", "version", "--short"], "/")[1].strip()
engine = run(["docker", "version", "--format", "{{.Server.Version}}"], "/")[1].strip()
default = run(["docker", "info", "--format", "{{.LoggingDriver}}"], "/")[1].strip()
json.dump({"compose": version, "engine": engine, "daemonDefault": default, "cases": cases}, sys.stdout, indent=1,
          sort_keys=True)
print()
