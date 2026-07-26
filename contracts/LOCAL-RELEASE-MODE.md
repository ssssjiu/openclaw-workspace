# Local release mode

This repository intentionally has no external deployment target.

## Staging

Pull requests build and run the Docker image inside the GitHub Actions runner.
The health check runs against the temporary container, then the container is
removed.

## Release validation

The release workflow builds the same image, runs the staging smoke test, saves a
temporary image tarball, calculates its SHA-256, reports the result, and removes
the image and tarball when the job exits.

It does not upload to a registry, call Google Cloud, deploy to a server, send a
message, or retain the artifact outside the runner.

## Safety contract

The production name refers to release validation only. A real deployment
requires a separate explicitly approved design and is not part of this
repository's current operating mode.
