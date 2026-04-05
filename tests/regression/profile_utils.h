#ifndef REGRESSION_PROFILE_UTILS_H
#define REGRESSION_PROFILE_UTILS_H

#include <inttypes.h>
#include "VX_types.h"
#include <vortex.h>

static inline int vx_setup_mem_profiling(vx_device_h device) {
  return vx_dcr_write(device, VX_DCR_BASE_MPM_CLASS, VX_DCR_MPM_CLASS_MEM);
}

static inline int vx_dump_bank_profile(vx_device_h device, uint32_t core_id) {
  uint64_t lmem_reads = 0;
  uint64_t lmem_writes = 0;
  uint64_t lmem_bank_stalls = 0;
  uint64_t dcache_reads = 0;
  uint64_t dcache_writes = 0;
  uint64_t dcache_bank_stalls = 0;
  uint64_t coalescer_misses = 0;

  int err = 0;
  err = vx_mpm_query(device, VX_CSR_MPM_LMEM_READS, core_id, &lmem_reads);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_LMEM_WRITES, core_id, &lmem_writes);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_LMEM_BANK_ST, core_id, &lmem_bank_stalls);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_DCACHE_READS, core_id, &dcache_reads);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_DCACHE_WRITES, core_id, &dcache_writes);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_DCACHE_BANK_ST, core_id, &dcache_bank_stalls);
  if (err != 0)
    return err;
  err = vx_mpm_query(device, VX_CSR_MPM_COALESCER_MISS, core_id, &coalescer_misses);
  if (err != 0)
    return err;

  printf(
      "BANKPROF: core=%u lmem_reads=%" PRIu64 " lmem_writes=%" PRIu64
      " lmem_bank_stalls=%" PRIu64 " dcache_reads=%" PRIu64
      " dcache_writes=%" PRIu64 " dcache_bank_stalls=%" PRIu64
      " coalescer_misses=%" PRIu64 "\n",
      core_id,
      lmem_reads,
      lmem_writes,
      lmem_bank_stalls,
      dcache_reads,
      dcache_writes,
      dcache_bank_stalls,
      coalescer_misses);

  return 0;
}

#endif
