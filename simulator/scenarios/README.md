# Scenarios

This directory contains:

- `ScenarioDefinition`: strict version 1 parsing, validation, and normalization.
- `ScenarioRuntimeBuilder`: world/robot composition and seeded sensor settings.
- `ScenarioRecorder`: incremental metadata, state, and sensor JSONL output.
- `scenario_runner.tscn`: exact-duration, editor-independent execution.

Process-isolated batching lives in `tools/run_scenario_batch.py`.

See [Scenarios](../../docs/scenarios.md) for usage and
[Scenario format](../../docs/scenario-format.md) for the data contract.
