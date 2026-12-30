# ANE System Data growth investigation

Status: source-level investigation; root cause and remediation are not yet proven.

## Scope

This note tracks reports of unusually large iOS/iPadOS System Data growth after repeated Lara-F2 runs. It focuses on the ANE model-loading paths in `lara/kexploit/libkrw.m`.

Relevant reports:

- [Issue #93](https://github.com/Ping-2o/lara-f2/issues/93): reports System Data growth after repeated exploit attempts. A later report in the thread describes up to 125 GB of System Data on iPhone 17 Pro / iOS 27.2.1 and eventual ENOSPC.
- [Issue #222](https://github.com/Ping-2o/lara-f2/issues/222): reports 33.51 GB of System Data after several days and suspects ANE model cache, but does not establish the cause.
- The #93 thread also reports that stopping Lara and leaving the device charging, on Wi-Fi, and idle allowed iOS background maintenance to reclaim a large amount of space. This is an individual observation, not a guaranteed recovery procedure.

## Findings in the current source

### 1. Every emitted direct model gets a unique source filename

`krw_emit_and_load()` constructs a new `krw_<sequence>_<pid>.hwx` path for each emitted model and unlinks that file after the load call returns. This proves Lara removes its app-container source file; it does not prove that ANE has removed staged or compiled copies.

### 2. The clone transport uses unique package and model identifiers

`krw_clone_load_once()` creates a UUID-named `.anepackage`, creates a compiler model with a UUID-based compile key, compiles it, then creates a second model for the compiled carrier using another UUID-based load key. The package directory is removed on the observed success and failure exits.

The compile options include `kANEFRetainModelsWithoutSourceURLKey: @YES`. This is a significant investigation lead: compiler-side retention is explicitly requested, while the function does not visibly call an unload/purge operation for the temporary compile model. The source alone does not establish what the private framework retains, where it stores it, or whether this option is responsible for the reported storage growth.

### 3. Loaded-model cleanup is not fully observable

The direct and clone load paths track successful loaded models, and the normal operation path calls `krw_unload_op_model()`. However:

- Direct-load retries construct a new model object for each attempt. Failed attempts return without an explicit unload of that attempt's model object.
- Clone-load failure exits after model creation similarly do not visibly unload the temporary model or compile model.
- The unload dispatcher selects the unload API using the current global `gUseCloneTransport`, rather than recording the transport used for each individual model.
- Unload return values are generally not propagated by `krw_unload_op_model()` / `krw_unload_benign_model()`; references are cleared even if the underlying unload fails.

These are cleanup/accounting weaknesses worth instrumenting and testing. They are not yet proof that they cause DataVault growth.

### 4. The H13 path is relevant to iPhone 13 Pro

The source maps profile subtype 4 to H13 and enables compiler-clone transport for subtypes 3 and 4. This means the clone-path findings are particularly relevant to H13 devices, subject to the actual signed profile selected at runtime.

## Working hypothesis

Repeated unique model/package identifiers, together with ANE compiler retention and incomplete cleanup of failed attempts, may leave purgeable or retained ANE-side artifacts in protected system storage. The reports in #93 and #222 are consistent with that possibility, but they do not independently prove it.


## Diagnostic instrumentation now on the investigation branch

The branch also adds verbose-only `[ANE-DIAG]` events in `libkrw.m`. They are observational and do not change load, retry, or unload decisions.

The normal `ds_run()` path enables verbose logging (except for a few quiet probe modes), so the new events should appear in the normal exploit log. Each event includes:

- transport label (`direct` or `clone`);
- model key where available, plus the Objective-C model pointer for correlating later unload events;
- event result;
- cumulative successful/attempted/failed direct loads, clone attempts/compiles/loads, and unload outcomes.

A final `[ANE-DIAG] summary` line is emitted when `krw_fini()` runs, reporting the cumulative counters in one record. If cleanup returns early because a carrier or Terminus cleanup remains pending, the summary is still emitted before that early return. Counters remain process-local and only count events while verbose logging is enabled.

Useful event names include `direct-attempt`, `direct-success`, `direct-load-failure`, `clone-attempt`, `clone-compile`, `clone-compile-success`, `clone-compile-failure`, `clone-load-success`, `clone-load-failure`, `unload-attempt`, `unload-success`, and `unload-failure`.

The clone compiler model is logged separately from the precompiled model that is loaded. This is intentional: they have different keys and object identities, and the source currently does not demonstrate a compiler-model unload call.

### Suggested low-risk collection procedure

1. Build this branch in a disposable test environment; do not install it over the only working exploit build.
2. Record free storage and System Data before launching Lara. Save the full app log.
3. Perform one ordinary initialization and a small, fixed number of operations; avoid stress loops.
4. Save the log and compare each `[ANE-DIAG]` model pointer/key from creation through unload. Count load successes versus unload successes and failures.
5. Stop Lara and let iOS idle/maintain storage before recording the next storage snapshot. Record whether System Data changes after idle time separately from the in-session change.

Do not post logs containing private device identifiers or unrelated personal data. No device-side run has yet been performed for this branch, and no build has yet been validated on a device.

## Why this branch does not yet add an unload/purge patch

The ANE interfaces involved are private and the source does not establish the supported lifecycle for an ANECIR compiler model. Calling an unload method with guessed options, reusing a model key for different model contents, or invoking undocumented daemon purge selectors could corrupt ANE state or break subsequent exploit attempts. Deleting a guessed system cache directory is also not an acceptable fix.

A code change should wait for evidence from controlled runs that identifies which model object or cache entry survives, and confirms the correct cleanup operation and its effect.

## Recommended next investigation

1. Add opt-in diagnostic counters around model creation, compile, load, unload, timeout, and unload failure. Log transport and a per-model identifier so load/unload pairs can be correlated.
2. Record whether every direct/clone failure path leaves a model object, a load connection, or compiler model alive. Keep the model's transport as part of its bookkeeping rather than relying on a mutable global when unloading.
3. Compare a small, controlled number of runs on an affected device with System Data snapshots before and after idle maintenance. Avoid stress-testing until storage behavior is understood.
4. Determine the exact private API lifecycle for ANECIR compiler models and whether the daemon exposes a supported per-model purge operation. Do not attempt broad DataVault deletion.
5. Only then implement the smallest cleanup change and verify repeated init/read/write/fini cycles, including failed-load and timeout paths.

## Safety / recovery note for affected users

Do not manually delete `com.apple.aned` or other protected system cache paths. The #93 report describes automatic reclaim after Lara was stopped and the device was left idle on power and Wi-Fi, but that observation is not a guarantee. If storage is nearly full, stop running Lara and free enough ordinary user storage to avoid ENOSPC before allowing iOS maintenance time.
