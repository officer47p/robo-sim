# ADR-0009: Use versioned JSON scenarios and JSONL recordings

## Status

Accepted

## Context

Phase 8 needs editor-independent experiments that select a world and robot,
place the robot, configure simulation time and sensors, apply a global random
seed, stop after an exact duration, and retain enough information to reproduce
the run.

Godot already parses JSON without an addon. The simulation kernel and sensors
already expose deterministic lifecycle and scheduling contracts. Scenario
support should compose those APIs instead of adding experiment policy to the
kernel.

Recordings need to remain inspectable while being written and should not
require holding an entire run in memory. Camera pixels and high-throughput
binary synthetic data are outside the first recording scope.

## Decision

Scenario files are strict, versioned JSON documents. Version 1 references
project-local `PackedScene` resources for one world and one robot, uses Godot
coordinates in meters and degrees for placement, and contains explicit
physics, duration, seed, sensor, and recording sections.

A dedicated scenario runner validates the complete document before
instantiating scenes or starting physics. It executes an exact integer number
of fixed steps. Unknown fields and unsupported sensor settings are errors
rather than silently ignored configuration.

Recordings use newline-delimited JSON. The first record contains the normalized
scenario configuration. Subsequent records contain completed-step robot state
or scheduled sensor measurements. A final record contains exact completion
metadata. Values such as vectors and quaternions are converted to JSON arrays.
Raw RGB image bytes are omitted in version 1 and represented by frame metadata.

Batch execution remains an external standard-library Python launcher. It
validates a versioned batch manifest and starts one isolated Godot process per
scenario. Process isolation prevents scene, physics, renderer, or static state
from leaking between experiments and gives each result an independent exit
status.

## Consequences

- Scenarios and recordings are diffable and usable without third-party
  serialization libraries.
- A scenario can be validated before any simulation side effects occur.
- The recorded normalized configuration travels with every result.
- One process per batch entry is slower to start but has a much clearer
  isolation boundary.
- Version 1 supports one robot and a documented set of sensor properties.
- Project scene paths make scenarios repository-relative rather than portable
  asset bundles.
- JSONL is not an efficient image or large-scale dataset format. A later
  recorder can add binary payloads without changing the scenario contract.
