#include <vx_spawn.h>
#include "common.h"

void kernel_body(kernel_arg_t* arg) {
  auto src_ptr = reinterpret_cast<TYPE*>(arg->src_addr);
  auto dst_ptr = reinterpret_cast<TYPE*>(arg->dst_addr);

  const uint32_t tid = threadIdx.x;
  const uint32_t block_size = blockDim.x;
  const uint32_t block_id = blockIdx.x;
  const uint32_t block_base = block_id * arg->block_span_words;

  TYPE acc = 0;
  for (uint32_t iter = 0; iter < arg->iters; ++iter) {
    for (uint32_t tile = 0; tile < arg->tile_dim; ++tile) {
      uint32_t word_index = dcache_word_index(tile, tid, block_size, arg->stride_words, arg->leading_dim, arg->mode);
      acc += src_ptr[block_base + word_index] + (iter + tile + 5u * tid);
    }
  }

  dst_ptr[block_id * block_size + tid] = acc;
}

int main() {
  auto arg = (kernel_arg_t*)csr_read(VX_CSR_MSCRATCH);
  return vx_spawn_threads(1, arg->grid_dim, arg->block_dim, (vx_kernel_func_cb)kernel_body, arg);
}
