# Bank Conflict Experiment Report

- Generated: 2026-04-05T17:10:19
- Driver: `simx`
- Repeats: `1`
- Quick mode: `True`
- Valid runs: `36` / `36`

## Screening

| Label | Domain | Variant | Req Mean | Stall Mean | Ratio Mean | Ratio CV | Screening |
|---|---|---:|---:|---:|---:|---:|---|
| sgemm_tcu_64 | control | ablation | 43816.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm_tcu_64 | control | baseline | 43816.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm_tcu_64 | control | feature_off | 43816.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm_tcu_64 | control | feature_on | 43816.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | ablation | 10766.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | ablation | 4622.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | ablation | 12814.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | baseline | 10766.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | baseline | 4622.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | baseline | 12814.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | feature_off | 10766.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | feature_off | 4622.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | feature_off | 12814.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | feature_on | 10766.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | feature_on | 4622.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | feature_on | 12814.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| conv3_n64_lmem | lmem | ablation | 36873.0 | 27579.0 | 0.7479 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | ablation | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | ablation | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | ablation | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | ablation | 786432.0 | 573363.0 | 0.7291 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | baseline | 36873.0 | 27579.0 | 0.7479 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | baseline | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | baseline | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | baseline | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | baseline | 786432.0 | 573363.0 | 0.7291 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | feature_off | 36873.0 | 27579.0 | 0.7479 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | feature_off | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | feature_off | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | feature_off | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | feature_off | 786432.0 | 573363.0 | 0.7291 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | feature_on | 36873.0 | 27579.0 | 0.7479 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | feature_on | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | feature_on | 10240.0 | 6144.0 | 0.6000 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | feature_on | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | feature_on | 786432.0 | 573363.0 | 0.7291 | 0.0000 | keep_opt |

## Variant Comparison

| Label | Domain | Baseline Cycles | Feature-On Cycles | Feature-On Cycle Δ% | Baseline Bank | Feature-On Bank | Feature-On Bank Δ% |
|---|---|---:|---:|---:|---:|---:|---:|
| sgemm_tcu_64 | control | 190378.0 | 190378.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| dcache_conflict_quick | dcache | 192028.0 | 192028.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| dcache_linear_quick | dcache | 190660.0 | 190660.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| dcache_transpose_quick | dcache | 226489.0 | 226489.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| conv3_n64_lmem | lmem | 248549.0 | 248549.0 | 0.00 | 27579.0 | 27579.0 | 0.00 |
| lmem_broadcast_quick | lmem | 105898.0 | 105898.0 | 0.00 | 6144.0 | 6144.0 | 0.00 |
| lmem_conflict_quick | lmem | 105898.0 | 105898.0 | 0.00 | 6144.0 | 6144.0 | 0.00 |
| lmem_linear_quick | lmem | 96586.0 | 96586.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| sgemm2_n64_t4 | lmem | 6119734.0 | 6119734.0 | 0.00 | 573363.0 | 573363.0 | 0.00 |

## Note

- All baseline D-cache sweep workloads reported zero `DCACHE_BANK_ST` in this configuration. This usually means the current build exposes only one effective D-cache request bank, so hash experiments become structural no-ops until the cache request parallelism changes.

## SimX Scope

- `simx` is used here to screen workloads and validate reproducibility. The LMEM/cache optimizations in this project live in the RTL path, so feature-on deltas must be confirmed with `rtlsim` once a Verilator-based RTL environment is available.
