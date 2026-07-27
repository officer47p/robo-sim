# Scenarios, recordings, and batches

Scenarios make bounded experiments repeatable without opening the Godot editor.
Version 1 selects one project-local world scene and one `RobotBase` scene,
places the robot, configures fixed simulation time and sensors, and optionally
writes state and sensor output.

See [Scenario and recording format](scenario-format.md) for every field.

## Validate before running

From the repository root:

```bash
godot --headless --path . \
  res://simulator/scenarios/scenario_runner.tscn \
  -- \
  --scenario res://examples/scenarios/obstacle_recording.json \
  --validate-only
```

Successful validation prints:

```text
SCENARIO_VALID name=obstacle-recording steps=50
```

Validation checks the complete schema, project resources, timestep, exact
duration, and bounded sensor settings before scenes or physics are initialized.
Invalid input exits with status 2 and a `SCENARIO_ERROR` diagnostic.

## Run and record

```bash
godot --headless --path . \
  res://simulator/scenarios/scenario_runner.tscn \
  -- \
  --scenario res://examples/scenarios/obstacle_recording.json \
  --output ./recordings
```

The example executes exactly 50 real-time Jolt steps at 0.02 seconds and writes
`recordings/obstacle-recording.jsonl`. Without `--output`, recordings go to
Godot's `user://recordings` directory.

The first JSONL record embeds the normalized scenario. State and independently
scheduled sensor records follow, and the final line records exact completion
time and step count. Every line is flushed as it is written so a partial file
remains inspectable if a long run is interrupted.

## Run a batch

The batch launcher requires only Python's standard library:

```bash
python3 tools/run_scenario_batch.py \
  --manifest examples/scenarios/reproducibility_batch.json \
  --output ./batch-results
```

Set `GODOT_BIN` or pass `--godot /absolute/path/to/godot` if needed. Each
manifest entry starts a fresh headless Godot process and receives a separate
`run-NNNN` directory. The output root also contains the original normalized
batch manifest and a result file with every scenario's exit status.

The included reproducibility batch runs the same seeded scenario twice. The
acceptance test requires the complete recordings to be byte-identical.

## Create compatible assets

A version 1 world scene must be a project-local `PackedScene` without a
`SimulationKernel`. Static bodies may join `simulator_entity` and provide
explicit IDs if they should participate in deterministic identity.

The robot scene root must extend `RobotBase`. The runtime assigns its entity ID
and placement before kernel initialization. Version 1 therefore supports the
native differential-drive scene, not passive URDF-generated scene roots.
Generic runtime URDF actuation remains a separate milestone.

Sensor configuration keys match `sensor_name`, not scene node names. The
runtime rejects configured names that are absent and duplicate names in the
robot. Every instantiated sensor receives a deterministic seed based on the
scenario seed and its sorted scene path.

## Operational limits

- Scenario files are trusted project content. Referenced scenes can contain
  scripts, so do not run untrusted repositories or scenario assets.
- A recording filename is a base name and cannot escape the selected output
  directory.
- Output under `res://` is rejected.
- Version 1 records one robot and flushes human-readable JSON per record. It is
  designed for modest experiments rather than maximum logging throughput.
- RGB pixels are omitted from JSONL; camera metadata is retained. Native
  headless execution does not render camera images.
- Batch isolation favors repeatability over process startup throughput.
- Scenarios do not yet contain time-based command schedules or controller
  programs.
