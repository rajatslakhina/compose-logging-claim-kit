# What Compose 2.32.4 and Engine 27.4 do with a service's `logging:` block

Measured on 2026-12-21 (Docker Compose 2.32.4, Engine 27.4.0 on colima, macOS; the daemon's default logging driver
was `json-file`, as on a stock install). `logging.py` writes one fresh project per case (the cached `swift:6.0` image,
`pull_policy: never`, a run token in every project name, `PATH` and `HOME` only), runs
`docker compose config --format json`, then `docker compose up -d` (or `create`, or an attached `up`, where the case
needs it), reads the container's `HostConfig.LogConfig` and `State` with `docker inspect`, and where the case needs it
reads `docker logs` and `docker compose logs`. It writes `logging.json`; the case names below are its keys.
"The rotation options" are `max-size`, `max-file` and `compress`.

| # | Fact | Measured | Cases |
|---|------|----------|-------|
| 1 | Without a `logging:` key the container gets the daemon's default driver: `json-file` on a stock daemon (`daemon.json` can change it). | true | `defaultDriver` |
| 2 | The default `json-file` setup does **not** rotate or cap the log: no `max-size` is set, and all 400 lines a container wrote stayed readable. Docker sets no 10 MB or 100 MB limit on it. | true | `defaultDriver`, `noRotationKeeps` |
| 3 | `options:` without `driver:` are applied to the daemon's default driver (`json-file` here). | true | `optionsWithoutDriver` |
| 4 | A bare number as an option value (`max-file: 3`, `max-size: 1048576`) is **accepted**: Compose turns it into a string. Quoting is not required. | true | `bareNumberMaxFile`, `bareNumberMaxSize` |
| 5 | A YAML boolean as an option value (`compress: true`, `fluentd-async: true`, unquoted) is **refused** by Compose (`must be a string, number or null`); `"true"` in quotes works. | true | `compressBoolean`, `asyncBoolean`, `compressThreeFiles` |
| 6 | `docker compose config` does **not** check option names or values: it passed every case below that the Engine refused. The Engine checks option **names** when the container is created and option **values** when it starts. | true | `typoOptionCreate`, `sizeMiCreate`, `maxFileZeroCreate`, `compressOneFileCreate`, `sizeMi`, `maxFileZero` |
| 7 | An option the driver does not take is refused (`unknown log opt 'max-size' for syslog log driver`): the rotation options belong to `json-file` and `local` and are refused on `syslog`, `gelf`, `fluentd`, `awslogs` and `splunk`. Underscore spellings (`max_size`, `max_file`) are refused too. (`none` accepted `max-size` and ignored it.) | true | `maxSizeOnSyslog`, `maxFileOnSyslog`, `maxSizeOnGelf`, `compressOnGelf`, `maxSizeOnFluentd`, `maxSizeOnAwslogs`, `maxSizeOnSplunk`, `typoOption`, `maxFileTypo`, `localTypo`, `maxSizeOnNone` |
| 8 | Kubernetes suffixes in `max-size` are refused at start (`invalid suffix: 'mi'`): `10Mi` and `1Gi` fail. `10m`, `10M`, `10MB`, `10 MB`, `10MiB`, `512k`, `1g` and a plain `1024` are accepted. (Whether `m` means 1,000,000 or 1,048,576 bytes was not measured.) | true | `sizeMi`, `sizeGi`, `sizeLowerM`, `sizeUpperM`, `sizeMB`, `sizeSpaced`, `sizeMiB`, `sizeK`, `sizeG`, `sizePlain` |
| 9 | `max-file: "0"` is refused at start (`max-file cannot be less than 1`). | true | `maxFileZero` |
| 10 | `max-file` without `max-size` rotates **nothing**: it is accepted, and all 400 lines stayed readable. | true | `maxFileWithoutSize`, `maxFileOnlyKeeps` |
| 11 | `compress: "true"` needs `max-file` of 2 or more: with no `max-file` (the default is 1) or `max-file: "1"` the container fails to start (`compress cannot be true when max-file is less than 2`). | true | `compressOneFile`, `compressMaxFileOne`, `compressThreeFiles` |
| 12 | Rotation **discards** old lines: with `max-size: "4k"` and `max-file: "2"`, `docker logs` and `docker compose logs` returned only the last 31 of 400 lines for `json-file` and 59 for `local`. Rotated-out lines are gone, not archived elsewhere. | true | `rotationDiscards`, `localRotationDiscards` |
| 13 | `docker logs` and `docker compose logs` still read a container that logs to `syslog`, `gelf` or `fluentd` (Docker keeps a local cache, "dual logging"); they do not refuse. Lines the driver failed to send can be missing from that cache (with `gelf` to a closed UDP port only the first line was there). | true | `syslogUdp`, `syslogUdpSlow`, `gelfUdp`, `gelfUdpSlow`, `fluentdAsync` |
| 14 | `cache-disabled: "true"` turns that cache off: `docker logs` then refuses (`configured logging driver does not support reading`). | true | `dualLoggingOff` |
| 15 | With `driver: none`, `docker logs` refuses (`configured logging driver does not support reading`) and `docker compose logs` prints nothing (exit 0, a warning). Nothing is kept. | true | `noneDriver` |
| 16 | With `driver: none`, an attached `docker compose up` (no `-d`) still prints the container's output. | true | `noneAttached`, `jsonAttached` |
| 17 | `fluentd` with no server listening stops the container from starting (`failed to initialize logging driver: dial tcp ... connection refused`); with `fluentd-async: "true"` it starts without one. | true | `fluentdNoServer`, `fluentdAsync` |
| 18 | `gelf` without `gelf-address` is refused (`gelf-address is a required parameter`). | true | `gelfNoAddress` |
| 19 | A driver that is not built in (`loki`) is refused unless its plugin is installed (`plugin "loki" not found`); `docker compose config` does not catch it. The built-in drivers on this Engine: `json-file`, `local`, `syslog`, `journald`, `gelf`, `fluentd`, `awslogs`, `splunk`, `gcplogs`, `none`. | true | `unknownDriver` |
| 20 | `logging:` at the top level of the file is refused (`Additional property logging is not allowed`); it belongs under a service. An `x-logging:` block with a YAML anchor, used as `logging: *default-logging` in a service, works. | true | `topLevelLogging`, `anchorLogging` |
| 21 | The options key is `options:`; `driver_opts:` under `logging:` is refused (`Additional property driver_opts is not allowed`). | true | `driverOptsKey` |
| 22 | After `logging:` changes in the file, `docker compose restart` does **not** apply it: the same container keeps the old log settings. `docker compose up -d` recreates the container (a new container ID) with the new settings. | true | `changedLogging` |
| 23 | After `docker compose down`, `docker compose logs` has nothing to show: the containers and their logs are gone. | true | `changedLogging` |
| 24 | `mode: non-blocking` with `max-buffer-size` is accepted with `json-file` and logs are still read; the only modes are `blocking` and `non-blocking` (`nonblocking` is refused: `logging mode not supported`). | true | `nonBlocking`, `modeTypo` |

Not measured, so the kit stays silent: how many bytes `m`, `k` or `g` mean in `max-size`; the `local` driver's own
default rotation; `daemon.json` settings (`log-driver`, `log-opts`) and when the daemon applies them; `journald` and
`gcplogs` behaviour; log shippers (Promtail, Fluent Bit, Vector, Logstash) and plugin drivers beyond "not built in";
`docker compose logs` flags (`--tail`, `--since`, `-f`); Swarm; Compose v1 (`docker-compose` 1.x); podman; Kubernetes;
application-level logging (log4j, winston, Python `logging`); host `logrotate`.
