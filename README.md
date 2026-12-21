# ComposeLoggingClaimKit

Ask a chat model why container logs filled a disk, or how to cap them in `compose.yaml`, and the answer often carries
advice that was never true or stopped being true years ago. "Docker rotates `json-file` logs at 10 MB by default"
(it sets no limit at all). "With the `gelf` driver, `docker logs` stops working" (it still reads the container).
"Add `max-size` to your `syslog` logging options" (the `syslog` driver refuses it). "Log option values must be quoted
strings" (a bare number is accepted). "After editing `logging:`, run `docker compose restart`" (the container keeps
its old log settings). "Put one `logging:` block at the top of the file" (Compose refuses it). Each of these leaves a
disk filling up, or sends someone looking for a fix to the wrong problem.

ComposeLoggingClaimKit reads what an answer says about a Compose service's **`logging:` block** and checks each
claim against what Docker Compose 2.32.4 and Engine 27.4 actually did. It is part of the
[ProviderGatewayKit](https://github.com/rajatslakhina/foundation-model-provider-gateway) ecosystem of Swift packages
for checking LLM answers.

![Architecture](Screenshots/architecture.svg)

## What it checks

| Kind | Example | How it is judged |
| --- | --- | --- |
| General facts | "`docker logs` doesn't work with the `gelf` driver" | 27 measured facts: the default driver and its (missing) rotation, option values and quoting, which drivers take `max-size`/`max-file`/`compress`, `10Mi`, `max-file` without `max-size`, `compress` with one file, what rotation keeps, `docker logs` with remote drivers and with `none`, `fluentd` without a server, `gelf-address`, plugin drivers, top-level `logging:`, `x-logging` anchors, `driver_opts`, `restart` versus `up -d`, logs after `down`, `mode: non-blocking` |
| The answer's own compose file | `max-size` under `driver: syslog`, `compress: true`, `max-size: 10Mi` | what Compose or the Engine refused: a rotation option on `syslog`, `gelf`, `fluentd`, `awslogs` or `splunk`; `max_size`/`max_file`; an unquoted boolean; a Kubernetes suffix; `max-file` below 1; `compress` with fewer than two files; `gelf` without `gelf-address`; a `mode` other than `blocking`/`non-blocking`; `driver_opts:`; `logging:` at the top level |

Every rule comes from a measurement. `Scripts/oracle/logging.py` wrote 65 compose projects, ran
`docker compose config --format json` on each, then `docker compose up -d` (or `create`, or an attached `up`, where
the case needed it), read the container's `HostConfig.LogConfig` and `State` with `docker inspect`, and where the
case needed it read `docker logs` and `docker compose logs`. Only the cached `swift:6.0` image was used
(`pull_policy: never`), every project carried a run token, and every one was taken down after its case.
`Scripts/oracle/FACTS.md` is the fact sheet; `Scripts/oracle/logging.json` the record. `ParityTests` asserts the
measured values and checks the compose-file reader against every case.

Some of what the measurements showed (Compose 2.32.4, Engine 27.4, the daemon's default driver `json-file`):

- **The default does not rotate.** With no `logging:` key the container gets `json-file` with no options: no
  `max-size`, and all 400 lines a container wrote stayed readable. `max-file` on its own changes nothing either.
- **Option names are checked when the container is created, values when it starts**, and `docker compose config`
  checks neither: `max_size` fails at create (`unknown log opt 'max_size' for json-file log driver`), while
  `max-size: "10Mi"` (`invalid suffix: 'mi'`), `max-file: "0"` and `compress: "true"` with one file pass `create`
  and stop the container at start.
- **The rotation options belong to `json-file` and `local`.** `syslog`, `gelf`, `fluentd`, `awslogs` and `splunk`
  refuse `max-size`, `max-file` and `compress` (`unknown log opt`). The `none` driver accepts and ignores them.
- **Quoting**: a bare number (`max-file: 3`) is accepted and turned into a string; an unquoted boolean
  (`compress: true`, `fluentd-async: true`) stops Compose (`must be a string, number or null`).
- **`docker logs` still reads `syslog`, `gelf` and `fluentd` containers** (dual logging); `cache-disabled: "true"`
  turns that off. With `gelf` to a closed UDP port only the first line was in the cache, so the copy can be
  incomplete. With `driver: none`, `docker logs` refuses and `docker compose logs` prints nothing, but an attached
  `docker compose up` still shows the output.
- **Rotation discards.** With `max-size: "4k"` and `max-file: "2"`, `docker logs` returned the last 31 of 400 lines
  (`json-file`) and the last 59 (`local`).
- **`docker compose restart` keeps the old log settings** (same container ID); `docker compose up -d` recreates the
  container with the new `logging:` block. After `docker compose down` there is nothing left to show.
- `fluentd` with no server stops the container from starting unless `fluentd-async: "true"`; `gelf` needs
  `gelf-address`; a `loki` driver needs its plugin installed; `logging:` at the top of the file and `driver_opts:`
  under `logging:` are refused; an `x-logging: &default-logging` block used as `logging: *default-logging` works.

## Install

```swift
.package(url: "https://github.com/rajatslakhina/compose-logging-claim-kit.git", from: "1.0.1")
```

## Usage

```swift
import ComposeLoggingClaimKit

let checker = LoggingClaimChecker()
let report = checker.check(answer, context: question)
switch report.verdict {
case .noClaims: break                       // nothing about container logging that could be checked
case .verified: break                       // every claim holds
case .wrong: print(report.corrections)      // one sentence per mistake, saying what Compose and Docker do
}

// A conversation: a later turn that is not about logging itself keeps only a mistake stated again.
let ledger = LoggingLedger()
let first = await ledger.review(firstAnswer, context: firstQuestion)
let later = await ledger.review(nextAnswer, context: nextQuestion)
print(later.repeatedCount, await ledger.statistics)
```

`LoggingClaim.Kind` is `.statement(LoggingFact, says:)` or `.fileProblem(LoggingProblem)`; each `LoggingFinding` has
a severity (`holds` / `wrong`) and, when wrong, the correction.

## How it reads an answer

- **Gate.** A turn is read when it is about Docker or Compose (Docker or Compose words, a compose file, or words only
  container logging has, such as `max-size`, `json-file` and `docker logs`) and about logging. A turn whose answer
  speaks of logging outside Docker (Kubernetes, logrotate, journalctl, an app's logger, a log shipper such as Fluent
  Bit or Promtail), or whose question does and says nothing of Docker, is read only in sentences that name Docker or
  Compose. Compose v1, podman and Swarm are not judged. A clause about `daemon.json`, `docker run` flags or
  `journald` is outside what was measured and states nothing.
- **Statements.** Each sentence is split into clauses; a clause needs a fact's subject (inline code counts), the
  logging words the fact also needs, and a polarity phrase. A negation just before the phrase turns it; any other
  negation, a hedge, an instruction or a goal states nothing. A phrase that holds its own negation ("shows nothing",
  "won't start") is listed with the phrases of the opposite meaning, so the negation turns it the right way round.
  A phrase inside a longer one of the other kind belongs to the longer one ("only works with").
- **Not a claim.** History ("before Docker 20.10", "years ago", "used to"), CI talk ("the deploy job logs", "the
  deploy pipeline"), and a clause that describes the case without the subject ("it won't start unless you set
  `fluentd-async`") state nothing. "Strings, numbers or null" is a list of what is allowed, not "only strings".
- **Pronouns and replies.** A clause that opens on "it" or "they" points back at the clause before; a short reply, or
  one that opens on "Yes,"/"No,", answers the question itself, unless the question's last sentence asks about code
  outside logging.
- **Code.** In a fenced compose file (a top-level `services:`), each service's keys are read as dotted paths, with
  `logging: *anchor` filled in from an anchored top-level block, and checked the way Compose and the Engine checked
  them, unless the line before the block warns against it. A plugin driver that is not installed and a `fluentd`
  server that is not listening depend on the host, so they are not flagged.

## Demo

![Demo output](Screenshots/demo-output.svg)

`swift run ComposeLoggingClaimDemo` runs one conversation: container logs filled a VM's disk and the team ships them
to Graylog with `gelf`. The first answer is wrong five times (rotation at 10 MB by default, `docker logs` said to stop
working with `gelf`, `max-size` and `max-file` under the `gelf` driver, `docker compose restart` said to apply new
log settings); its rewrite holds on three claims. A follow-up about quoting and one top-level `logging:` block is
wrong twice, and its rewrite holds on four. A last turn repeats a mistake and the ledger marks it.
`swift run ComposeLoggingClaimDemo --set answers.json` prints each item's verdict for an answer set.

## Quality gates

![Quality gates](Screenshots/quality-gates.svg)

- `swift build --build-tests`: 0 warnings, 0 errors (Swift 6.4.4).
- `swift test --enable-code-coverage --no-parallel`: 34 tests in 10 suites, 0 failures.
- `llvm-cov report`: 100.00% of lines (1037) and functions on all 16 library files (regions 99.28%).
- `swiftlint lint --strict`: 0 violations (SwiftLint 0.63.2).
- Parity: of the 62 oracle cases the reader can judge, the compose-file reader finds a problem in exactly the 26 that
  Compose or the Engine refused and in none of the other 36. Two more (`loki` without its plugin, `fluentd` with no
  server) were refused only because of the machine, so they are left alone; the 65th case is the `restart`/`up -d`
  sequence.
- Blind sets: four sets of 50 (30 correct, 10 wrong, 10 neighbouring answers), each written by an agent that saw
  only `Scripts/oracle/FACTS.md`, never the code, and frozen (md5 recorded) before anything was measured.
  - Set 1 was the tuning set (at the first build: 0 of 30 correct flagged, 8 of 10 caught, 0 of 10 neighbours read).
  - **Sets 2 and 3, held back and measured once on the first release candidate: set 2 flagged 1 of 30 correct,
    caught 9 of 10, read 0 of 10; set 3 (terse replies) flagged 1, caught 7, read 0.** Both were then used for fixes
    ("strings, numbers or null" read as "only strings"; "won't start unless you set `fluentd-async`" read as a claim
    about `fluentd-async`; "see nothing", "no local reading", "either works" for `max_file`).
  - **Set 4, written after those fixes (asked for history, two-topic questions, CI wording and terse replies) and
    measured once on the release candidate: 0 of 30 correct flagged, 8 of 10 caught, 0 of 10 neighbours read.** Not
    tuned on. This is the honest figure for answers the reader never saw.
  - On the released tree (`BlindTests`): 0 of 120 correct answers flagged; 10, 9, 10 and 8 of 10 wrong answers
    caught; 0 of 40 neighbours read.
- Neighbours and plain talk (`AdjacentTests`): Python, Go and Kubernetes logging, logrotate, Fluent Bit, Promtail,
  restart policies, environment values, resource limits, `docker compose logs` flags, history ("Before Docker 20.10
  ..."), CI "deploy" and "logs" talk, and short replies to two-topic questions read nothing; eight true statements from the
  other side of a fact (found after 1.0.0, see Changes) flag nothing.
- Cross-kit (re-run on 1.0.1 with all four sets): built from the umbrella demo's released versions, 24 sibling kits (every Docker and Compose kit, plus
  YAML, unit and arithmetic) flag 0 of this kit's 120 correct answers; this kit reads 0 of the 2273 answers in the
  siblings' 42 blind-set files. As a control, the same harness run on this kit's own four sets reads 85 of 200 and
  flags 37 (the 10, 9, 10 and 8 caught), so the zero is not the harness.
- Linux: `swift:6.0` container: 0 diagnostics, 34 tests pass (1.0.1), demo output byte-identical to macOS
  (md5 `ae8fe891...`).

## Limits

- Recall is lower than precision on purpose: a sentence the reader cannot tie to one fact and one polarity is left
  alone. A reply whose point sits in a clause after "because" ("`docker logs` keeps working because it reads from the
  remote driver directly") is missed when the driver is only named in the question.
- Not measured, so not judged: how many bytes `m`, `k` or `g` mean in `max-size`; the `local` driver's own default
  rotation; `daemon.json` (`log-driver`, `log-opts`) and when the daemon applies it; `journald` and `gcplogs`; log
  shippers and plugin drivers beyond "not built in"; `docker compose logs` flags; Swarm, Compose v1, podman,
  Kubernetes; application loggers; host `logrotate`.
- The daemon's default driver was `json-file`, as on a stock install. A daemon configured otherwise changes what
  "the default" is, which the kit cannot see.

## Changes

- **1.0.1** (2026-12-21). A probe of the released 1.0.0 with true statements from the other side of each fact
  flagged all eight: "`max-file` works together with `max-size`" (read as "`max-file` alone rotates"), "`compress:
  "true"` works with `max-file: "3"`", "`docker compose config` catches an unquoted `compress: true`" and "... rejects
  `driver_opts`" (Compose's schema does catch those; only option names and values slip through), "Rotated files are
  kept until `max-file` is reached, and `docker logs` still reads them", "`compress` must be a quoted string", and
  "If nothing in `logging:` changed, `docker compose up -d` keeps the same container". In an app each would have been
  a wrong note under a correct answer. 1.0.1 reads `max-file` alone only with words that say alone, lets "needs
  `max-size`" carry its own polarity, keeps `compress`'s "works with" to one-file contexts, puts schema words out of
  the `config` cue, reads rotated-out lines only with words that say rotated out ("older lines", not "rotated
  files"), sends `compress` to the boolean cue, treats an unchanged file as out of scope, and no longer treats the
  bare word "older" as history. The eight sentences are in `AdjacentTests`; 28 more true statements of the same kind
  flag nothing. Blind sets 1-4, parity, coverage and the demo output are unchanged.
- **1.0.0** (2026-12-21). First release.

## License

MIT
