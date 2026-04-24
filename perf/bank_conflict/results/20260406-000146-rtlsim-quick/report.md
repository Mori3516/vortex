# Bank Conflict Experiment Report

- Generated: 2026-04-08
- Driver: `rtlsim`
- Repeats: `1`
- Quick mode: `True`
- Valid runs: `15` / `15`

## Screening

| Label | Domain | Variant | Req Mean | Stall Mean | Ratio Mean | Ratio CV | Screening |
|---|---|---:|---:|---:|---:|---:|---|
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
| conv3_n64_lmem | lmem | feature_on | 36873.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_broadcast_quick | lmem | feature_on | 10240.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_conflict_quick | lmem | feature_on | 10240.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| lmem_linear_quick | lmem | feature_on | 8704.0 | 0.0 | 0.0000 | 0.0000 | negative_control |
| sgemm2_n64_t4 | lmem | feature_on | 786432.0 | 0.0 | 0.0000 | 0.0000 | negative_control |

## Variant Comparison

| Label | Domain | Baseline Cycles | Feature-On Cycles | Feature-On Cycle Δ% | Baseline Bank | Feature-On Bank | Feature-On Bank Δ% |
|---|---|---:|---:|---:|---:|---:|---:|
| conv3_n64_lmem | lmem | 236318.0 | 231566.0 | -2.01 | 27618.0 | 0.0 | -100.00 |
| lmem_broadcast_quick | lmem | 104697.0 | 101763.0 | -2.80 | 6146.0 | 0.0 | -100.00 |
| lmem_conflict_quick | lmem | 104697.0 | 101763.0 | -2.80 | 6146.0 | 0.0 | -100.00 |
| lmem_linear_quick | lmem | 95091.0 | 95091.0 | 0.00 | 0.0 | 0.0 | 0.00 |
| sgemm2_n64_t4 | lmem | 6749280.0 | 6597303.0 | -2.25 | 505077.0 | 0.0 | -100.00 |
