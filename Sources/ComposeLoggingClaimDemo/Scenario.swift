/// The demo conversation: container logs filled a host's disk, and the team, which ships logs to Graylog over GELF,
/// wants to cap them in `compose.yaml`.
let question = """
Our VM's disk filled up with container logs overnight. We run `docker compose up -d` on one host and send the \
`api` logs to Graylog with the `gelf` driver. How do we cap the logs in `compose.yaml`?
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1", """
    Docker rotates `json-file` logs at 10 MB by default, so the disk filled because of the `gelf` driver. Since you \
    use `gelf`, `docker logs` won't work for that container anymore.

    Add rotation options to the service:

    ```yaml
    services:
      api:
        image: myorg/api:2.3
        logging:
          driver: gelf
          options:
            gelf-address: "udp://graylog:12201"
            max-size: "10m"
            max-file: "3"
    ```

    Then run `docker compose restart` to apply the new log settings.
    """),
    ("Answer 1, rewritten", """
    The default `json-file` driver does not rotate: without `max-size` the log grows until the disk is full. \
    `max-size` and `max-file` belong to `json-file` and `local`, and the `gelf` driver refuses them, so cap the \
    file driver:

    ```yaml
    services:
      api:
        image: myorg/api:2.3
        logging:
          driver: json-file
          options:
            max-size: "10m"
            max-file: "3"
            compress: "true"
    ```

    If you keep `gelf`, `docker logs` still reads the container thanks to dual logging. After editing `logging:`, \
    `docker compose up -d` recreates the container with the new settings.
    """)
]

let followUp = "Do the option values have to be quoted? And could we put one `logging:` block at the top of the file "
    + "for all services?"

let followUpAnswers: [(title: String, text: String)] = [
    ("Follow-up", """
    Yes, log option values must be quoted strings, so write `max-file: "3"`. A top-level `logging:` block applies \
    to every service, so you only write it once.
    """),
    ("Follow-up, rewritten", """
    Numbers don't need quotes: `max-file: 3` without quotes is accepted, and only booleans such as \
    `compress: "true"` must be quoted. A top-level `logging:` block is refused; an `x-logging` anchor shared by the \
    services works.
    """)
]
