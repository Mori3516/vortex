# Bank Conflict Experiment Report

- Generated: 2026-04-05T23:58:06
- Driver: `rtlsim`
- Repeats: `1`
- Quick mode: `True`
- Valid runs: `29` / `36`

## Screening

| Label | Domain | Variant | Req Mean | Stall Mean | Ratio Mean | Ratio CV | Screening |
|---|---|---:|---:|---:|---:|---:|---|
| sgemm_tcu_64 | control | ablation | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| sgemm_tcu_64 | control | baseline | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| sgemm_tcu_64 | control | feature_off | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| sgemm_tcu_64 | control | feature_on | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| dcache_conflict_quick | dcache | ablation | 10756.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | ablation | 4612.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | ablation | 12804.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | baseline | 10756.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | baseline | 4612.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | baseline | 12804.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | feature_off | 10756.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_linear_quick | dcache | feature_off | 4612.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_transpose_quick | dcache | feature_off | 12804.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| dcache_conflict_quick | dcache | feature_on | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| dcache_linear_quick | dcache | feature_on | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| dcache_transpose_quick | dcache | feature_on | 0.0 | 0.0 | 0.0000 | 0.0000 | invalid |
| conv3_n64_lmem | lmem | ablation | 36873.0 | 27627.0 | 0.7492 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | ablation | 10240.0 | 6126.0 | 0.5982 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | ablation | 10240.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_linear_quick | lmem | ablation | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | ablation | 786432.0 | 196608.0 | 0.2500 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | baseline | 36873.0 | 27618.0 | 0.7490 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | baseline | 10240.0 | 6146.0 | 0.6002 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | baseline | 10240.0 | 6146.0 | 0.6002 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | baseline | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | baseline | 786432.0 | 505077.0 | 0.6422 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | feature_off | 36873.0 | 27618.0 | 0.7490 | 0.0000 | keep_opt |
| lmem_broadcast_quick | lmem | feature_off | 10240.0 | 6146.0 | 0.6002 | 0.0000 | keep_opt |
| lmem_conflict_quick | lmem | feature_off | 10240.0 | 6146.0 | 0.6002 | 0.0000 | keep_opt |
| lmem_linear_quick | lmem | feature_off | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | feature_off | 786432.0 | 505077.0 | 0.6422 | 0.0000 | keep_opt |
| conv3_n64_lmem | lmem | feature_on | 36873.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_broadcast_quick | lmem | feature_on | 10240.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_conflict_quick | lmem | feature_on | 10240.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_linear_quick | lmem | feature_on | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | feature_on | 786432.0 | 0.0 | 0.0000 | 0.0000 | negative_control |

## Variant Comparison

| Label | Domain | Baseline Cycles | Feature-On Cycles | Feature-On Cycle Δ% | Baseline Bank | Feature-On Bank | Feature-On Bank Δ% |
|---|---|---:|---:|---:|---:|---:|---:|
| sgemm_tcu_64 | control | 0.0 | 0.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| dcache_conflict_quick | dcache | 208527.0 | 0.0 | -100.00 | 0.0 | 0.0 | 0.00 |
| dcache_linear_quick | dcache | 207351.0 | 0.0 | -100.00 | 0.0 | 0.0 | 0.00 |
| dcache_transpose_quick | dcache | 249282.0 | 0.0 | -100.00 | 0.0 | 0.0 | 0.00 |
| conv3_n64_lmem | lmem | 236318.0 | 231566.0 | -2.01 | 27618.0 | 0.0 | -100.00 |
| lmem_broadcast_quick | lmem | 104697.0 | 101763.0 | -2.80 | 6146.0 | 0.0 | -100.00 |
| lmem_conflict_quick | lmem | 104697.0 | 101763.0 | -2.80 | 6146.0 | 0.0 | -100.00 |
| lmem_linear_quick | lmem | 95091.0 | 95091.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| sgemm2_n64_t4 | lmem | 6749280.0 | 6597303.0 | -2.25 | 505077.0 | 0.0 | -100.00 |

## Invalid Runs

- `sgemm_tcu_64` `baseline` repeat `1`: `nonzero_exit:2`
- `sgemm_tcu_64` `feature_off` repeat `1`: `nonzero_exit:2`
- `sgemm_tcu_64` `ablation` repeat `1`: `nonzero_exit:2`
- `sgemm_tcu_64` `feature_on` repeat `1`: `nonzero_exit:2`
- `dcache_linear_quick` `feature_on` repeat `1`: `nonzero_exit:2`
- `dcache_conflict_quick` `feature_on` repeat `1`: `nonzero_exit:2`
- `dcache_transpose_quick` `feature_on` repeat `1`: `nonzero_exit:2`

## Note

- All baseline D-cache sweep workloads reported zero `DCACHE_BANK_ST` in this configuration. This usually means the current build exposes only one effective D-cache request bank, so hash experiments become structural no-ops until the cache request parallelism changes.
